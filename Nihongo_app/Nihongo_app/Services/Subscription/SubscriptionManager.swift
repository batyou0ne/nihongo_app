import Foundation
import FirebaseFunctions
import StoreKit
import Observation
import os

enum PurchaseOutcome {
    case success
    case pending
    case cancelled
}

/// StoreKit 2 tabanlı abonelik yöneticisi. Tek doğruluk kaynağı: `isPro`.
/// - Ürünleri yükler, satın alma / geri yükleme işlemlerini yürütür
/// - `Transaction.updates` ile yenileme, iptal ve iadeleri canlı dinler
/// - Mevcut hakları (`currentEntitlements`) App Store imzalarıyla doğrular
/// - Hakları sunucuya (`verifyPurchase`) gönderir; sunucu kararı AI kotası gibi sunucu
///   tarafındaki sınırları belirler (plan madde 9). Pro = StoreKit Pro diyor VEYA sunucu Pro diyor.
@Observable
@MainActor
final class SubscriptionManager {
    static let shared = SubscriptionManager()

    private(set) var products: [Product] = []
    private(set) var entitlement: ProEntitlement = .free
    private(set) var isLoadingProducts = false
    private(set) var isPurchasing = false
    private(set) var lastError: String?

    /// Satın almanın sunucuda hesaba bağlanma durumu (ödeme ekranı gösterir).
    private(set) var verificationState: PurchaseVerificationState = .idle
    /// Sunucunun bu hesap için verdiği son karar.
    private(set) var serverEntitlement: ServerEntitlement = .none
    /// `serverEntitlement` hangi hesaba ait; hesap değişince eski karar kullanılmaz.
    @ObservationIgnored private var serverEntitlementUID: String?
    /// Aynı işlemleri kısa sürede tekrar tekrar göndermemek için son gönderim.
    @ObservationIgnored private var lastVerification: (uid: String, jws: [String], at: Date)?
    /// Açılışta birden fazla yerden (`init`, hesap değişimi, işlem güncellemesi) gelen arka plan
    /// isteklerini tek çağrıya indirmek ve başarısızlıktan hemen sonra tekrar denememek için.
    @ObservationIgnored private var isVerifying = false
    @ObservationIgnored private var lastFailedAttempt: Date?
    @ObservationIgnored private lazy var verifyFunction: HTTPSCallable =
        Functions.functions(region: "europe-west1").httpsCallable("verifyPurchase")

    #if DEBUG
    /// Geliştirme sırasında Pro'yu StoreKit olmadan açıp kapatmak için.
    var debugForcePro: Bool = UserDefaults.standard.bool(forKey: "debugForcePro") {
        didSet { UserDefaults.standard.set(debugForcePro, forKey: "debugForcePro") }
    }
    #endif

    var isPro: Bool {
        #if DEBUG
        if debugForcePro { return true }
        #endif
        if entitlement.isPro { return true }
        guard let uid = AuthService.shared.accountUID, uid == serverEntitlementUID else { return false }
        return serverEntitlement.isActive()
    }

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Subscription")

    private init() {
        updatesTask = listenForTransactions()
        Task { await refresh() }
    }

    deinit { updatesTask?.cancel() }

    // MARK: - Ürünler

