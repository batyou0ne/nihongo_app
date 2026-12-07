import Foundation
import SwiftData
import os

/// Hesaba özel ilerleme dosyalarının (`Application Support/progress_<uid>.store`)
/// yerini bilir ve onları yedekler.
///
/// Bu tipteki dosya işlemleri, ilgili dosyayı açık tutan bir `ModelContainer` yokken
/// çağrılmalıdır. Açık bir veritabanının altından dosya taşımak veriyi bozar.
enum ProgressStoreFiles {

    /// SQLite'ın ana dosyaya eşlik eden yan dosyaları.
    nonisolated private static let sidecarSuffixes = ["", "-shm", "-wal"]

    nonisolated private static let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Persistence")

    enum FileError: Error {
        case applicationSupportUnavailable
    }

    // MARK: - Konumlar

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
}
