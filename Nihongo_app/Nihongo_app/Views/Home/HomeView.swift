import SwiftUI
import SwiftData

/// Uygulamanın giriş ekranı (tasarım: plan madde 10). Üstte logo ve Pro/hesap düğmeleri,
/// altında (varsa) "Kaldığın yer" öne çıkan kartı, sonra seri kartı ile Tekrar/İlerleme
/// kartları ve en altta pratik listesi (sohbet, AI, hikayeler).
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var userProgressRecords: [UserProgress]
    @Query private var allProgress: [LearningItemProgress]
    
    private var reviewItems: [LearningItemProgress] {
        let now = Date()
        return allProgress.filter { $0.needsReview || ($0.isLearned && $0.dueDate <= now) }
    }
    /// En son açılan oturum başta; "Kaldığın yer" kartı bunun ilkini kullanır.
    @Query(sort: \LearningSessionState.lastOpenedAt, order: .reverse)
    private var sessions: [LearningSessionState]

    @State private var showSignIn = false
    @State private var showChat = false
    @State private var showPaywall = false
    /// "Devam et" ile açılan oturum. `fullScreenCover(item:)` hedefi doğrudan alır;
    /// ayrı bir Bool ile açınca içerik eski (boş) hedefi okuyup beyaz ekran gösterebiliyordu.
    @State private var selectedResumeTarget: ResumeTarget?
    /// İçerik JSON'larından üretilir; body içinde dosya okumamak için oturumlar değişince
    /// `.task(id:)` ile hesaplanır.
    @State private var resume: ResumeTarget?

    /// Kayıt veritabanı kurulunca `UserProgressService` tarafından oluşturulur; ekran yalnızca okur.
    private var userProgress: UserProgress? { userProgressRecords.first }

    /// En az bir kez doğru bilinen öğe sayısı (ProgressOverviewView ile aynı ölçüt).
    private var learnedTotal: Int {
        allProgress.filter { $0.repetitionCount >= 1 }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xLarge) {
                    header

                    if let resume {
                        HeroCard(
                            systemImage: "rectangle.stack",
                            eyebrow: L10n.resumeLabel,
                            title: resume.title,
                            value: "\(resume.done)",
                            valueSuffix: "/\(resume.total)",
                            fraction: resume.fraction,
                            actionTitle: L10n.resumeButton
                        ) {
                            selectedResumeTarget = resume
                        }
                    }

                    reviewSection

                    practiceSection
                }
                .padding(.horizontal, Theme.Spacing.large)
                .padding(.bottom, Theme.Spacing.xxLarge)
            }
            .scrollIndicators(.hidden)
            .themeScreenBackground()
            // Başlık ve eylemler içerikteki `PageHeader`'da; sistem çubuğu yalnızca alt sayfalarda.
            .toolbarVisibility(.hidden, for: .navigationBar)
            .fullScreenCover(item: $selectedResumeTarget) { target in
                NavigationStack {
                    resumeDestination(target)
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .sheet(isPresented: $showSignIn) {
                if AuthService.shared.hasAccount {
                    AccountView()
                } else {
                    SignInView()
                }
            }
            .fullScreenCover(isPresented: $showChat) {
                NavigationStack {
                    ChatView()
                }
            }
            .onAppear {
                LevelProgressionService.shared.ensureInitialProgress(context: modelContext)
            }
            // Oturumlar değişince (çalışma, buluttan eşitleme) kart hemen güncellenir.
            .task(id: ResumeTarget.Fingerprint(sessions: sessions)) {
                resume = ResumeTarget(sessions: sessions)
            }
        }
        .tint(Theme.accent)
    }

    // MARK: - Başlık

    private var header: some View {
        PageHeader {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xSmall) {
                Text(L10n.appLogo)
                    .font(Theme.japanese(30, weight: .bold))
                    .foregroundStyle(Theme.accent)
                Text(L10n.appName)
                    .themeFont(.cardTitle)
                    .foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.appName)
            .accessibilityAddTraits(.isHeader)
        } trailing: {
            CircleIconButton(
                systemImage: SubscriptionManager.shared.isPro ? "crown.fill" : "crown",
                accessibilityLabel: L10n.proName,
                style: .surfaceAccent
            ) {
                showPaywall = true
            }
            CircleIconButton(
                systemImage: AuthService.shared.hasAccount ? "person.crop.circle.badge.checkmark" : "person",
                accessibilityLabel: AuthService.shared.hasAccount ? L10n.accountTitle : L10n.signInTitle
            ) {
                showSignIn = true
            }
        }
    }

    // MARK: - Tekrar ve ilerleme

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            SectionHeader(L10n.sectionReview)

            streakCard

            CardGrid {
                NavigationLink {
                    AccountRequiredView {
                        ReviewListView()
                    }
                } label: {
                    StatCard(
                        systemImage: "arrow.triangle.2.circlepath",
                        title: L10n.reviewTitle,
                        value: "\(reviewItems.count)",
                        unit: reviewItems.isEmpty ? L10n.reviewNoItems : L10n.reviewWaitingUnit,
                        // Bekleyen öğe varsa ikon kabında vermilyon nokta çıkar.
                        showsBadge: !reviewItems.isEmpty
                    )
                }
                .buttonStyle(.themeCard)

                NavigationLink {
                    ProgressOverviewView()
                } label: {
                    StatCard(
                        systemImage: "chart.bar",
                        title: L10n.progressTitle,
                        value: "\(learnedTotal)",
                        unit: L10n.learnedUnit
                    )
                }
                .buttonStyle(.themeCard)
            }
        }
    }

    /// Seri kartı: üstte seri metni, altında son 7 gün (soldan sağa 6 gün önce → bugün).
    private var streakCard: some View {
        let streak = userProgress?.activeStreak ?? 0

        return VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
            HStack(spacing: Theme.Spacing.small) {
                IconChip(systemImage: "flame", tint: streak > 0 ? Theme.accentText : Theme.secondaryInk)
                Text(streak > 0 ? L10n.streakText(streak) : L10n.noStreak)
                    .themeFont(.cardTitle)
                    .foregroundStyle(streak > 0 ? Theme.ink : Theme.secondaryInk)
            }
            StreakDays(days: streakDays)
        }
        .themeCard()
        .accessibilityElement(children: .combine)
    }

    private var streakDays: [StreakDays.Day] {
        let calendar = Calendar.current
        let today = Date()
        return (0..<7).reversed().map { daysAgo in
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            return StreakDays.Day(
                id: daysAgo,
                label: L10n.weekdayShort(date),
                isStudied: userProgress?.didStudy(daysAgo: daysAgo) ?? false,
                isToday: daysAgo == 0
            )
        }
    }

    // MARK: - Pratik

    private var practiceSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            SectionHeader(L10n.sectionPractice)

            NavigationLink {
                AccountRequiredView {
                    ScenarioListView()
                }
            } label: {
                ListRowCard(systemImage: "person.2", title: L10n.scenarioPractice, subtitle: L10n.scenarioPracticeSubtitle)
            }
            .buttonStyle(.themeCard)

            AccountGatedButton {
                showChat = true
            } label: {
                ListRowCard(systemImage: "message", title: L10n.aiChat, subtitle: L10n.aiChatSubtitle)
            }
            .buttonStyle(.themeCard)

            NavigationLink {
                ReadingMainView()
            } label: {
                ListRowCard(systemImage: "book", title: L10n.readingCardTitle, subtitle: L10n.readingCardSubtitle)
            }
            .buttonStyle(.themeCard)
        }
    }

    // MARK: - Kaldığın yer

    @ViewBuilder
    private func resumeDestination(_ target: ResumeTarget) -> some View {
        switch target.module {
        case .hiragana:
            LearningView(characterType: .hiragana)
        case .katakana:
            LearningView(characterType: .katakana)
        case .kanji(let level, let index):
            let parts = ContentStore.kanjiParts(level: level)
            if parts.indices.contains(index) {
                FlashcardSessionView(
                    sessionKey: target.sessionKey,
                    itemKind: .kanji,
                    allItems: parts[index],
                    distractorPool: ContentStore.loadKanji(level: level),
                    accentColor: Theme.accent,
                    title: target.title
                )
            }
        case .vocabulary(let level, let index):
            let parts = ContentStore.vocabularyParts(level: level)
            if parts.indices.contains(index) {
                FlashcardSessionView(
                    sessionKey: target.sessionKey,
                    itemKind: .vocabularyWord,
                    allItems: parts[index],
                    distractorPool: ContentStore.loadVocabulary(level: level),
                    accentColor: Theme.accent,
                    title: target.title
                )
            }
        }
    }
}

