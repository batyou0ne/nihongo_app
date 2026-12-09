import Foundation
import Observation

/// Pro'ya özel özellikler. UI katmanı yalnızca bu enum üzerinden kilit sorar.
enum ProFeature {
    case unlimitedAIChat
    case lockedContent      // Ücretsiz sınırın ötesindeki ünite/bölümler
    case unlimitedExams
    case adFree
}

/// Ücretsiz kullanıcı sınırları — tek yerden ayarlanır.
enum FreeTierLimits {
    static let dailyAIMessages = 3
    /// Kelime/Kanji/Dilbilgisi'nde ücretsiz açık bölüm sayısı.
    static let freeUnitsPerModule = 2
    static let dailyExams = 1
}

/// Günlük kota sayacı (cihaz yerel, gün değişince sıfırlanır).
struct DailyQuota {
    let key: String
    let limit: Int
    /// Kota sunucuda tutuluyorsa gün UTC'ye göre değişir (`functions/src/quota.ts › utcDay`);
    /// böylece yerel önbellek sunucudan farklı saatte sıfırlanmaz.
    var usesUTCDay = false
    private let defaults = UserDefaults.standard

    private var dayKey: String { "quota.\(key).day" }
    private var countKey: String { "quota.\(key).count" }
    private var bonusKey: String { "quota.\(key).bonus" }
    private var serverLimitKey: String { "quota.\(key).serverLimit" }

    private func rolloverIfNeeded() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = usesUTCDay ? TimeZone(identifier: "UTC")! : .current
        let today = calendar.startOfDay(for: Date()).timeIntervalSince1970
        if defaults.double(forKey: dayKey) != today {
            defaults.set(today, forKey: dayKey)
            defaults.set(0, forKey: countKey)
            defaults.set(0, forKey: bonusKey)
            defaults.set(0, forKey: serverLimitKey)
        }
    }

    var used: Int { rolloverIfNeeded(); return defaults.integer(forKey: countKey) }
    var bonus: Int { rolloverIfNeeded(); return defaults.integer(forKey: bonusKey) }
    /// Sunucunun bugün bildirdiği günlük sınır; henüz bildirmediyse nil.
    var serverLimit: Int? {
        rolloverIfNeeded()
        let value = defaults.integer(forKey: serverLimitKey)
        return value > 0 ? value : nil
    }
    private var effectiveLimit: Int { serverLimit ?? limit }
    var remaining: Int { max(0, effectiveLimit + bonus - used) }

    func consume() {
        rolloverIfNeeded()
        defaults.set(used + 1, forKey: countKey)
    }

    /// Sunucunun bildirdiği kalan hakka (ve biliniyorsa günlük sınıra) göre yerel sayacı eşitler.
    /// Asıl kota sunucudadır; yerel sayaç yalnızca arayüzde kalan hakkı göstermek içindir.
    func syncRemaining(_ serverRemaining: Int, limit serverLimit: Int? = nil) {
        rolloverIfNeeded()
        if let serverLimit, serverLimit > 0 {
            defaults.set(serverLimit, forKey: serverLimitKey)
        }
        let total = effectiveLimit + bonus
        let clamped = min(max(0, serverRemaining), total)
        defaults.set(total - clamped, forKey: countKey)
    }

    /// Ödüllü reklam vb. ile ek hak ekler (reklam aşamasında kullanılacak).
    func grantBonus(_ amount: Int) {
        rolloverIfNeeded()
        defaults.set(bonus + amount, forKey: bonusKey)
    }
}

/// Özellik erişim kararlarını veren merkezi servis.
@Observable
@MainActor
final class FeatureGate {
    static let shared = FeatureGate()

    /// Kota değişimlerinde SwiftUI'nin yenilenmesi için tetikleyici.
    private(set) var revision = 0

    private let aiQuota = DailyQuota(key: "ai", limit: FreeTierLimits.dailyAIMessages, usesUTCDay: true)
    private let examQuota = DailyQuota(key: "exam", limit: FreeTierLimits.dailyExams)

    private var subscription: SubscriptionManager { .shared }

    func isUnlocked(_ feature: ProFeature) -> Bool {
        subscription.isPro
    }

    /// Bölüm indeksi (0'dan) ücretsiz mi?
    func isUnitAvailable(index: Int) -> Bool {
        subscription.isPro || index < FreeTierLimits.freeUnitsPerModule
    }

    // MARK: AI sohbet kotası

    var remainingAIMessages: Int? {
        _ = revision
        return subscription.isPro ? nil : aiQuota.remaining
    }

    var canSendAIMessage: Bool {
        subscription.isPro || aiQuota.remaining > 0
    }

    /// Sunucunun bugün bildirdiği günlük AI sınırı (banner'da "3/5" için); bilinmiyorsa nil.
    var aiMessageLimit: Int? {
        _ = revision
        return aiQuota.serverLimit
    }

    /// AI kotası sunucuda tutulur (`functions/src/quota.ts`). Her yanıttan sonra
    /// sunucunun bildirdiği kalan hak ve sınır buraya yazılır ki arayüzdeki sayaç doğru kalsın.
    /// Pro kullanıcıda da yazılır: sunucu Pro'yu (yüksek sınır) yerelden önce bilebilir.
    func syncAIQuota(remaining: Int, limit: Int? = nil) {
        aiQuota.syncRemaining(remaining, limit: limit)
        revision += 1
    }

    func grantAIBonus(_ amount: Int) {
        aiQuota.grantBonus(amount)
        revision += 1
    }

    // MARK: Sınav kotası

    var canStartExam: Bool {
        subscription.isPro || examQuota.remaining > 0
    }

    func recordExam() {
        guard !subscription.isPro else { return }
        examQuota.consume()
        revision += 1
    }
}
