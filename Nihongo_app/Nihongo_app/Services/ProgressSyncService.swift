import Foundation
import SwiftData
import FirebaseFirestore
import Network
import os

/// Hesabın ilerleme veritabanını Firestore ile eşitler (plan madde 4).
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
///
/// **Ne zaman:** Hesap açılınca, uygulama öne gelince, kayıttan 5 sn sonra (sürekli
/// çalışılıyorsa en geç 30 sn'de bir) ve bağlantı geri gelince. Eşitlemenin yazdığı
/// değişiklikler ayrı bir `ModelContext` ile ve `syncAuthor` imzasıyla yapılır; böylece
/// geri gönderilmezler.
@Observable
@MainActor
final class ProgressSyncService {
    static let shared = ProgressSyncService()

    private(set) var status: SyncStatus = .notSyncedYet

    // MARK: Durum

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var syncContext: ModelContext?
    @ObservationIgnored private var uid: String?
    /// Hesap değişince artar; eski hesaba ait yarım kalan iş sonucunu uygulamaz.
    @ObservationIgnored private var generation = 0

    @ObservationIgnored private var currentRun: Task<Void, Never>?
    @ObservationIgnored private var needsAnotherRun = false
    @ObservationIgnored private var scheduledRun: Task<Void, Never>?
    @ObservationIgnored private var firstPendingChangeAt: Date?

    @ObservationIgnored private var saveObserver: (any NSObjectProtocol)?
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private var isOnline = true

    private static let syncAuthor = "kaimon.sync"
    private static let debounceSeconds: Double = 5
    private static let maxDelaySeconds: Double = 30
    /// Firestore'da aynı anda yürütülen belge işlemi sayısı.
    nonisolated private static let uploadConcurrency = 8

    private let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Sync")
    private let defaults = UserDefaults.standard