// MARK: - Kaldığın yer hedefi

/// Ana ekrandaki "Kaldığın yer" kartının gösterdiği oturum. `LearningSessionState.moduleType`
/// (ör. "vocab_N5_part3") ayrıştırılıp hem okunabilir başlığa hem de açılacak ekrana çevrilir.
/// Gramer modülü LearningSessionState kullanmadığı için burada yer almaz; "Tekrar Çalış"
/// oturumları (review_*) da kasten dışarıda bırakıldı — onların kendi girişi var.
struct ResumeTarget: Hashable, Identifiable {
    var id: String { sessionKey }

    enum Module: Hashable {
        case hiragana
        case katakana
        case kanji(level: String, index: Int)
        case vocabulary(level: String, index: Int)
    }

    let sessionKey: String
    let module: Module
    let title: String
    let done: Int
    let total: Int

    /// Kartı etkileyen oturum alanları; biri değişince kart yeniden hesaplanır.
    struct Fingerprint: Hashable {
        private let entries: [Entry]

        private struct Entry: Hashable {
            let moduleType: String
            let lastOpenedAt: Date
            let inPlayCount: Int
            let isCompleted: Bool
        }

        init(sessions: [LearningSessionState]) {
            entries = sessions.map {
                Entry(
                    moduleType: $0.moduleType,
                    lastOpenedAt: $0.lastOpenedAt,
                    inPlayCount: $0.remainingItemIDs.count + $0.wrongItemIDs.count,
                    isCompleted: $0.isCompleted
                )
            }
        }
    }

