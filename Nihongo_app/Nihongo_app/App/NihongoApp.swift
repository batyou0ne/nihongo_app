import SwiftUI
import SwiftData
import FirebaseCore
import FirebaseAuth
import FirebaseAppCheck
import GoogleSignIn

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // App Check sağlayıcısı FirebaseApp.configure()'dan önce ayarlanmalı.
        AppCheck.setAppCheckProviderFactory(KaimonAppCheckProviderFactory())
        FirebaseApp.configure()
        
        UNUserNotificationCenter.current().delegate = self
        
        return true
    }
    
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

@main
struct NihongoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    @State private var modelContainer: ModelContainer?
    /// Açık olan container'ın ait olduğu hesap; hesapsız gezinmede `nil`.
    @State private var containerAccountUID: String?
    /// Veritabanı açılırken kurtarma yoluna girildiyse kullanıcıya gösterilecek durum.
    @State private var storeRecovery: ModelContainerFactory.Recovery?

    private var auth: AuthService { .shared }

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.isResolved, let container = modelContainer {
                    MainTabView()
                        .modelContainer(container)
                        // Hesap değişince bütün ekranlar yeni veritabanıyla baştan kurulur.
                        .id(containerAccountUID ?? "browsing")
                } else {
                    LaunchSplashView()
                }
            }
            .task {
                // StoreKit işlem dinleyicisini başlat ve mevcut haklara bak.
                await SubscriptionManager.shared.refresh()
            }
            // Firebase kayıtlı oturumu geri yükleyince ve hesap her değiştiğinde doğru veritabanını aç.
            .onChange(of: AccountState(isResolved: auth.isResolved, uid: auth.accountUID), initial: true) { _, state in
                guard state.isResolved else { return }
                loadModelContainer(forAccount: state.uid)
            }
            .onOpenURL { url in
                // Google giriş akışının OAuth geri dönüşü (URL şeması).
                GIDSignIn.sharedInstance.handle(url)
            }
            .alert(
                L10n.storeRecoveryTitle,
                isPresented: Binding(
                    get: { storeRecovery != nil },
                    set: { if !$0 { storeRecovery = nil } }
                )
            ) {
                Button(L10n.ok, role: .cancel) { storeRecovery = nil }
            } message: {
                Text(storeRecovery == .inMemoryOnly
                     ? L10n.storeRecoveryInMemoryMessage
                     : L10n.storeRecoveryResetMessage)
            }
        }
    }

    /// Hesap varsa onun veritabanını, yoksa gezinme için bellek içi boş bir veritabanı kurar.
    /// Hesabın dosyası açılamazsa çökme yerine kurtarma yoluna girer ve durumu
    /// kullanıcıya bildirir (bkz. `ModelContainerFactory`).
    private func loadModelContainer(forAccount uid: String?) {
        guard modelContainer == nil || uid != containerAccountUID else { return }
        containerAccountUID = uid
        guard let uid else {
            modelContainer = ModelContainerFactory.makeBrowsingContainer()
            return
        }
        let result = ModelContainerFactory.makeContainer(forAccount: uid)
        modelContainer = result.container
        if let recovery = result.recovery {
            storeRecovery = recovery
        }
    }
}

/// Veritabanı seçimini belirleyen auth durumu.
private struct AccountState: Equatable {
    let isResolved: Bool
    let uid: String?
}
