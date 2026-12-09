import Foundation
import FirebaseFunctions
import StoreKit
import Observation
import os

enum PurchaseOutcome {
    case success
    case pending
    case cancelled
    /// Giriş yapılmadığı için satın alma başlatılmadı.
    case requiresAccount
}

/// StoreKit 2 tabanlı abonelik yöneticisi. Tek doğruluk kaynağı: `isPro`.
/// - Ürünleri yükler, satın alma / geri yükleme işlemlerini yürütür
/// - `Transaction.updates` ile yenileme, iptal ve iadeleri canlı dinler
/// - Mevcut hakları (`currentEntitlements`) App Store imzalarıyla doğrular
/// - Hakları sunucuya (`verifyPurchase`) gönderir; sunucu kararı AI kotası gibi sunucu
///   tarafındaki sınırları belirler (plan madde 9). Pro = StoreKit Pro diyor VEYA sunucu Pro diyor.
/// - Pro hesaba bağlıdır: satın alma yalnızca giriş yapılmışken yapılır ve StoreKit'teki bir
///   işlem yalnızca `appAccountToken`'ı giriş yapılan hesabınkiyle eşleşiyorsa Pro sayılır.
///   Aynı Apple Kimliğiyle başka bir Kaimon hesabına geçildiğinde Pro o hesaba taşınmaz.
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
    /// Bir doğrulama isteğinin kimliği: hangi hesap için hangi işlemler.
    private struct VerificationKey: Equatable {
        let uid: String
        let jws: [String]
    }
    /// Aynı işlemleri kısa sürede tekrar tekrar göndermemek için son başarılı gönderim.
    @ObservationIgnored private var lastVerification: (key: VerificationKey, at: Date)?
    /// Sürmekte olan istek. Aynı hesap ve işlemler için gelen ikinci çağrı (ör. satın alma sonrası
    /// `refresh` ile `Transaction.updates` üst üste düştüğünde) yeni istek açmaz, bunu bekler.
    /// Başka hesap için gelen çağrı ise beklemez, kendi isteğini açar.
    @ObservationIgnored private var inFlight: (key: VerificationKey, task: Task<ServerEntitlement?, Never>)?
    /// Arka plan isteği başarısız olduysa hemen tekrar denememek için.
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
        lastError = nil
        // Hesapsız satın alma yapılmaz: işlem hesaba bağlanmazsa ne sunucu ne uygulama Pro sayar.
        guard let uid = AuthService.shared.accountUID else {
            lastError = L10n.purchaseRequiresAccount
            return .requiresAccount
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            // İşlem hesaba bağlanır; sunucu ve uygulama başka hesabın işlemini kabul etmez.
            let options: Set<Product.PurchaseOption> = [.appAccountToken(PurchaseAccountToken.make(uid: uid))]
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
        guard AuthService.shared.hasAccount else {
            lastError = L10n.purchaseRequiresAccount
            return
        }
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
        // Açılışta hesap kapsayıcısı ilk kez kurulduğunda da çağrılır; hesap aslında aynıysa
        // (karar ya da süren istek bu hesaba aitse) sıfırlamaya gerek yok, tekrar gönderim de engellenir.
        let uid = AuthService.shared.accountUID
        if uid != nil, uid == serverEntitlementUID || uid == inFlight?.key.uid {
            await refresh()
            return
        }
        serverEntitlement = .none
        serverEntitlementUID = nil
        lastVerification = nil
        lastFailedAttempt = nil
        verificationState = .idle
        // Önceki hesabın süren isteği bırakılır (sonucu zaten hesap kontrolünde atılır).
        inFlight = nil
        await refresh()
    }

    // MARK: - Hak durumu

    /// Mevcut geçerli işlemlerden entitlement'ı yeniden hesaplar ve sunucuya bildirir.
    /// - Parameter userInitiated: Satın alma / geri yükleme sonrası; ödeme ekranında durum
    ///   gösterilir ve son gönderimden bu yana değişiklik olmasa da sunucuya sorulur.
    func refresh(userInitiated: Bool = false) async {
        var best: ProEntitlement = .free
        var signedTransactions: [String] = []
        // Hesap yoksa hiçbir işlem Pro sayılmaz.
        let accountToken = AuthService.shared.accountUID.map { PurchaseAccountToken.make(uid: $0) }
        var hasOtherAccountPurchase = false

        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result),
                  let plan = SubscriptionPlan(rawValue: transaction.productID),
                  transaction.revocationDate == nil else { continue }

            if let expiry = transaction.expirationDate, expiry < Date() { continue }

            // Yalnızca bu hesaba bağlı işlemler: Apple Kimliği aynı olsa da başka bir
            // Kaimon hesabıyla (ya da hesapsız) alınmış abonelik bu hesaba Pro vermez.
            guard let accountToken, transaction.appAccountToken == accountToken else {
                hasOtherAccountPurchase = true
                continue
            }
            if signedTransactions.count < VerifyPurchaseRequest.maxTransactions {
                signedTransactions.append(result.jwsRepresentation)
            }

            // Birden fazla geçerli abonelik varsa (ör. plan değişimi sırasında) en geç biten gösterilir.
            if case .pro(_, let current) = best, let current,
               let expiry = transaction.expirationDate, expiry <= current { continue }
            best = .pro(plan: plan, expiresAt: transaction.expirationDate)
        }
        entitlement = best

        // Satın alma / geri yükleme sonrası bu hesaba ait işlem yoksa ama Apple Kimliğinde başka
        // hesaba bağlı geçerli bir abonelik varsa, kullanıcıya bunun nedeni gösterilir.
        let showsOtherAccount = userInitiated && accountToken != nil && signedTransactions.isEmpty && hasOtherAccountPurchase
        await verifyWithServer(signedTransactions, userInitiated: userInitiated && !showsOtherAccount)
        if showsOtherAccount && !isPro {
            verificationState = .otherAccount
        }
    }

    // MARK: - Sunucu doğrulaması

    /// Hakları `verifyPurchase` fonksiyonuna gönderir. Hesap yoksa yapılmaz (sunucu
    /// kararı hesaba yazılır). Başarısızlık Pro'yu kapatmaz: StoreKit Pro diyorsa uygulama
    /// Pro kalır; yalnızca sunucu tarafı (AI kotası) güncellenmemiş olur.
    private func verifyWithServer(_ signedTransactions: [String], userInitiated: Bool) async {
        guard let uid = AuthService.shared.accountUID else { return }
        let key = VerificationKey(uid: uid, jws: signedTransactions)

        // Aynı işlemler yakın zamanda doğrulandıysa sunucuya tekrar gidilmez. Kullanıcı başlattıysa
        // yalnızca Pro kararı tekrar kullanılır; "Pro değil" sonrası Tekrar Dene sunucuya yeniden sorar.
        if let last = lastVerification, last.key == key, serverEntitlementUID == uid {
            let age = Date().timeIntervalSince(last.at)
            if !userInitiated && age < 10 * 60 { return }
            if userInitiated && age < 30 && serverEntitlement.isPro {
                verificationState = signedTransactions.isEmpty ? .idle : .verified
                return
            }
        }
        if !userInitiated, inFlight == nil, let failed = lastFailedAttempt,
           Date().timeIntervalSince(failed) < 60 {
            return
        }

        if userInitiated { verificationState = .verifying }
        let task: Task<ServerEntitlement?, Never>
        if let current = inFlight, current.key == key {
            task = current.task
        } else {
            task = Task { await self.requestDecision(signedTransactions) }
            inFlight = (key, task)
        }
        let decision = await task.value
        if inFlight?.key == key { inFlight = nil }

        // Yanıt gelene kadar hesap değiştiyse karar eski hesaba aittir; kullanılmaz.
        guard AuthService.shared.accountUID == uid else { return }

        if let decision {
            serverEntitlement = decision
            serverEntitlementUID = uid
            lastVerification = (key, Date())
            lastFailedAttempt = nil
        } else {
            lastFailedAttempt = Date()
        }

        if userInitiated {
            // Gönderilecek işlem yoksa (ör. geri yüklenecek satın alma yok) gösterilecek bir bağlantı da yok.
            // İşlem var ama sunucu Pro saymadıysa (ör. işlem bu hesaba bağlı değil) başarısız gösterilir.
            if let decision {
                verificationState = signedTransactions.isEmpty ? .idle : (decision.isPro ? .verified : .failed)
            } else {
                verificationState = .failed
            }
        }
    }

    /// `verifyPurchase` çağrısı. Başarısızlıkta nil döner (ayrıntı loglanır).
    private func requestDecision(_ signedTransactions: [String]) async -> ServerEntitlement? {
        do {
            let result = try await verifyFunction.call(["signedTransactions": signedTransactions])
            let data = try JSONSerialization.data(withJSONObject: result.data)
            let decision = try ServerEntitlement.decoder.decode(ServerEntitlement.self, from: data)
            logger.info("Sunucu hak kararı alındı (Pro: \(decision.isPro, privacy: .public))")
            return decision
        } catch {
            logger.error("Hak doğrulaması başarısız: \(String(describing: error), privacy: .public)")
            return nil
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