    var fraction: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }

    /// Verilen oturumlar arasından (en yeniden eskiye sıralı gelir) kartta
    /// gösterilebilecek ilkini seçer.
    init?(sessions: [LearningSessionState]) {
        // Hiç açılmamış oturumun tarihi cihazda `.distantPast`, buluttan gelince
        // `SyncDate.unknown` (1970) olur; ikisi de "açılmadı" sayılır.
        for session in sessions where session.lastOpenedAt > SyncDate.unknown {
            if let target = ResumeTarget(session: session) {
                self = target
                return
            }
        }
        return nil
    }

    private init?(session: LearningSessionState) {
        let key = session.moduleType
        let module: Module
        let title: String
        let total: Int

        if key == CharacterType.hiragana.rawValue {
            module = .hiragana
            title = "Hiragana"
            total = LearnableItemKind.hiraganaCharacter.totalCount
        } else if key == CharacterType.katakana.rawValue {
            module = .katakana
            title = "Katakana"
            total = LearnableItemKind.katakanaCharacter.totalCount
        } else if let (level, index) = Self.parsePart(key, prefix: "kanji_") {
            let parts = ContentStore.kanjiParts(level: level)
            guard parts.indices.contains(index) else { return nil }
            module = .kanji(level: level, index: index)
            title = "\(level) Kanji's Part \(index + 1)"
            total = parts[index].count
        } else if let (level, index) = Self.parsePart(key, prefix: "vocab_") {
            let parts = ContentStore.vocabularyParts(level: level)
            guard parts.indices.contains(index) else { return nil }
            module = .vocabulary(level: level, index: index)
            title = "\(level) Words Part \(index + 1)"
            total = parts[index].count
        } else {
            return nil // review_* ve tanınmayan anahtarlar
        }

        // FlashcardSessionView'daki ölçütle aynı: turda hâlâ dolaşan öğeler dışındakiler bitmiş sayılır.
        let inPlay = session.remainingItemIDs.count + session.wrongItemIDs.count
        let done = max(0, total - inPlay)

        // Oturum bitmişse "kaldığın yer" diye bir şey kalmamıştır.
        guard !session.isCompleted, done < total else { return nil }

        self.sessionKey = key
        self.module = module
        self.title = title
        self.total = total
        self.done = done
    }

    /// "kanji_N5_part3" → ("N5", 2). Bölüm numarası 1'den başlar, dizi indeksi 0'dan.
    private static func parsePart(_ key: String, prefix: String) -> (level: String, index: Int)? {
        guard key.hasPrefix(prefix) else { return nil }
        let rest = key.dropFirst(prefix.count)          // "N5_part3"
        let pieces = rest.components(separatedBy: "_part")
        guard pieces.count == 2,
              let number = Int(pieces[1]), number > 0,
              !pieces[0].isEmpty else { return nil }
        return (pieces[0], number - 1)
    }
}

#Preview {
    HomeView()
        .modelContainer(for: [LearningItemProgress.self, UserProgress.self, LearningSessionState.self], inMemory: true)
}
