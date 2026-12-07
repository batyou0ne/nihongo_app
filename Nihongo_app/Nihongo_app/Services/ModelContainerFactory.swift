import Foundation
import SwiftData
import os

/// SwiftData container'larını kurar.
///
/// - Giriş yapılmışsa hesabın kendi dosyası (`progress_<uid>.store`) açılır.
/// - Hesap yokken (yalnızca gezinme) bellek içi, boş bir container kullanılır. Çalışma
///   ekranları hesap istediği için bu container'a kalıcı bir ilerleme yazılmaz (plan madde 3).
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

    // MARK: - Giriş noktası

    /// Hesap yokken kullanılan, uygulama kapanınca silinen container.
    static func makeBrowsingContainer() -> ModelContainer {
        let schema = Schema(versionedSchema: KaimonCurrentSchema.self)
        return inMemoryResult(schema: schema).container
    }

    /// Hesabın ilerleme dosyasını açar; açılamazsa kurtarma yoluna girer.
    static func makeContainer(forAccount uid: String) -> Result {
        let storeID = uid
        let schema = Schema(versionedSchema: KaimonCurrentSchema.self)

        guard let supportURL = ProgressStoreFiles.supportDirectory() else {
            return inMemoryResult(schema: schema)
        }

        let storeURL = ProgressStoreFiles.storeURL(for: storeID, in: supportURL)
        ProgressStoreFiles.migrateLegacyDefaultStoreIfNeeded(to: storeID)

        // 1. Normal açılış (gerekirse şema göçü).
        do {
            return Result(container: try makePersistentContainer(schema: schema, storeURL: storeURL), recovery: nil)
        } catch {
            logger.error("Veritabanı açılamadı, yedeklenip sıfırlanacak: \(String(describing: error), privacy: .public)")
        }

        // 2. Yedekle ve boş veritabanıyla yeniden dene.
        do {
            let backupFolder = try ProgressStoreFiles.backUp(storeID: storeID)
                ?? supportURL.appendingPathComponent("StoreBackups", isDirectory: true)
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
}
