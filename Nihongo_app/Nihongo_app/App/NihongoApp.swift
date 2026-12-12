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
    /// Hesap değişince bir önceki veritabanı bir süre daha açık tutulur: kapanmakta olan
    /// eski ekranlar (ör. çıkışta kapanan Hesap sayfasının arkasındaki Ana ekran) hâlâ
    /// onun context'ini kullanabilir ve kapanmış veritabanına yazmak uygulamayı çökertir.
    /// Bir sonraki hesap değişiminde bırakılır.
    @State private var retiredContainer: ModelContainer?
    @Environment(\.scenePhase) private var scenePhase

    private var auth: AuthService { .shared }

    /// DEBUG derlemesinde `-themeGallery` argümanıyla açılınca tasarım sistemi önizlemesi gösterilir.
    private static var showsThemeGallery: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-themeGallery")
        #else
        false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if Self.showsThemeGallery {
                    #if DEBUG
                    ThemeGalleryView()
                    #endif
                } else if auth.isResolved, let container = modelContainer {
                    MainTabView()
                        .modelContainer(container)
                        // Hesap değişince bütün ekranlar yeni veritabanıyla baştan kurulur.
                        .id(containerAccountUID ?? "browsing")
                } else {
                    LaunchSplashView()
                }
            }
            .task {
                // İçerik JSON'ları arka planda bir kez çözülür; ekranlar önbellekten okur.
                await ContentStore.preload()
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
            // Öne gelince buluttaki değişiklikleri al; arka plana geçerken bekleyenleri gönder.
            .onChange(of: scenePhase) { _, phase in
                guard containerAccountUID != nil else { return }
                switch phase {
                case .active: ProgressSyncService.shared.requestSync()
                case .background: ProgressSyncService.shared.syncBeforeSuspension()
                default: break
                }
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
        retiredContainer = modelContainer
        containerAccountUID = uid
        // Pro kararının sunucu tarafı hesaba bağlı; yeni hesap için yeniden doğrulanır.
        Task { await SubscriptionManager.shared.accountDidChange() }
        guard let uid else {
            ProgressSyncService.shared.stop()
            let browsing = ModelContainerFactory.makeBrowsingContainer()
            UserProgressService.shared.prepare(context: browsing.mainContext)
            modelContainer = browsing
            return
        }
        let result = ModelContainerFactory.makeContainer(forAccount: uid)
        // Seri/XP kaydı ekranlar açılmadan önce hazırlanır (çift kayıtlar burada birleşir).
        UserProgressService.shared.prepare(context: result.container.mainContext)
        modelContainer = result.container
        if let recovery = result.recovery {
            storeRecovery = recovery
        }
        // Yalnızca bellek içi kurtarma veritabanı açıldıysa eşitleme yapılmaz:
        // geçmişi kalıcı olmadığı için her açılışta boş bir veritabanı buluta yazılmaya çalışılırdı.
        if result.recovery == .inMemoryOnly {
            ProgressSyncService.shared.stop()
        } else {
            // Dosya sıfırlandıysa eski eşitleme durumu geçersizdir; ilerleme buluttan baştan çekilir.
            ProgressSyncService.shared.start(
                container: result.container,
                uid: uid,
                isFreshStore: result.recovery != nil
            )
        }
    }
}

/// Veritabanı seçimini belirleyen auth durumu.
private struct AccountState: Equatable {
    let isResolved: Bool
    let uid: String?
}