    private init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.updateConnectivity(isOnline: online) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "com.batuhankeskn0.Nihongo-app.sync.network"))
    }

    // MARK: - Dış arayüz

    /// Hesabın veritabanı açılınca çağrılır.
    /// - Parameter isFreshStore: Veritabanı dosyası yeniden oluşturulduysa `true`; eski
    ///   geçmiş işareti ve çekme imleçleri silinir, her şey baştan eşitlenir.
    func start(container: ModelContainer, uid: String, isFreshStore: Bool = false) {
        if self.uid == uid, self.container === container { return }
        stop()
        if isFreshStore { resetLocalState(uid: uid) }

        self.container = container
        self.uid = uid
        let context = ModelContext(container)
        context.author = Self.syncAuthor
        context.autosaveEnabled = false
        syncContext = context
        status = .notSyncedYet

        saveObserver = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: .main
        ) { [weak self] note in
            let savedContext = note.object as? ModelContext
            MainActor.assumeIsolated { self?.handleSave(from: savedContext) }
        }

        requestSync()
    }

    /// Hesap kapanınca ya da hesapsız gezinmeye geçilince çağrılır.
    func stop() {
        generation += 1
        scheduledRun?.cancel()
        scheduledRun = nil
        currentRun = nil
        needsAnotherRun = false
        firstPendingChangeAt = nil
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
        saveObserver = nil
        container = nil
        syncContext = nil
        uid = nil
        status = .notSyncedYet
    }

    /// Hemen eşitle (uygulama öne geldiğinde, "Tekrar dene").
    func requestSync() {
        schedule(after: 0)
    }

    /// Çıkıştan önce bekleyen değişiklikleri göndermeyi dener; en fazla `timeout` saniye bekler.
    /// Çıkıştan sonra Firestore bu hesaba yazamayacağı için çağrılır.
    func flushBeforeSignOut(timeout: Double = 5) async {
        guard container != nil, isOnline else { return }
        scheduledRun?.cancel()
        let run = startRunIfNeeded()
        let gate = ResumeOnce()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            gate.continuation = continuation
            Task { await run.value; gate.resume() }
            Task {
                try? await Task.sleep(for: .seconds(timeout))
                gate.resume()
            }
        }
    }

    // MARK: - Zamanlama

    private func handleSave(from savedContext: ModelContext?) {
        guard let container, let savedContext,
              savedContext !== syncContext,
              savedContext.container === container else { return }

        let now = Date.now
        let firstPending = firstPendingChangeAt ?? now
        firstPendingChangeAt = firstPending
        let waited = now.timeIntervalSince(firstPending)
        schedule(after: waited >= Self.maxDelaySeconds ? 0 : Self.debounceSeconds)
    }

    private func schedule(after seconds: Double) {
        scheduledRun?.cancel()
        scheduledRun = Task { [weak self] in
            if seconds > 0 {
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { return }
            }
            self?.startRunIfNeeded()
        }
    }

    @discardableResult
    private func startRunIfNeeded() -> Task<Void, Never> {
        if let currentRun {
            needsAnotherRun = true
            return currentRun
        }
        let generation = self.generation
        let run = Task { [weak self] in
            guard let self else { return }
            repeat {
                self.needsAnotherRun = false
                await self.performSync()
            } while self.needsAnotherRun && generation == self.generation
            if generation == self.generation { self.currentRun = nil }
        }
        currentRun = run
        return run
    }

    private func updateConnectivity(isOnline online: Bool) {
        let cameBack = online && !isOnline
        isOnline = online
        guard let uid else { return }
        if cameBack {
            requestSync()
        } else if !online, status != .syncing {
            status = .waitingForConnection(lastSyncedAt: lastSyncedAt(uid: uid))
        }
    }

    // MARK: - Eşitleme turu

    private func performSync() async {
        guard let uid, let context = syncContext else { return }
        let generation = self.generation

        guard isOnline else {
            status = .waitingForConnection(lastSyncedAt: lastSyncedAt(uid: uid))
            return
        }

        status = .syncing
        firstPendingChangeAt = nil
        do {
            try await push(uid: uid, context: context, generation: generation)
            try await pull(uid: uid, context: context, generation: generation)
            guard generation == self.generation else { return }
            let now = Date.now
            defaults.set(now, forKey: Keys.lastSyncedAt(uid))
            status = .upToDate(lastSyncedAt: now)
        } catch {
            guard generation == self.generation else { return }
            context.rollback()
            let last = lastSyncedAt(uid: uid)
            if Self.isConnectivityError(error) || !isOnline {
                logger.notice("Eşitleme bağlantı bekliyor")
                status = .waitingForConnection(lastSyncedAt: last)
            } else {
                logger.error("Eşitleme başarısız: \(String(describing: error), privacy: .public)")
                status = .failed(lastSyncedAt: last)
            }
        }
    }

    // MARK: - Gönderme

    private func push(uid: String, context: ModelContext, generation: Int) async throws {
        let previousToken = loadHistoryToken(uid: uid)
        // Kayıtları okumadan önce geçmişin sonunu al: okuma sırasında gelen değişiklikler sonraki tura kalsın.
        let transactions = try history(after: previousToken, in: context)
        let latestToken = transactions.last?.token ?? previousToken

        var items: [(LearningItemProgress, Date)] = []
        var sessions: [(LearningSessionState, Date)] = []
        var days: [(DailyActivity, Date)] = []
        var summaries: [(UserProgress, Date)] = []
        var levels: [(UserLevelProgress, Date)] = []

        if defaults.bool(forKey: Keys.didInitialPush(uid)) {
            // Son gönderimden beri değişen kayıtlar (eşitlemenin kendi yazdıkları hariç).
            var changed: [PersistentIdentifier: Date] = [:]
            for transaction in transactions where transaction.author != Self.syncAuthor {
                for change in transaction.changes {
                    switch change {
                    case .insert(let insert): changed[insert.changedPersistentIdentifier] = transaction.timestamp
                    case .update(let update): changed[update.changedPersistentIdentifier] = transaction.timestamp
                    default: continue // Uygulama ilerleme kaydı silmiyor.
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

        try await upload(items, uid: uid, generation: generation, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(sessions, uid: uid, generation: generation, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(days, uid: uid, generation: generation, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(summaries, uid: uid, generation: generation, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })
        try await upload(levels, uid: uid, generation: generation, record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) })

        guard generation == self.generation else { throw CancellationError() }
        if context.hasChanges { try context.save() }
        saveHistoryToken(latestToken, uid: uid)
        defaults.set(true, forKey: Keys.didInitialPush(uid))
        // Gönderilmiş geçmiş artık gerekmez; dosya büyümesin diye silinir.
        if let latestToken {
            var processed = HistoryDescriptor<DefaultHistoryTransaction>()
            processed.predicate = #Predicate { $0.token <= latestToken }
            do {
                try context.deleteHistory(processed)
            } catch {
                logger.notice("Eski değişiklik geçmişi silinemedi: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Kayıtları bulutla birleştirip yazar; birleşim cihazdakinden farklıysa cihaza da uygular.
    private func upload<M: PersistentModel, R: SyncRecord>(
        _ models: [(M, Date)],
        uid: String,
        generation: Int,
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
        guard generation == self.generation else { throw CancellationError() }

        for (documentID, result) in zip(documentIDs, results) {
            guard let result, let group = groups[documentID] else { continue }
            for model in group.models where record(model, result.updatedAt) != result {
                apply(model, result)
            }
        }
    }

    /// Her kaydı buluttakiyle birleştirip yazar. Sonuç sırası girdiyle aynıdır;
    /// bulutta daha yeni biçimde bir belge varsa o kayıt atlanır (`nil`).
    nonisolated private static func mergeAndWrite<R: SyncRecord>(_ records: [R], uid: String) async throws -> [R?] {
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

    nonisolated private static func mergeAndWriteOne<R: SyncRecord>(_ local: R, to reference: DocumentReference) async throws -> R? {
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

    private func pull(uid: String, context: ModelContext, generation: Int) async throws {
        // Gönderimden sonra cihazda yapılmış, henüz gönderilmemiş değişiklikler.
        let pendingIDs = try pendingLocalChanges(uid: uid, context: context)
        var cursors: [SyncCollection: Date] = [:]

        cursors[.items] = try await download(
            uid: uid, context: context, generation: generation, pending: pendingIDs,
            existing: try context.fetch(FetchDescriptor<LearningItemProgress>()),
            key: \.itemID, recordKey: { (r: ItemProgressRecord) in r.itemID },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { LearningItemProgress(record: $0) }
        )
        cursors[.sessions] = try await download(
            uid: uid, context: context, generation: generation, pending: pendingIDs,
            existing: try context.fetch(FetchDescriptor<LearningSessionState>()),
            key: \.moduleType, recordKey: { (r: SessionStateRecord) in r.moduleType },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { LearningSessionState(record: $0) }
        )
        cursors[.daily] = try await download(
            uid: uid, context: context, generation: generation, pending: pendingIDs,
            existing: try context.fetch(FetchDescriptor<DailyActivity>()),
            key: \.dateString, recordKey: { (r: DailyActivityRecord) in r.dateString },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { DailyActivity(record: $0) }
        )
        cursors[.meta] = try await download(
            uid: uid, context: context, generation: generation, pending: pendingIDs,
            existing: try context.fetch(FetchDescriptor<UserProgress>()),
            key: { _ in SyncDocumentID.summary }, recordKey: { (_: UserSummaryRecord) in SyncDocumentID.summary },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { UserProgress(record: $0) }
        )
        cursors[.levels] = try await download(
            uid: uid, context: context, generation: generation, pending: pendingIDs,
            existing: try context.fetch(FetchDescriptor<UserLevelProgress>()),
            key: \.levelRaw, recordKey: { (r: LevelProgressRecord) in r.level },
            record: { $0.syncRecord(updatedAt: $1) }, apply: { $0.apply($1) },
            make: { UserLevelProgress(record: $0) }
        )

        guard generation == self.generation else { throw CancellationError() }
        if context.hasChanges { try context.save() }
        // İmleçler ancak değişiklikler cihaza kaydedildikten sonra ilerler.
        for (collection, cursor) in cursors {
            defaults.set(cursor, forKey: Keys.pullCursor(uid, collection))
        }
    }

    /// Bir koleksiyonda son çekmeden sonra değişen belgeleri cihaza uygular.
    /// - Returns: Yeni çekme imleci.
    private func download<M: PersistentModel, R: SyncRecord>(
        uid: String,
        context: ModelContext,
        generation: Int,
        pending: Set<PersistentIdentifier>,
        existing: [M],
        key: (M) -> String,
        recordKey: (R) -> String,
        record: (M, Date) -> R,
        apply: (M, R) -> Void,
        make: (R) -> M?
    ) async throws -> Date? {
        let cursor = defaults.object(forKey: Keys.pullCursor(uid, R.collection)) as? Date
        let documents: [(R, Date)] = try await Self.fetchChanged(uid: uid, after: cursor)
        guard generation == self.generation else { throw CancellationError() }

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
                context.insert(model)
                byKey[recordKey(remote)] = model
            }
        }
        return newCursor
    }

    nonisolated private static func fetchChanged<R: SyncRecord>(uid: String, after cursor: Date?) async throws -> [(R, Date)] {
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

    private func history(after token: DefaultHistoryToken?, in context: ModelContext) throws -> [DefaultHistoryTransaction] {
        var descriptor = HistoryDescriptor<DefaultHistoryTransaction>()
        if let token {
            descriptor.predicate = #Predicate { $0.token > token }
        }
        return try context.fetchHistory(descriptor)
    }

    private func pendingLocalChanges(uid: String, context: ModelContext) throws -> Set<PersistentIdentifier> {
        var ids = Set<PersistentIdentifier>()
        for transaction in try history(after: loadHistoryToken(uid: uid), in: context)
        where transaction.author != Self.syncAuthor {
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

    private func loadHistoryToken(uid: String) -> DefaultHistoryToken? {
        guard let data = defaults.data(forKey: Keys.historyToken(uid)) else { return nil }
        return try? JSONDecoder().decode(DefaultHistoryToken.self, from: data)
    }

    private func saveHistoryToken(_ token: DefaultHistoryToken?, uid: String) {
        guard let token, let data = try? JSONEncoder().encode(token) else { return }
        defaults.set(data, forKey: Keys.historyToken(uid))
    }

    // MARK: - Yardımcılar

    /// Bu hesabın cihazdaki eşitleme durumunu siler (son eşitleme zamanı kalır).
    private func resetLocalState(uid: String) {
        defaults.removeObject(forKey: Keys.historyToken(uid))
        defaults.removeObject(forKey: Keys.didInitialPush(uid))
        for collection in SyncCollection.allCases {
            defaults.removeObject(forKey: Keys.pullCursor(uid, collection))
        }
    }

    private func lastSyncedAt(uid: String) -> Date? {
        defaults.object(forKey: Keys.lastSyncedAt(uid)) as? Date
    }

    nonisolated private static func isConnectivityError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == FirestoreErrorDomain {
            return nsError.code == FirestoreErrorCode.unavailable.rawValue
                || nsError.code == FirestoreErrorCode.deadlineExceeded.rawValue
        }
        return nsError.domain == NSURLErrorDomain
    }

    private enum Keys {
        static func historyToken(_ uid: String) -> String { "sync.\(uid).historyToken" }
        static func didInitialPush(_ uid: String) -> String { "sync.\(uid).didInitialPush" }
        static func lastSyncedAt(_ uid: String) -> String { "sync.\(uid).lastSyncedAt" }
        static func pullCursor(_ uid: String, _ collection: SyncCollection) -> String {
            "sync.\(uid).pullCursor.\(collection.rawValue)"
        }
    }
}

/// Bir continuation'ı iki yarışan görevden yalnızca ilki devam ettirsin diye.
@MainActor
private final class ResumeOnce {
    var continuation: CheckedContinuation<Void, Never>?

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}
