import FirebaseAppCheck
import FirebaseCore

/// Firebase App Check sağlayıcısını seçer. Sunucudaki `chat` fonksiyonu App Check
/// jetonu olmayan istekleri reddeder; böylece yalnızca gerçek Kaimon uygulaması AI'a erişebilir.
///
/// - DEBUG (simülatör ve geliştirme derlemeleri): `AppCheckDebugProvider`. İlk çalıştırmada
///   Xcode konsoluna bir debug jetonu yazar; bu jeton Firebase konsolunda
///   App Check > Apps > Kaimon iOS > Manage debug tokens altına eklenmelidir.
/// - Release (TestFlight / App Store): `AppAttestProvider`. App Attest yetkisi
///   (`com.apple.developer.devicecheck.appattest-environment`) ücretli Apple Developer
///   üyeliği gerektirir; kurulum adımları `docs/setup-ai-proxy.md` içinde.
final class KaimonAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        #if DEBUG
        return AppCheckDebugProvider(app: app)
        #else
        return AppAttestProvider(app: app)
        #endif
    }
}
