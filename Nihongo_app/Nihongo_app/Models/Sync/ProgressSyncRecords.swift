import Foundation
import CryptoKit

// MARK: - Bulut senkronizasyonu kayıtları (plan madde 4)
//
// Cihazdaki SwiftData modellerinin Firestore'daki karşılıkları. Kayıtlar platformdan
// bağımsızdır (Android de aynı belgeleri okuyup yazacak): yalnızca metin, sayı, tarih,
// dizi ve sözlük alanları kullanılır; Swift'e özgü kodlama (ör. JSON metni) yoktur.
//
// Firestore yolu: `users/{uid}/{koleksiyon}/{belgeKimliği}`
//
// | Koleksiyon | Model                  | Belge kimliği                      |
// |------------|------------------------|------------------------------------|
// | items      | LearningItemProgress   | SHA-256(itemID), küçük harf hex     |
// | sessions   | LearningSessionState   | SHA-256(moduleType), küçük harf hex |
// | daily      | DailyActivity          | "yyyy-MM-dd"                        |
// | levels     | UserLevelProgress      | "N5" … "N1"                         |
// | meta       | UserProgress           | "summary"                           |
//
// Öğe kimlikleri `/` içerebildiği için (ör. kelime anlamı "ben/kendim") belge kimliği
// olarak doğrudan kullanılamaz; özeti alınır, asıl kimlik belgenin içinde saklanır.

/// Senkronize edilen Firestore koleksiyonları.
enum SyncCollection: String, CaseIterable, Sendable {
    case items
    case sessions
    case daily
    case levels
    case meta

    /// `users/{uid}/{koleksiyon}`
    nonisolated func path(uid: String) -> String {
        "users/\(uid)/\(rawValue)"
    }
}

/// Firestore belge kimlikleri.
enum SyncDocumentID {
    /// `UserProgress` tek kayıt olduğu için sabit kimlik.
    nonisolated static let summary = "summary"

