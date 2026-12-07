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
    @State private var currentUid: String? = nil
    /// Veritabanı açılırken kurtarma yoluna girildiyse kullanıcıya gösterilecek durum.
    @State private var storeRecovery: ModelContainerFactory.Recovery?

    var body: some Scene {
        WindowGroup {
            Group {
                if let container = modelContainer {
                    MainTabView()
                        .modelContainer(container)
                        .id(currentUid ?? "anonymous")
                } else {
                    ProgressView()
                }
            }
            .task {
                // Oturum yoksa sessizce anonim oturum aç; kullanıcı daha
                // sonra hesap bağladığında uid korunur.
                await AuthService.shared.signInAnonymouslyIfNeeded()
            }
            .task {
                // StoreKit işlem dinleyicisini başlat ve mevcut haklara bak.
                await SubscriptionManager.shared.refresh()
            }
            .onAppear {
                let uid = AuthService.shared.currentUser?.uid
                self.currentUid = uid
                loadModelContainer(for: uid)
            }
            .onChange(of: AuthService.shared.currentUser?.uid) { oldValue, newValue in
                self.currentUid = newValue
                loadModelContainer(for: newValue)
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

    /// Kullanıcıya özel veritabanını kurar. Açılamazsa çökme yerine kurtarma yoluna girer
    /// ve durumu kullanıcıya bildirir (bkz. `ModelContainerFactory`).
    private func loadModelContainer(for uid: String?) {
        let result = ModelContainerFactory.makeContainer(for: uid)
        modelContainer = result.container
        if let recovery = result.recovery {
            storeRecovery = recovery
        }
    }
}
