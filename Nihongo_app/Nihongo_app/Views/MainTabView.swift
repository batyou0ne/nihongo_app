import SwiftUI
import SwiftData

/// Ana sekmeler (plan madde 5). Sistem `TabView` kullanılır: yalnızca seçili sekme
/// erişilebilirlik ağacında yer alır, sekmeye dönülünce ekranın `onAppear`'ı çalışır.
/// Tam ekran çalışma ekranları sekme çubuğunu kendileri gizler:
/// `.toolbar(.hidden, for: .tabBar)`.
struct MainTabView: View {
    /// Giriş/çıkışta ekranlar yeni veritabanıyla baştan kurulur (`NihongoApp`);
    /// kullanıcı aynı sekmede kalsın diye seçim sahne düzeyinde saklanır.
    @SceneStorage("mainTab.selectedTab") private var selectedTab: Int = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext

    /// iPhone sekme çubuğu en fazla 5 öğe gösterir. Okuma, Ana ekrandaki karttan açılır
    /// (madde 11'de sekmeler yeniden gruplanacak).
    private static let tabValues: Set<Int> = [0, 1, 2, 3, 4]

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(L10n.tabHome, systemImage: "house.fill", value: 0) {
                HomeView()
            }
            Tab(L10n.tabAlphabet, systemImage: "character.ja", value: 1) {
                AlphabetMainView()
            }
            Tab(L10n.tabGrammar, systemImage: "doc.text.fill", value: 2) {
                GrammarMainView()
            }
            Tab(L10n.tabVocabulary, systemImage: "character.book.closed.fill", value: 3) {
                VocabularyMainView()
            }
            // Arama rolü: çubuğun yanında ayrı düğme olur; iPhone'daki 5 sekme sınırına
            // sayılmaz, böylece "Daha fazla" menüsü çıkmaz.
            Tab(L10n.tabDictionary, systemImage: "magnifyingglass", value: 4, role: .search) {
                DictionaryView()
            }
        }
        .tint(Theme.accent)
        .onAppear {
            // Eski sürümde seçili kalmış Okuma sekmesi (5) artık Ana ekranda.
            if !Self.tabValues.contains(selectedTab) { selectedTab = 0 }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .active {
                TimeTrackingService.shared.appDidBecomeActive()
            } else if oldPhase == .active && (newPhase == .inactive || newPhase == .background) {
                TimeTrackingService.shared.appWillResignActive(context: modelContext)
            }
        }
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [LearningItemProgress.self, UserProgress.self, LearningSessionState.self], inMemory: true)
}