    /// Serbest metin kimlikler (öğe, modül) için güvenli belge kimliği.
    nonisolated static func hashed(_ rawID: String) -> String {
        SHA256.hash(data: Data(rawID.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Belgelerin kayıt biçimi sürümü. Alan anlamı değişirse artırılır; okuyan taraf
/// tanımadığı (daha yeni) sürümdeki belgeyi değiştirmeden bırakır.
enum SyncRecordFormat {
    nonisolated static let current = 1
}

/// Firestore'un saklayabildiği tarih aralığı (0001–9999 yılları) dışındaki tarihler
/// SDK'yı çökertir. Cihazda "bilinmiyor" anlamında tutulan `.distantPast` gibi
/// değerler bu yüzden kayda geçmeden güvenli aralığa çekilir.
enum SyncDate {
    /// "Bilinmiyor / en eski" için kullanılan tarih: 1970-01-01.
    nonisolated static let unknown = Date(timeIntervalSince1970: 0)
    /// 9000-01-01; Firestore sınırının epey altında.
    nonisolated static let latest = Date(timeIntervalSince1970: 221_845_392_000)

    nonisolated static func safe(_ date: Date) -> Date {
        min(max(date, unknown), latest)
    }

    nonisolated static func safe(_ date: Date?) -> Date? {
        date.map { safe($0) }
    }
}

/// Bütün senkronizasyon kayıtlarının ortak yüzü; eşitleme servisi kayıt türünden
/// bağımsız çalışsın diye.
protocol SyncRecord: Codable, Equatable, Sendable {
    nonisolated static var collection: SyncCollection { get }
    /// Firestore belge kimliği.
    nonisolated var documentID: String { get }
    nonisolated var format: Int { get }
    nonisolated var updatedAt: Date { get }
    /// İki kaydı `ProgressMerge` kurallarıyla birleştirir.
    nonisolated static func merged(_ a: Self, _ b: Self) -> Self
}

// MARK: - Kayıtlar

/// `LearningItemProgress` karşılığı.
nonisolated struct ItemProgressRecord: Codable, Equatable, Sendable {
    var itemID: String
    /// `LearnableItemKind.rawValue`
    var kind: String
    var easeFactor: Double
    var intervalDays: Int
    var repetitionCount: Int
    var dueDate: Date
    var lastReviewedDate: Date?
    var isLearned: Bool
    var needsReview: Bool
    /// Kaydın en son değiştirildiği an (değişikliği yapan cihazın saatiyle).
    var updatedAt: Date
    var format: Int = SyncRecordFormat.current
}

/// `LearningSessionState` karşılığı ("Kaldığın yer" başka cihazda da görünsün diye).
nonisolated struct SessionStateRecord: Codable, Equatable, Sendable {
    var moduleType: String
    var remainingItemIDs: [String]
    var wrongItemIDs: [String]
    var isCompleted: Bool
    var currentCardID: String?
    var totalAnswerCount: Int
    var wrongAnswerCounts: [String: Int]
    var lastOpenedAt: Date
    var updatedAt: Date
    var format: Int = SyncRecordFormat.current
}

/// `DailyActivity` karşılığı.
nonisolated struct DailyActivityRecord: Codable, Equatable, Sendable {
    /// "yyyy-MM-dd" (cihazın yerel gününe göre).
    var dateString: String
    var xpEarned: Int
    var itemsReviewed: Int
    var timeSpentSeconds: Int
    var updatedAt: Date
    var format: Int = SyncRecordFormat.current
}

/// `UserProgress` karşılığı (seri, XP).
nonisolated struct UserSummaryRecord: Codable, Equatable, Sendable {
    var currentStreak: Int
    var longestStreak: Int
    var lastStudyDate: Date?
    var totalItemsLearned: Int
    var totalXP: Int
    var createdAt: Date
    var updatedAt: Date
    var format: Int = SyncRecordFormat.current
}

/// `UserLevelProgress` karşılığı.
nonisolated struct LevelProgressRecord: Codable, Equatable, Sendable {
    /// "N5" … "N1"
    var level: String
    var isUnlocked: Bool
    var isCompleted: Bool
    var hasPassedGatewayExam: Bool
    var gatewayExamScore: Double?
    var gatewayExamDate: Date?
    var isSkippedViaPlacement: Bool
    /// Modül → tamamlanan bölüm indeksleri. Cihazda JSON metni olarak duran
    /// `completedPartsJSON` burada sözlük olarak tutulur.
    var completedParts: [String: [Int]]
    var lastUpdated: Date
    var updatedAt: Date
    var format: Int = SyncRecordFormat.current
}

// MARK: - SyncRecord uyumu

extension ItemProgressRecord: SyncRecord {
    nonisolated static var collection: SyncCollection { .items }
    nonisolated var documentID: String { SyncDocumentID.hashed(itemID) }
    nonisolated static func merged(_ a: Self, _ b: Self) -> Self { ProgressMerge.merge(a, b) }
}

extension SessionStateRecord: SyncRecord {
    nonisolated static var collection: SyncCollection { .sessions }
    nonisolated var documentID: String { SyncDocumentID.hashed(moduleType) }
    nonisolated static func merged(_ a: Self, _ b: Self) -> Self { ProgressMerge.merge(a, b) }
}

extension DailyActivityRecord: SyncRecord {
    nonisolated static var collection: SyncCollection { .daily }
    nonisolated var documentID: String { dateString }
    nonisolated static func merged(_ a: Self, _ b: Self) -> Self { ProgressMerge.merge(a, b) }
}

extension UserSummaryRecord: SyncRecord {
    nonisolated static var collection: SyncCollection { .meta }
    nonisolated var documentID: String { SyncDocumentID.summary }
    nonisolated static func merged(_ a: Self, _ b: Self) -> Self { ProgressMerge.merge(a, b) }
}

extension LevelProgressRecord: SyncRecord {
    nonisolated static var collection: SyncCollection { .levels }
    nonisolated var documentID: String { level }
    nonisolated static func merged(_ a: Self, _ b: Self) -> Self { ProgressMerge.merge(a, b) }
}
