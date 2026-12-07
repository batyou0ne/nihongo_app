import Foundation

// MARK: - Hesap geçişinde ilerleme verisinin el değiştirmesi (plan madde 3)
//
// İlerleme her kullanıcı için ayrı bir SwiftData dosyasında durur (`progress_<uid>.store`).
// Kullanıcı kimliği değiştiğinde (misafir → var olan hesap, çıkış, ilk açılış) hangi
// dosyanın açılacağına bu dosyadaki saf kural karar verir. Dosya işlemleri
// `ProgressStoreFiles`, akışın yönetimi `AccountTransitionService` içindedir.

/// Bir ilerleme dosyasının içeriğinin özeti. Seçim ekranında iki tarafı karşılaştırmak
/// ve dosyanın "boş" olup olmadığına karar vermek için kullanılır.
struct ProgressSummary: Equatable, Sendable {
    /// En az bir kez çalışılmış öğe sayısı (`LearningItemProgress` kaydı).
    let studiedItemCount: Int
    /// Öğrenilmiş sayılan öğe sayısı.
    let learnedItemCount: Int
    /// Çalışma yapılan gün sayısı (`DailyActivity` kaydı).
    let activeDayCount: Int
    let totalXP: Int
    /// Son çalışma tarihi (`DailyActivity` ya da `UserProgress` kaydından).
    let lastStudyDate: Date?

    static let empty = ProgressSummary(
        studiedItemCount: 0, learnedItemCount: 0, activeDayCount: 0, totalXP: 0, lastStudyDate: nil
    )

    /// Kullanıcının kaybetmekten rahatsız olacağı bir ilerleme yoksa `true`.
    /// `UserProgress` ve `UserLevelProgress` kayıtları ölçüte girmez: uygulama bunları
    /// her yeni dosyada kendiliğinden oluşturuyor (bkz. plan madde 6).
    var isEmpty: Bool {
        studiedItemCount == 0 && activeDayCount == 0 && totalXP == 0
    }
}

/// Kullanıcı kimliği değişmeden hemen önce kaydedilen bilgi.
/// Uygulama geçişin ortasında kapanırsa bir sonraki açılışta karar yine verilebilsin
/// diye kalıcı olarak (`UserDefaults`) saklanır.
struct PendingAccountTransition: Codable, Equatable, Sendable {
    /// Geçişten önceki ilerleme dosyasının kimliği (`progress_<id>.store`).
    /// Kimlik henüz yokken açılan dosya için `ProgressStoreFiles.guestStoreID` kullanılır.
    let previousStoreID: String
    /// Önceki kimlik misafir (anonim) miydi? Yalnızca misafir verisi yeni hesaba taşınır.
    let wasAnonymous: Bool
    let createdAt: Date
}

/// Yeni kimlik için hangi ilerleme dosyasının açılacağı.
enum StoreHandoffDecision: Equatable, Sendable {
    /// Yeni kimliğin kendi dosyası açılır, başka bir şey yapılmaz.
    case useTarget
    /// Misafirin dosyası yeni kimliğin dosyası yapılır (hedef boş ya da yok).
    /// Hedefte dosya varsa silinmez, yedeklenir.
    case adoptGuest(guestStoreID: String)
    /// İki tarafta da ilerleme var; kullanıcıya hangisinin kullanılacağı sorulur.
    case askUser(guestStoreID: String, guest: ProgressSummary, account: ProgressSummary)
}

/// Kullanıcının seçim ekranındaki cevabı.
enum StoreHandoffChoice: Equatable, Sendable {
    /// Bu cihazdaki (misafir) ilerleme kullanılır, hesabınki yedeklenir.
    case keepGuestProgress
    /// Hesaptaki ilerleme kullanılır, misafirinki yedeklenir.
    case keepAccountProgress
}

enum StoreHandoffPolicy {
    /// Kimlik değişince hangi dosyanın açılacağına karar verir. Yan etkisi yoktur.
    ///
    /// - Parameters:
    ///   - pending: Geçişten önce kaydedilen bilgi; yoksa ortada bir geçiş yoktur.
    ///   - newStoreID: Yeni kimliğin dosya kimliği.
    ///   - guest: Önceki dosyanın özeti. Dosya yoksa ya da okunamadıysa `nil`.
    ///   - target: Yeni kimliğin dosyasının özeti. Dosya yoksa `nil`.
    static func decide(
        pending: PendingAccountTransition?,
        newStoreID: String,
        guest: ProgressSummary?,
        target: ProgressSummary?
    ) -> StoreHandoffDecision {
        guard let pending,
              pending.wasAnonymous,                       // Hesaptan çıkışta hesabın verisi cihazda kalır, taşınmaz.
              pending.previousStoreID != newStoreID,      // Aynı kimlik (ör. anonim hesap bağlandı): değişiklik yok.
              let guest, !guest.isEmpty                   // Misafirin kaybedeceği bir şey yok.
        else {
            return .useTarget
        }

        guard let target, !target.isEmpty else {
            return .adoptGuest(guestStoreID: pending.previousStoreID)
        }
        return .askUser(guestStoreID: pending.previousStoreID, guest: guest, account: target)
    }
}
