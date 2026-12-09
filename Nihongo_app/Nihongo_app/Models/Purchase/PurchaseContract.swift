import Foundation
import CryptoKit

// MARK: - Satın alma doğrulaması kontratı (plan madde 9, Faz 1)
//
// Sunucu karşılığı: `functions/src/entitlement.ts`. Alan adları iki tarafta aynıdır.
//
// Akış (Faz 3'te bağlanacak):
//   1. Satın alırken `Product.PurchaseOption.appAccountToken(PurchaseAccountToken.make(uid:))`
//      verilir; işlem bu hesaba bağlanır.
//   2. `Transaction.currentEntitlements` içindeki işlemlerin `jwsRepresentation` değerleri
//      `VerifyPurchaseRequest` ile `verifyPurchase` fonksiyonuna gönderilir.
//   3. Yanıt `ServerEntitlement` olarak çözülür. Pro = StoreKit Pro diyor VEYA sunucu Pro diyor.

/// `verifyPurchase` istek gövdesi.
nonisolated struct VerifyPurchaseRequest: Encodable, Equatable, Sendable {
    /// StoreKit `VerificationResult.jwsRepresentation` değerleri. Boş dizi: "hakkım yok" bildirimi.
    let signedTransactions: [String]

    /// Sunucudaki üst sınırla aynı (`PURCHASE_LIMITS.maxTransactions`).
    static let maxTransactions = 10
}

/// Sunucunun verdiği Pro kararı (`verifyPurchase` yanıtı).
nonisolated struct ServerEntitlement: Decodable, Equatable, Sendable {
    enum Plan: String, Decodable, Sendable {
        case monthly, yearly
    }

    let isPro: Bool
    let plan: Plan?
    /// Hak yoksa ya da elle verilmiş süresiz bir hakta nil. Sunucu ISO 8601 gönderir (bkz. `decoder`).
    let expiresAt: Date?

    static let none = ServerEntitlement(isPro: false, plan: nil, expiresAt: nil)

    /// Karar hâlâ geçerli mi? Abonelik bitişi geçtiyse, sunucu yenilemeyi henüz görmemiş
    /// olsa bile Pro sayılmaz (StoreKit yenilemeyi ayrıca bildirir).
    func isActive(now: Date = .now) -> Bool {
        guard isPro else { return false }
        guard let expiresAt else { return true }
        return expiresAt > now
    }

    /// Yanıtı çözmek için kullanılacak çözücü (ISO 8601, kesirli saniyeli).
    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { container in
            let value = try container.singleValueContainer().decode(String.self)
            if let date = try? Date(value, strategy: .iso8601.year().month().day()
                .time(includingFractionalSeconds: true).timeZone(separator: .omitted)) {
                return date
            }
            if let date = try? Date(value, strategy: .iso8601) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "ISO 8601 tarih değil: \(value)"))
        }
        return decoder
    }
}

/// Firebase uid'sinden StoreKit `appAccountToken` UUID'si türetir. Sunucudaki
/// `appAccountTokenFor` ile aynı sonucu üretmeli (test vektörleri iki tarafta da var).
///
/// SHA-256("kaimon-account:" + uid) özetinin ilk 16 baytı; RFC 9562 sürüm 8 ve varyant
/// bitleri ayarlanır. uid'yi açıkça taşımaz ve geri çözülemez.
nonisolated enum PurchaseAccountToken {
    static func make(uid: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data("kaimon-account:\(uid)".utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80 // sürüm 8
        bytes[8] = (bytes[8] & 0x3f) | 0x80 // RFC varyantı
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

/// Satın almanın sunucuda doğrulanma durumu. Ödeme ekranı bu değeri gösterir
/// (`PurchaseVerificationStatusView`); Faz 3'te `SubscriptionManager` üretir.
nonisolated enum PurchaseVerificationState: Equatable, Sendable {
    /// Doğrulanacak bir şey yok ya da henüz başlamadı.
    case idle
    /// İşlemler sunucuya gönderildi, yanıt bekleniyor.
    case verifying
    /// Sunucu Pro kararını kaydetti.
    case verified
    /// Doğrulanamadı. StoreKit Pro dediyse uygulama Pro kalır; yalnızca sunucu
    /// tarafı (ör. AI kotası) güncellenmemiştir ve tekrar denenebilir.
    case failed
    /// Bu Apple Kimliğindeki geçerli satın alma başka bir Kaimon hesabına bağlı;
    /// tekrar denemek işe yaramaz, o hesapla giriş yapılmalı.
    case otherAccount
}
