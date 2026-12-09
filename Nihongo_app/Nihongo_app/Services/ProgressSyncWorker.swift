import Foundation
import SwiftData
import FirebaseFirestore
import os

/// Bir hesabın eşitleme turunu arka planda yürütür (plan madde 4).
///
/// Değişiklik geçmişini okuma, kayıtları çekip dönüştürme ve kaydetme ana thread'i
/// bloke etmesin diye kendi `ModelContext`'iyle bir actor üzerinde çalışır. Zamanlama ve
/// durum `ProgressSyncService`'tedir.
///
/// **Gönderme:** SwiftData'nın değişiklik geçmişi (History API) okunur; böylece ilerleme
/// hangi ekrandan yazılırsa yazılsın her değişiklik yakalanır. Değişen her kayıt önce
/// buluttaki haliyle `ProgressMerge` kurallarına göre birleştirilir, sonra yazılır:
/// bulut her zaman bütün cihazların birleşimini tutar. Birleşim sonucu cihazdakinden
/// farklıysa cihaza da yazılır.
///
/// **Çekme:** Son çekmeden sonra sunucuda değişen belgeler (`serverUpdatedAt`) alınır ve
/// cihaza uygulanır. O sırada cihazda henüz gönderilmemiş bir değişiklik varsa o kayda
/// dokunulmaz; bir sonraki gönderimde bulutla birleştirilir.
actor ProgressSyncWorker: ModelActor {
    /// Eşitlemenin yaptığı kayıtların imzası; bu değişiklikler geri gönderilmez.
    nonisolated static let author = "kaimon.sync"
    /// Firestore'da aynı anda yürütülen belge işlemi sayısı.
    private static let uploadConcurrency = 8
    private static let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Sync")

    nonisolated let modelExecutor: any ModelExecutor
    nonisolated let modelContainer: ModelContainer
    private let uid: String
    private let defaults = UserDefaults.standard

    init(container: ModelContainer, uid: String) {
        let context = ModelContext(container)
        context.author = Self.author
        context.autosaveEnabled = false
        modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        modelContainer = container
        self.uid = uid
    }

    /// Bir tam tur: önce gönder, sonra çek. Hata ya da iptalde yarım değişiklikler geri alınır.
    func sync() async throws {
        do {
            do {
                try await push()
            } catch let error as SwiftDataError where error == .historyTokenExpired {
                // Saklanan geçmiş işareti artık geçerli değil (geçmiş silinmiş ya da sistem
                // tarafından budanmış). Her şey yeniden gönderilir; birleştirme kuralları
                // tekrar gönderimi zararsız kılar.
                Self.logger.notice("Değişiklik geçmişi işareti geçersiz; tam gönderim yapılıyor")
                modelContext.rollback()
                SyncState.resetHistory(uid: uid)
                try await push()
            }
            try await pull()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    // MARK: - Gönderme

    private func push() async throws {
        let context = modelContext
        let previousToken = SyncState.historyToken(uid: uid)
        // Kayıtları okumadan önce geçmişin sonunu al: okuma sırasında gelen değişiklikler sonraki tura kalsın.
        let transactions = try history(after: previousToken)
        let latestToken = transactions.last?.token ?? previousToken

        var items: [(LearningItemProgress, Date)] = []
        var sessions: [(LearningSessionState, Date)] = []
        var days: [(DailyActivity, Date)] = []
        var summaries: [(UserProgress, Date)] = []
        var levels: [(UserLevelProgress, Date)] = []

        if defaults.bool(forKey: SyncState.Keys.didInitialPush(uid)) {
            // Son gönderimden beri değişen kayıtlar (eşitlemenin kendi yazdıkları hariç).
            var changed: [PersistentIdentifier: Date] = [:]
            for transaction in transactions where transaction.author != Self.author {
                for change in transaction.changes {
                    switch change {
                    case .insert(let insert): changed[insert.changedPersistentIdentifier] = transaction.timestamp
                    case .update(let update): changed[update.changedPersistentIdentifier] = transaction.timestamp
                    default: continue // Silmeler gönderilmez (ör. birleştirilen çift `UserProgress` kayıtları).
                    }
                }
            }
            for (id, date) in changed {
                switch context.model(for: id) {
                case let model as LearningItemProgress: items.append((model, date))
                case let model as LearningSessionState: sessions.append((model, date))
                case let model as DailyActivity: days.append((model, date))
                case let model as UserProgress: summaries.append((model, date))
                case let model as UserLevelProgress: levels.append((model, date))
                default: continue
                }
            }
        } else {
            // Bu hesap bu cihazda ilk kez eşitleniyor: cihazdaki her şey gönderilir.
            items = try context.fetch(FetchDescriptor<LearningItemProgress>()).map { ($0, $0.naturalUpdatedAt) }
            sessions = try context.fetch(FetchDescriptor<LearningSessionState>()).map { ($0, $0.naturalUpdatedAt) }
            days = try context.fetch(FetchDescriptor<DailyActivity>()).map { ($0, $0.naturalUpdatedAt) }
            summaries = try context.fetch(FetchDescriptor<UserProgress>()).map { ($0, $0.naturalUpdatedAt) }
            levels = try context.fetch(FetchDescriptor<UserLevelProgress>()).map { ($0, $0.naturalUpdatedAt) }
        }

        try await upload(items, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(sessions, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(days, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(summaries, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(levels, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })

        try Task.checkCancellation()
        if context.hasChanges { try context.save() }
        SyncState.setHistoryToken(latestToken, uid: uid)
        defaults.set(true, forKey: SyncState.Keys.didInitialPush(uid))

        // Gönderilmiş geçmiş artık gerekmez; dosya büyümesin diye silinir. İşaretin gösterdiği
        // kayıt silinmez: silinirse bir sonraki turda işaret geçersiz sayılır (historyTokenExpired).
        if let latestToken {
            var processed = HistoryDescriptor<DefaultHistoryTransaction>()
            processed.predicate = #Predicate { $0.token < latestToken }
            do {
                try context.deleteHistory(processed)
            } catch {
                Self.logger.notice("Eski değişiklik geçmişi silinemedi: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Kayıtları bulutla birleştirip yazar; birleşim cihazdakinden farklıysa cihaza da uygular.
    private func upload<M: PersistentModel, R: SyncRecord>(
        _ models: [(M, Date)],
        record: (M, Date) -> R,
        apply: (M, R) -> Void
    ) async throws {
        guard !models.isEmpty else { return }

        // Aynı belgeye düşen yerel kayıtlar (ör. birden fazla `UserProgress`) önce kendi aralarında birleşir.
        var groups: [String: (record: R, models: [M])] = [:]
        for (model, date) in models {
            let local = record(model, date)
            if let existing = groups[local.documentID] {
                groups[local.documentID] = (R.merged(existing.record, local), existing.models + [model])
            } else {
                groups[local.documentID] = (local, [model])
            }
        }

        let documentIDs = Array(groups.keys)
        let results = try await Self.mergeAndWrite(documentIDs.map { groups[$0]!.record }, uid: uid)
        try Task.checkCancellation()

        for (documentID, result) in zip(documentIDs, results) {
            guard let result, let group = groups[documentID] else { continue }
            for model in group.models where record(model, result.updatedAt) != result {
                apply(model, result)
            }
        }
    }

    /// Her kaydı buluttakiyle birleştirip yazar. Sonuç sırası girdiyle aynıdır;
    /// bulutta daha yeni biçimde bir belge varsa o kayıt atlanır (`nil`).
    private static func mergeAndWrite<R: SyncRecord>(_ records: [R], uid: String) async throws -> [R?] {
        let collection = Firestore.firestore().collection(R.collection.path(uid: uid))
        var results = [R?](repeating: nil, count: records.count)

        try await withThrowingTaskGroup(of: (Int, R?).self) { group in
            for (index, record) in records.enumerated() {
                if index >= uploadConcurrency, let (finished, result) = try await group.next() {
                    results[finished] = result
                }
                let reference = collection.document(record.documentID)
                group.addTask { (index, try await mergeAndWriteOne(record, to: reference)) }
            }
            for try await (finished, result) in group {
                results[finished] = result
            }
        }
        return results
    }

    private static func mergeAndWriteOne<R: SyncRecord>(_ local: R, to reference: DocumentReference) async throws -> R? {
        try Task.checkCancellation()
        let snapshot = try await reference.getDocument(source: .server)
        var merged = local
        if snapshot.exists {
            if let format = snapshot.get("format") as? Int, format > SyncRecordFormat.current { return nil }
            if let remote = try? snapshot.data(as: R.self) {
                merged = R.merged(local, remote)
                if merged == remote { return merged } // Bulut zaten güncel; yazmaya gerek yok.
            }
        }
        var data = try Firestore.Encoder().encode(merged)
        data["serverUpdatedAt"] = FieldValue.serverTimestamp()
        try await reference.setData(data)
        return merged
    }

    // MARK: - Çekme

    private func pull() async throws {
        let context = modelContext
        // Gönderimden sonra cihazda yapılmış, henüz gönderilmemiş değişiklikler.
        let pending = try pendingLocalChanges()
        var cursors: [SyncCollection: Date] = [:]

        cursors[.items] = try await download(
            pending: pending,
            existing: try context.fetch(FetchDescriptor<LearningItemProgress>()),
            key: \.itemID, recordKey: { (r: ItemProgressRecord) in r.itemID },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { LearningItemProgress(record: $0) }
        )
        cursors[.sessions] = try await download(
            pending: pending,
            existing: try context.fetch(FetchDescriptor<LearningSessionState>()),
            key: \.moduleType, recordKey: { (r: SessionStateRecord) in r.moduleType },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { LearningSessionState(record: $0) }
        )
        cursors[.daily] = try await download(
            pending: pending,
            existing: try context.fetch(FetchDescriptor<DailyActivity>()),
            key: \.dateString, recordKey: { (r: DailyActivityRecord) in r.dateString },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { DailyActivity(record: $0) }
        )
        cursors[.meta] = try await download(
            pending: pending,
            existing: try context.fetch(FetchDescriptor<UserProgress>()),
            key: { _ in SyncDocumentID.summary }, recordKey: { (_: UserSummaryRecord) in SyncDocumentID.summary },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { UserProgress(record: $0) }
        )
        cursors[.levels] = try await download(
            pending: pending,
            existing: try context.fetch(FetchDescriptor<UserLevelProgress>()),
            key: \.levelRaw, recordKey: { (r: LevelProgressRecord) in r.level },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { UserLevelProgress(record: $0) }
        )

        try Task.checkCancellation()
        if context.hasChanges { try context.save() }
        // İmleçler ancak değişiklikler cihaza kaydedildikten sonra ilerler.
        for (collection, cursor) in cursors {
            defaults.set(cursor, forKey: SyncState.Keys.pullCursor(uid, collection))
        }
    }

    /// Bir koleksiyonda son çekmeden sonra değişen belgeleri cihaza uygular.
    /// - Returns: Yeni çekme imleci.
    private func download<M: PersistentModel, R: SyncRecord>(
        pending: Set<PersistentIdentifier>,
        existing: [M],
        key: (M) -> String,
        recordKey: (R) -> String,
        record: (M, Date) -> R,
        apply: (M, R) -> Void,
        make: (R) -> M?
    ) async throws -> Date? {
        let cursor = defaults.object(forKey: SyncState.Keys.pullCursor(uid, R.collection)) as? Date
        let documents: [(R, Date)] = try await Self.fetchChanged(uid: uid, after: cursor)
        try Task.checkCancellation()

        var byKey: [String: M] = [:]
        for model in existing where byKey[key(model)] == nil {
            byKey[key(model)] = model
        }

        var newCursor = cursor
        for (remote, serverUpdatedAt) in documents {
            newCursor = max(newCursor ?? serverUpdatedAt, serverUpdatedAt)
            if let model = byKey[recordKey(remote)] {
                if pending.contains(model.persistentModelID) { continue }
                if record(model, remote.updatedAt) == remote { continue }
                apply(model, remote)
            } else if let model = make(remote) {
                modelContext.insert(model)
                byKey[recordKey(remote)] = model
            }
        }
        return newCursor
    }

    private static func fetchChanged<R: SyncRecord>(uid: String, after cursor: Date?) async throws -> [(R, Date)] {
        var query: Query = Firestore.firestore().collection(R.collection.path(uid: uid))
        if let cursor {
            // Timestamp → Date dönüşümünde nanosaniye yuvarlanabilir; sınırdaki belge kaçmasın diye
            // 1 ms geriden başlanır. Tekrar gelen belge değişmemiş olduğu için atlanır.
            query = query.whereField("serverUpdatedAt", isGreaterThan: Timestamp(date: cursor.addingTimeInterval(-0.001)))
        }
        let snapshot = try await query.getDocuments(source: .server)
        return snapshot.documents.compactMap { document in
            if let format = document.get("format") as? Int, format > SyncRecordFormat.current { return nil }
            guard let serverUpdatedAt = document.get("serverUpdatedAt") as? Timestamp,
                  let record = try? document.data(as: R.self) else { return nil }
            return (record, serverUpdatedAt.dateValue())
        }
    }

    // MARK: - Değişiklik geçmişi

    private func history(after token: DefaultHistoryToken?) throws -> [DefaultHistoryTransaction] {
        var descriptor = HistoryDescriptor<DefaultHistoryTransaction>()
        if let token {
            descriptor.predicate = #Predicate { $0.token > token }
        }
        return try modelContext.fetchHistory(descriptor)
    }

    private func pendingLocalChanges() throws -> Set<PersistentIdentifier> {
        var ids = Set<PersistentIdentifier>()
        for transaction in try history(after: SyncState.historyToken(uid: uid))
        where transaction.author != Self.author {
            for change in transaction.changes {
                switch change {
                case .insert(let insert): ids.insert(insert.changedPersistentIdentifier)
                case .update(let update): ids.insert(update.changedPersistentIdentifier)
                default: continue
                }
            }
        }
        return ids
    }
}

/// Hesap başına cihazda tutulan eşitleme durumu (UserDefaults).
nonisolated enum SyncState {
    enum Keys {
        static func historyToken(_ uid: String) -> String { "sync.\(uid).historyToken" }
        static func didInitialPush(_ uid: String) -> String { "sync.\(uid).didInitialPush" }
        static func lastSyncedAt(_ uid: String) -> String { "sync.\(uid).lastSyncedAt" }
        static func pullCursor(_ uid: String, _ collection: SyncCollection) -> String {
            "sync.\(uid).pullCursor.\(collection.rawValue)"
        }
    }

    static func historyToken(uid: String) -> DefaultHistoryToken? {
        guard let data = UserDefaults.standard.data(forKey: Keys.historyToken(uid)) else { return nil }
        return try? JSONDecoder().decode(DefaultHistoryToken.self, from: data)
    }

    static func setHistoryToken(_ token: DefaultHistoryToken?, uid: String) {
        guard let token, let data = try? JSONEncoder().encode(token) else { return }
        UserDefaults.standard.set(data, forKey: Keys.historyToken(uid))
    }

    static func lastSyncedAt(uid: String) -> Date? {
        UserDefaults.standard.object(forKey: Keys.lastSyncedAt(uid)) as? Date
    }

    static func setLastSyncedAt(_ date: Date, uid: String) {
        UserDefaults.standard.set(date, forKey: Keys.lastSyncedAt(uid))
    }

    /// Geçmiş işaretini siler; bir sonraki gönderim cihazdaki her şeyi gönderir.
    static func resetHistory(uid: String) {
        UserDefaults.standard.removeObject(forKey: Keys.historyToken(uid))
        UserDefaults.standard.removeObject(forKey: Keys.didInitialPush(uid))
    }

    /// Bu hesabın cihazdaki eşitleme durumunu siler (son eşitleme zamanı kalır).
    static func reset(uid: String) {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Keys.historyToken(uid))
        defaults.removeObject(forKey: Keys.didInitialPush(uid))
        for collection in SyncCollection.allCases {
            defaults.removeObject(forKey: Keys.pullCursor(uid, collection))
        }
    }
}
