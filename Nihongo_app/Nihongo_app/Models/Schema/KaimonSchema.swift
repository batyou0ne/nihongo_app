import Foundation
import SwiftData

// MARK: - Şema sürümleri

/// SwiftData şemasının ilk sürümü. Uygulamanın ilk yayınlanan veri modelidir.
///
/// Model sınıfları `UserProgress.swift` içinde `extension SchemaV1` olarak tanımlıdır.
/// Bir sonraki sürümde (`SchemaV2`) bu sınıflara **dokunulmaz**: V2 için modellerin
/// kopyası oluşturulur, değişiklik orada yapılır ve aşağıdaki `typealias`'lar V2'yi
/// gösterecek şekilde güncellenir. Böylece eski kullanıcıların veritabanı V1 tanımıyla
/// okunup `KaimonMigrationPlan` üzerinden V2'ye taşınabilir.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    /// Adlar bilerek `SchemaV1.` ile yazıldı: dosyanın altındaki typealias'lar ileride
    /// yeni sürümü gösterdiğinde bu liste yine V1 modellerini göstermeli.
    static var models: [any PersistentModel.Type] {
        [
            SchemaV1.LearningItemProgress.self,
            SchemaV1.LearningSessionState.self,
            SchemaV1.DailyActivity.self,
            SchemaV1.UserProgress.self,
            SchemaV1.UserLevelProgress.self
        ]
    }
}

/// Uygulamanın kullandığı güncel şema. Yeni sürüm eklendiğinde yalnızca bu satır
/// ve aşağıdaki `typealias`'lar değişir; uygulama kodu model adlarını kullanmaya devam eder.
typealias KaimonCurrentSchema = SchemaV1

typealias LearningItemProgress = SchemaV1.LearningItemProgress
typealias LearningSessionState = SchemaV1.LearningSessionState
typealias DailyActivity = SchemaV1.DailyActivity
typealias UserProgress = SchemaV1.UserProgress
typealias UserLevelProgress = SchemaV1.UserLevelProgress

// MARK: - Göç planı

/// Şema sürümleri arasındaki geçişler.
///
/// Yeni bir sürüm eklerken:
/// 1. `SchemaV2` tanımla ve `schemas` listesinin sonuna ekle.
/// 2. `stages` listesine `V1 → V2` aşamasını ekle. Yalnızca alan ekleme/silme gibi
///    basit değişikliklerde `.lightweight`, veri dönüştürme gerekiyorsa `.custom` kullan.
/// 3. Eklenen her yeni alanın bir varsayılan değeri olsun; yoksa lightweight göç başarısız olur.
enum KaimonMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