    func loadProducts() async {
        guard products.isEmpty else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let fetched = try await Product.products(for: SubscriptionPlan.allProductIDs)
            products = fetched.sorted {
                (SubscriptionPlan(rawValue: $0.id)?.sortOrder ?? 99) < (SubscriptionPlan(rawValue: $1.id)?.sortOrder ?? 99)
            }
            // Ürün yoksa ödeme ekranı bunu kendi "planlar yüklenemedi" alanında gösterir;
            // ayrıca `lastError` yazılmaz, yoksa aynı mesaj iki kez görünür.
            if products.isEmpty {
                logger.error("StoreKit ürün döndürmedi")
            }
        } catch {
            logger.error("Ürünler yüklenemedi: \(String(describing: error), privacy: .public)")
        }
    }

    func product(for plan: SubscriptionPlan) -> Product? {
        products.first { $0.id == plan.rawValue }
    }

    // MARK: - Satın alma

    @discardableResult
    func purchase(_ product: Product) async -> PurchaseOutcome {
        isPurchasing = true
        lastError = nil
        defer { isPurchasing = false }
        do {
            // İşlem hesaba bağlanır; sunucu başka hesabın işlemini kabul etmez.
            var options: Set<Product.PurchaseOption> = []
            if let uid = AuthService.shared.accountUID {
                options.insert(.appAccountToken(PurchaseAccountToken.make(uid: uid)))
            }
            let result = try await product.purchase(options: options)
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refresh(userInitiated: true)
                return .success
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            logger.error("Satın alma başarısız: \(String(describing: error), privacy: .public)")
            lastError = L10n.storePurchaseFailed
            return .cancelled
        }
    }

    /// "Satın Alımları Geri Yükle" (App Store zorunluluğu).
    func restorePurchases() async {
        lastError = nil
        do {
            try await AppStore.sync()
        } catch {
            logger.error("Geri yükleme başarısız: \(String(describing: error), privacy: .public)")
            lastError = L10n.storeRestoreFailed
        }
        await refresh(userInitiated: true)
    }

    /// Ödeme ekranındaki "Tekrar Dene": hakları sunucuya yeniden gönderir.
    func retryVerification() async {
        await refresh(userInitiated: true)
    }

    /// Hesap değişti (giriş, çıkış, başka hesap): önceki hesabın sunucu kararı bırakılır,
    /// yeni hesap için haklar yeniden gönderilir.
    func accountDidChange() async {
        serverEntitlement = .none
        serverEntitlementUID = nil
        lastVerification = nil
        lastFailedAttempt = nil
        verificationState = .idle
        await refresh()
    }

    // MARK: - Hak durumu

    /// Mevcut geçerli işlemlerden entitlement'ı yeniden hesaplar ve sunucuya bildirir.
    /// - Parameter userInitiated: Satın alma / geri yükleme sonrası; ödeme ekranında durum
    ///   gösterilir ve son gönderimden bu yana değişiklik olmasa da sunucuya sorulur.
    func refresh(userInitiated: Bool = false) async {
        var best: ProEntitlement = .free
        var signedTransactions: [String] = []

        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, SubscriptionPlan(rawValue: transaction.productID) != nil,
               signedTransactions.count < VerifyPurchaseRequest.maxTransactions {
                signedTransactions.append(result.jwsRepresentation)
            }
            guard let transaction = try? checkVerified(result),
                  let plan = SubscriptionPlan(rawValue: transaction.productID),
                  transaction.revocationDate == nil else { continue }

            if let expiry = transaction.expirationDate, expiry < Date() { continue }

            // Birden fazla geçerli abonelik varsa (ör. plan değişimi sırasında) en geç biten gösterilir.
            if case .pro(_, let current) = best, let current,
               let expiry = transaction.expirationDate, expiry <= current { continue }
            best = .pro(plan: plan, expiresAt: transaction.expirationDate)
        }
        entitlement = best
        await verifyWithServer(signedTransactions, userInitiated: userInitiated)
    }

    // MARK: - Sunucu doğrulaması

    /// Hakları `verifyPurchase` fonksiyonuna gönderir. Hesap yoksa yapılmaz (sunucu
    /// kararı hesaba yazılır). Başarısızlık Pro'yu kapatmaz: StoreKit Pro diyorsa uygulama
    /// Pro kalır; yalnızca sunucu tarafı (AI kotası) güncellenmemiş olur.
    private func verifyWithServer(_ signedTransactions: [String], userInitiated: Bool) async {
        guard let uid = AuthService.shared.accountUID else { return }
        if !userInitiated {
            if isVerifying { return }
            if let last = lastVerification, last.uid == uid, last.jws == signedTransactions,
               Date().timeIntervalSince(last.at) < 10 * 60 {
                return
            }
            if let failed = lastFailedAttempt, Date().timeIntervalSince(failed) < 60 { return }
        }

        if userInitiated { verificationState = .verifying }
        isVerifying = true
        defer { isVerifying = false }
        do {
            let result = try await verifyFunction.call(["signedTransactions": signedTransactions])
            let data = try JSONSerialization.data(withJSONObject: result.data)
            let decision = try ServerEntitlement.decoder.decode(ServerEntitlement.self, from: data)
            // Yanıt gelene kadar hesap değiştiyse karar eski hesaba aittir; kullanılmaz.
            guard AuthService.shared.accountUID == uid else { return }
            serverEntitlement = decision
            serverEntitlementUID = uid
            lastVerification = (uid, signedTransactions, Date())
            lastFailedAttempt = nil
            if userInitiated {
                // Gönderilecek işlem yoksa (ör. geri yüklenecek satın alma yok) gösterilecek bir bağlantı da yok.
                // İşlem var ama sunucu Pro saymadıysa (ör. işlem bu hesaba bağlı değil) başarısız gösterilir.
                if signedTransactions.isEmpty {
                    verificationState = .idle
                } else {
                    verificationState = decision.isPro ? .verified : .failed
                }
            }
            logger.info("Sunucu hak kararı alındı (Pro: \(decision.isPro, privacy: .public))")
        } catch {
            logger.error("Hak doğrulaması başarısız: \(String(describing: error), privacy: .public)")
            lastFailedAttempt = Date()
            if userInitiated { verificationState = .failed }
        }
    }

    // MARK: - Dahili

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if let transaction = try? self.checkVerified(result) {
                    await transaction.finish()
                }
                await self.refresh()
            }
        }
    }

    private nonisolated func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified: throw StoreKitError.unknown
        case .verified(let safe): return safe
        }
    }
}
