import Foundation

/// İlerleme senkronizasyonunun kullanıcıya gösterilen durumu (plan madde 4).
enum SyncStatus: Equatable, Sendable {
    /// Bu oturumda henüz eşitleme yapılmadı.
    case notSyncedYet
    /// Şu anda gönderiliyor ya da çekiliyor.
    case syncing
    /// Bütün değişiklikler bulutta.
    case upToDate(lastSyncedAt: Date)
    /// Bağlantı yok; değişiklikler cihazda bekliyor ve bağlantı gelince gönderilecek.
    case waitingForConnection(lastSyncedAt: Date?)
    /// Eşitleme başarısız oldu (ör. sunucu reddetti); tekrar denenebilir.
    case failed(lastSyncedAt: Date?)

    /// Kullanıcının "Tekrar dene" ile başlatabileceği bir durum mu?
    var canRetry: Bool {
        if case .failed = self { return true }
        return false
    }
}
