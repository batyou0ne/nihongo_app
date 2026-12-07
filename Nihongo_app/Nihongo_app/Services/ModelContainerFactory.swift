import Foundation
import SwiftData
import os

/// Kullanıcıya özel SwiftData container'ını (`progress_<uid>.store`) kurar.
///
/// Açılışta veritabanı açılamazsa uygulama çökmez:
/// 1. Önce `KaimonMigrationPlan` ile normal açılış denenir (gerekirse şema göçü yapılır).
/// 2. Başarısız olursa bozuk/uyumsuz dosyalar `Application Support/StoreBackups/` altına
///    yedeklenir ve boş bir veritabanı oluşturulur. Yedek silinmez; ileride kurtarma
///    veya hata ayıklama için saklanır.
/// 3. O da başarısız olursa uygulama bu oturum için bellekte (kalıcı olmayan) bir
///    veritabanıyla açılır.
///
/// 2. ve 3. durumda dönen `Recovery` değeri arayüzde kullanıcıya bildirilir.
enum ModelContainerFactory {

    /// Container kurulurken olağan dışı bir şey olduysa ne olduğunu anlatır.
    enum Recovery: Equatable {
        /// Veritabanı açılamadı; eski dosyalar yedeklendi ve yeni, boş bir veritabanı oluşturuldu.
        case resetWithBackup(backupFolder: URL)
        /// Diske yazılabilen bir veritabanı kurulamadı; bu oturumdaki ilerleme kaydedilmeyecek.
        case inMemoryOnly
    }

    struct Result {
        let container: ModelContainer
        let recovery: Recovery?
    }

    private static let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Persistence")

    /// SQLite'ın ana dosyaya eşlik eden yan dosyaları.
    private static let sidecarSuffixes = ["", "-shm", "-wal"]

    // MARK: - Giriş noktası

    static func makeContainer(for uid: String?) -> Result {
        let userId = uid ?? "anonymous"
        let schema = Schema(versionedSchema: KaimonCurrentSchema.self)

        guard let supportURL = applicationSupportURL() else {
            return inMemoryResult(schema: schema)
        }

        let storeURL = supportURL.appendingPathComponent("progress_\(userId).store")
        migrateLegacyDefaultStoreIfNeeded(supportURL: supportURL, storeURL: storeURL)

        // 1. Normal açılış (gerekirse şema göçü).
        do {
            return Result(container: try makePersistentContainer(schema: schema, storeURL: storeURL), recovery: nil)
        } catch {
            logger.error("Veritabanı açılamadı, yedeklenip sıfırlanacak: \(String(describing: error), privacy: .public)")
        }

        // 2. Yedekle ve boş veritabanıyla yeniden dene.
        do {
            let backupFolder = try backUpStoreFiles(at: storeURL, supportURL: supportURL, userId: userId)
            let container = try makePersistentContainer(schema: schema, storeURL: storeURL)
            logger.notice("Veritabanı sıfırlandı. Yedek: \(backupFolder.lastPathComponent, privacy: .public)")
            return Result(container: container, recovery: .resetWithBackup(backupFolder: backupFolder))
        } catch {
            logger.fault("Veritabanı sıfırlanamadı, bellek içi veritabanına geçiliyor: \(String(describing: error), privacy: .public)")
        }

        // 3. Son çare: bellek içi veritabanı.
        return inMemoryResult(schema: schema)
    }

    // MARK: - Yardımcılar

    private static func makePersistentContainer(schema: Schema, storeURL: URL) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        return try ModelContainer(
            for: schema,
            migrationPlan: KaimonMigrationPlan.self,
            configurations: [configuration]
        )
    }

    private static func inMemoryResult(schema: Schema) -> Result {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            return Result(container: container, recovery: .inMemoryOnly)
        } catch {
            // Bellek içi container bile kurulamıyorsa şema tanımının kendisi hatalıdır
            // (geliştirme hatası). Bu noktada çalışmaya devam etmenin yolu yok.
            fatalError("Bellek içi SwiftData container'ı kurulamadı; şema tanımı hatalı: \(error)")
        }
    }

    private static func applicationSupportURL() -> URL? {
        let fileManager = FileManager.default
        guard let url = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            logger.fault("Application Support klasörü bulunamadı")
            return nil
        }
        // İlk açılışta klasör henüz olmayabilir.
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Kullanıcıya özel veritabanından önceki sürümlerin tek ortak `default.store` dosyasını,
    /// bu kullanıcının dosyası henüz yoksa ona taşır (ilerleme kaybını önlemek için).
    private static func migrateLegacyDefaultStoreIfNeeded(supportURL: URL, storeURL: URL) {
        let fileManager = FileManager.default
        let legacyURL = supportURL.appendingPathComponent("default.store")
        guard fileManager.fileExists(atPath: legacyURL.path),
              !fileManager.fileExists(atPath: storeURL.path) else { return }

        do {
            for suffix in sidecarSuffixes {
                let source = URL(fileURLWithPath: legacyURL.path + suffix)
                let destination = URL(fileURLWithPath: storeURL.path + suffix)
                if fileManager.fileExists(atPath: source.path) {
                    try fileManager.moveItem(at: source, to: destination)
                }
            }
        } catch {
            logger.error("Eski default.store taşınamadı: \(String(describing: error), privacy: .public)")
        }
    }

    /// Veritabanı dosyalarını (`.store`, `-shm`, `-wal`) zaman damgalı bir yedek klasörüne taşır.
    private static func backUpStoreFiles(at storeURL: URL, supportURL: URL, userId: String) throws -> URL {
        let fileManager = FileManager.default
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        let backupFolder = supportURL
            .appendingPathComponent("StoreBackups", isDirectory: true)
            .appendingPathComponent("progress_\(userId)_\(formatter.string(from: .now))", isDirectory: true)
        try fileManager.createDirectory(at: backupFolder, withIntermediateDirectories: true)

        for suffix in sidecarSuffixes {
            let source = URL(fileURLWithPath: storeURL.path + suffix)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let destination = backupFolder.appendingPathComponent(source.lastPathComponent)
            try fileManager.moveItem(at: source, to: destination)
        }
        return backupFolder
    }
}
