import Foundation
import SwiftData
import os

/// Kullanıcıya özel ilerleme dosyalarının (`Application Support/progress_<id>.store`)
/// yerini bilir; onları yedekler, taşır ve içeriklerini özetler.
///
/// Bu tipteki dosya işlemleri, ilgili dosyayı açık tutan bir `ModelContainer` yokken
/// çağrılmalıdır. Açık bir veritabanının altından dosya taşımak veriyi bozar.
enum ProgressStoreFiles {

    /// Kullanıcı kimliği henüz yokken (ör. çevrimdışı ilk açılış) kullanılan dosyanın kimliği.
    nonisolated static let guestStoreID = "anonymous"

    /// SQLite'ın ana dosyaya eşlik eden yan dosyaları.
    nonisolated private static let sidecarSuffixes = ["", "-shm", "-wal"]

    nonisolated private static let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Persistence")

    enum FileError: Error {
        case applicationSupportUnavailable
    }

    // MARK: - Konumlar

    nonisolated static func storeID(for uid: String?) -> String {
        uid ?? guestStoreID
    }

    /// `Application Support` klasörü. İlk açılışta yoksa oluşturulur.
    nonisolated static func supportDirectory() -> URL? {
        let fileManager = FileManager.default
        guard let url = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            logger.fault("Application Support klasörü bulunamadı")
            return nil
        }
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    nonisolated static func storeURL(for storeID: String, in supportURL: URL) -> URL {
        supportURL.appendingPathComponent("progress_\(storeID).store")
    }

    nonisolated static func storeExists(_ storeID: String) -> Bool {
        guard let supportURL = supportDirectory() else { return false }
        return FileManager.default.fileExists(atPath: storeURL(for: storeID, in: supportURL).path)
    }

    // MARK: - Yedekleme ve taşıma

    /// Dosyayı (`.store`, `-shm`, `-wal`) `StoreBackups/progress_<id>_<zaman>/` altına taşır.
    /// Yedek silinmez; kurtarma ve hata ayıklama için saklanır.
    /// - Returns: Yedek klasörü; taşınacak dosya yoksa `nil`.
    @discardableResult
    nonisolated static func backUp(storeID: String) throws -> URL? {
        guard let supportURL = supportDirectory() else { throw FileError.applicationSupportUnavailable }
        let storeURL = storeURL(for: storeID, in: supportURL)
        let fileManager = FileManager.default
        let existing = sidecarSuffixes
            .map { URL(fileURLWithPath: storeURL.path + $0) }
            .filter { fileManager.fileExists(atPath: $0.path) }
        guard !existing.isEmpty else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        let backupFolder = supportURL
            .appendingPathComponent("StoreBackups", isDirectory: true)
            .appendingPathComponent("progress_\(storeID)_\(formatter.string(from: .now))", isDirectory: true)
        try fileManager.createDirectory(at: backupFolder, withIntermediateDirectories: true)

        for source in existing {
            try fileManager.moveItem(at: source, to: backupFolder.appendingPathComponent(source.lastPathComponent))
        }
        logger.notice("İlerleme dosyası yedeklendi: \(backupFolder.lastPathComponent, privacy: .public)")
        return backupFolder
    }

    /// `source` dosyasını `target` dosyası yapar. Hedefte dosya varsa önce yedeklenir.
    /// - Returns: Hedefin yedek klasörü; hedefte dosya yoksa `nil`.
    @discardableResult
    nonisolated static func adopt(from source: String, to target: String) throws -> URL? {
        guard source != target else { return nil }
        guard let supportURL = supportDirectory() else { throw FileError.applicationSupportUnavailable }

        let targetBackup = try backUp(storeID: target)
        let fileManager = FileManager.default
        let sourceURL = storeURL(for: source, in: supportURL)
        let targetURL = storeURL(for: target, in: supportURL)

        for suffix in sidecarSuffixes {
            let from = URL(fileURLWithPath: sourceURL.path + suffix)
            guard fileManager.fileExists(atPath: from.path) else { continue }
            try fileManager.moveItem(at: from, to: URL(fileURLWithPath: targetURL.path + suffix))
        }
        logger.notice("Misafir ilerlemesi hesaba taşındı")
        return targetBackup
    }

    /// Önceki sürümlerin tek ortak `default.store` dosyasını, bu kimliğin dosyası henüz
    /// yoksa ona taşır (ilerleme kaybını önlemek için).
    nonisolated static func migrateLegacyDefaultStoreIfNeeded(to storeID: String) {
        guard let supportURL = supportDirectory() else { return }
        let fileManager = FileManager.default
        let legacyURL = supportURL.appendingPathComponent("default.store")
        let storeURL = storeURL(for: storeID, in: supportURL)
        guard fileManager.fileExists(atPath: legacyURL.path),
              !fileManager.fileExists(atPath: storeURL.path) else { return }

        do {
            for suffix in sidecarSuffixes {
                let source = URL(fileURLWithPath: legacyURL.path + suffix)
                if fileManager.fileExists(atPath: source.path) {
                    try fileManager.moveItem(at: source, to: URL(fileURLWithPath: storeURL.path + suffix))
                }
            }
        } catch {
            logger.error("Eski default.store taşınamadı: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Özet

    /// Dosyanın içeriğini arka planda özetler.
    /// - Returns: Dosya yoksa ya da açılamadıysa `nil`.
    @concurrent
    nonisolated static func summary(for storeID: String) async -> ProgressSummary? {
        guard let supportURL = supportDirectory() else { return nil }
        let url = storeURL(for: storeID, in: supportURL)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        do {
            let schema = Schema(versionedSchema: KaimonCurrentSchema.self)
            let container = try ModelContainer(
                for: schema,
                migrationPlan: KaimonMigrationPlan.self,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            let context = ModelContext(container)

            let studied = try context.fetchCount(FetchDescriptor<LearningItemProgress>())
            let learned = try context.fetchCount(FetchDescriptor<LearningItemProgress>(
                predicate: #Predicate { $0.isLearned }
            ))
            let activities = try context.fetch(FetchDescriptor<DailyActivity>())
            let progress = try context.fetch(FetchDescriptor<UserProgress>())

            // Kayıtlarda tek bir `UserProgress` beklenir; birden fazlaysa en büyük değer alınır.
            let xp = max(progress.map(\.totalXP).max() ?? 0, activities.reduce(0) { $0 + $1.xpEarned })
            let lastDate = progress.compactMap(\.lastStudyDate).max()

            return ProgressSummary(
                studiedItemCount: studied,
                learnedItemCount: learned,
                activeDayCount: activities.count,
                totalXP: xp,
                lastStudyDate: lastDate
            )
        } catch {
            logger.error("İlerleme dosyası özetlenemedi: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
