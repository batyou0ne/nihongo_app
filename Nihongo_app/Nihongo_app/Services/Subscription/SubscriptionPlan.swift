import Foundation

/// Kaimon Pro'nun satın alınabilir planları (yalnızca otomatik yenilenen abonelikler).
/// Ürün kimlikleri App Store Connect'te, yerel test için `Kaimon.storekit` dosyasında ve
/// sunucuda (`functions/src/entitlement.ts › PRODUCT_PLANS`) birebir aynı olmalıdır.
enum SubscriptionPlan: String, CaseIterable, Identifiable {
    case monthly  = "com.batuhankeskn0.kaimon.pro.monthly"
    case yearly   = "com.batuhankeskn0.kaimon.pro.yearly"

    var id: String { rawValue }

    /// Abonelik grubu kimliği (App Store Connect'teki grup ile eşleşmeli).
    static let groupID = "kaimon_pro"

    static var allProductIDs: [String] { allCases.map(\.rawValue) }

    /// Paywall'da ürünlerin sıralanması için.
    var sortOrder: Int {
        switch self {
        case .yearly: return 0
        case .monthly: return 1
        }
    }
}

/// Kullanıcının mevcut erişim durumu.
enum ProEntitlement: Equatable {
    case free
    case pro(plan: SubscriptionPlan, expiresAt: Date?)

    var isPro: Bool {
        if case .pro = self { return true }
        return false
    }
}
