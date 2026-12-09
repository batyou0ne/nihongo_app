import Foundation
import SwiftData
import UIKit
import FirebaseFirestore
import Network
import os

/// Hesabın ilerleme veritabanını Firestore ile eşitler (plan madde 4).
///
/// Bu sınıf ne zaman eşitleneceğine karar verir ve durumu ekrana verir; asıl iş
/// arka planda `ProgressSyncWorker` üzerinde yürür.
///
/// **Ne zaman:** Hesap açıldıktan kısa süre sonra, uygulama öne gelince ya da arka plana
/// geçerken, kayıttan 5 sn sonra (sürekli çalışılıyorsa en geç 30 sn'de bir) ve bağlantı
/// geri gelince.
@Observable
@MainActor
final class ProgressSyncService {
    static let shared = ProgressSyncService()

    private(set) var status: SyncStatus = .notSyncedYet

    // MARK: Durum

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var uid: String?
    /// Hesap değişince artar; eski hesaba ait yarım kalan tur durumu değiştirmez.
    @ObservationIgnored private var generation = 0

    @ObservationIgnored private var currentRun: Task<Void, Never>?
    @ObservationIgnored private var needsAnotherRun = false
    @ObservationIgnored private var scheduledRun: Task<Void, Never>?
    @ObservationIgnored private var firstPendingChangeAt: Date?

    @ObservationIgnored private var saveObserver: (any NSObjectProtocol)?
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private var isOnline = true

    private static let launchDelaySeconds: Double = 3
    private static let debounceSeconds: Double = 5
    private static let maxDelaySeconds: Double = 30

    private let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Sync")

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
        if isFreshStore { SyncState.reset(uid: uid) }

        self.container = container
        self.uid = uid
        status = .notSyncedYet

        saveObserver = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: .main
        ) { [weak self] note in
            // Bildirim kaydeden context'in thread'inden gelebilir; context'e burada
            // yalnızca hangi veritabanına ait olduğu ve imzası için bakılır.
            guard let context = note.object as? ModelContext else { return }
            let containerOfSave = context.container
            let isOwnSave = context.author == ProgressSyncWorker.author
            MainActor.assumeIsolated {
                self?.handleSave(in: containerOfSave, isOwnSave: isOwnSave)
            }
        }

        // Açılışla yarışmasın diye ilk tur biraz bekler.
        schedule(after: Self.launchDelaySeconds)
    }

    /// Hesap kapanınca ya da hesapsız gezinmeye geçilince çağrılır.
    func stop() {
        generation += 1
        scheduledRun?.cancel()
        scheduledRun = nil
        currentRun?.cancel()
        currentRun = nil
        needsAnotherRun = false
        firstPendingChangeAt = nil
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
        saveObserver = nil
        container = nil
        uid = nil
        status = .notSyncedYet
    }

    /// Hemen eşitle (uygulama öne geldiğinde, "Tekrar dene").
    func requestSync() {
        schedule(after: 0)
    }

    /// Uygulama arka plana geçerken bekleyen değişiklikleri gönderir. iOS uygulamayı askıya
    /// almadan önce turun bitmesi için ek süre istenir.
    func syncBeforeSuspension() {
        guard container != nil, isOnline else { return }
        scheduledRun?.cancel()
        var backgroundTask = UIBackgroundTaskIdentifier.invalid
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "ProgressSync") {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
        let run = startRunIfNeeded()
        Task {
            await run.value
            guard backgroundTask != .invalid else { return }
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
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

    private func handleSave(in savedContainer: ModelContainer, isOwnSave: Bool) {
        guard let container, !isOwnSave, savedContainer === container else { return }

        let now = Date.now
        let firstPending = firstPendingChangeAt ?? now
        firstPendingChangeAt = firstPending
        let waited = now.timeIntervalSince(firstPending)
        schedule(after: waited >= Self.maxDelaySeconds ? 0 : Self.debounceSeconds)
    }

    private func schedule(after seconds: Double) {
        guard container != nil else { return }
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
            } while self.needsAnotherRun && generation == self.generation && !Task.isCancelled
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
            status = .waitingForConnection(lastSyncedAt: SyncState.lastSyncedAt(uid: uid))
        }
    }

    // MARK: - Eşitleme turu

    private func performSync() async {
        guard let uid, let container else { return }
        let generation = self.generation

        guard isOnline else {
            status = .waitingForConnection(lastSyncedAt: SyncState.lastSyncedAt(uid: uid))
            return
        }

        status = .syncing
        firstPendingChangeAt = nil
        do {
            // Her tur yeni bir context ile başlar: uygulamanın son kaydettikleri kesin görünsün.
            try await ProgressSyncWorker(container: container, uid: uid).sync()
            guard generation == self.generation else { return }
            let now = Date.now
            SyncState.setLastSyncedAt(now, uid: uid)
            status = .upToDate(lastSyncedAt: now)
        } catch {
            guard generation == self.generation, !(error is CancellationError) else { return }
            let last = SyncState.lastSyncedAt(uid: uid)
            if Self.isConnectivityError(error) || !isOnline {
                logger.notice("Eşitleme bağlantı bekliyor")
                status = .waitingForConnection(lastSyncedAt: last)
            } else {
                logger.error("Eşitleme başarısız: \(String(describing: error), privacy: .public)")
                status = .failed(lastSyncedAt: last)
            }
        }
    }

    private static func isConnectivityError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == FirestoreErrorDomain {
            return nsError.code == FirestoreErrorCode.unavailable.rawValue
                || nsError.code == FirestoreErrorCode.deadlineExceeded.rawValue
        }
        return nsError.domain == NSURLErrorDomain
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
