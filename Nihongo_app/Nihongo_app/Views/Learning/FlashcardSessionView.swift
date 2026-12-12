import SwiftUI
import SwiftData

/// Ortak flashcard motoru: karakterler/kanjiler tek tek, tam ekran bir kart olarak gelir.
/// Her kartın altında 4 şık vardır — seçilen şık doğruysa yeşile, yanlışsa kırmızıya döner.
/// Cevaplandıktan sonra kart otomatik çevrilir ve arkasında bir özet + örnek kelime gösterilir.
/// Hem LearningView (Hiragana/Katakana) hem Kanji akışı bu bileşeni sarmalayarak kullanır.
///
/// Oturum devamlılığı: kullanıcı ekrandan çıkıp geri döndüğünde kaldığı karta devam eder;
/// yanlış yapılan kartlar hafızada (SwiftData'da) tutulur ve tüm kartlar bitince otomatik
/// olarak sadece onlarla yeni bir tur başlar — bu, art arda bir turda hepsi doğru bilinene
/// kadar sürer.
struct FlashcardSessionView<Item: FlashcardItem>: View {
    let sessionKey: String
    let itemKind: LearnableItemKind
    let allItems: [Item]
    let distractorPool: [Item]
    let accentColor: Color
    let title: String

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var progressByID: [String: LearningItemProgress] = [:]
    @State private var quizViewModel: QuizViewModel<Item>?
    @State private var sessionState: LearningSessionState?
    @State private var isFlipped = false
    @State private var isPresentingQuiz = false
    @State private var hasRecordedStreak = false
    @State private var showHint = false
    @State private var autoAdvanceTask: Task<Void, Never>?
    @State private var didSetup = false
    @State private var showLessonComplete = false
    @State private var sessionEarnedXP = 0
    @State private var completedStreak = 0
    @State private var didStreakIncrease = false

    /// Toplam öğe sayısı üzerinden "kalıcı olarak ustalaşılan" oran. `remainingItemIDs` +
    /// `wrongItemIDs` her zaman "henüz bitmemiş" öğeleri temsil eder (tur değişse bile bu
    /// toplam sabit kalır), bu yüzden bu ikisinin dışındakiler gerçekten ustalaşılmış demektir.
    private var moduleProgress: Double {
        guard let session = sessionState, !allItems.isEmpty else { return 0 }
        let inPlay = session.remainingItemIDs.count + session.wrongItemIDs.count
        return Double(max(0, allItems.count - inPlay)) / Double(allItems.count)
    }

    private var moduleProgressLabel: String {
        guard let session = sessionState else { return "" }
        let inPlay = session.remainingItemIDs.count + session.wrongItemIDs.count
        let mastered = max(0, allItems.count - inPlay)
        return L10n.learnedCount(mastered, allItems.count)
    }

    var body: some View {
        Group {
            if let quizViewModel {
                if sessionState?.isCompleted == true {
                    completionView(quizViewModel)
                } else {
                    flashcardContent(quizViewModel)
                }
            } else {
                SwiftUI.ProgressView()
            }
        }
        .background(Theme.paper)
        .navigationTitle(title)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .bold))
                        Text(L10n.backButton)
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundStyle(Theme.ink)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button(L10n.quickQuiz) {
                    isPresentingQuiz = true
                }
                .tint(accentColor)
            }
        }
        .sheet(isPresented: $isPresentingQuiz) {
            NavigationStack {
                QuizView(
                    questions: allItems,
                    itemKind: itemKind,
                    accentColor: accentColor,
                    progressLookup: { progressByID[$0] }
                )
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            guard !didSetup else { return }
            didSetup = true
            syncProgress()
            setupSession()
        }
        .onChange(of: allItems.count) { _, newCount in
            if newCount > 0 && quizViewModel == nil {
                syncProgress()
                setupSession()
            }
        }
        .onDisappear {
            autoAdvanceTask?.cancel()
        }
        .fullScreenCover(isPresented: $showLessonComplete) {
            LessonCompleteView(
                xpGained: sessionEarnedXP,
                streak: completedStreak,
                streakIncreased: didStreakIncrease,
                ringColor: accentColor
            ) {
                showLessonComplete = false
            }
        }
    }

    // MARK: - İlerleme kaydı (SpacedRepetitionService için)

    private func syncProgress() {
        let kind = itemKind
        // Dikkat: #Predicate ile enum karşılaştırması ($0.itemKind == kind) SwiftData'da
        // desteklenmiyor ve çalışma zamanında hata fırlatıyor. Bu, mevcut kayıtların hiç
        // bulunamamasına, her açılışta aynı itemID'lerle sıfır kayıtların upsert edilmesine
        // ve oturumdaki ilerleme güncellemelerinin kaybolmasına yol açıyordu. Bu yüzden
        // tüm kayıtlar çekilip tür filtresi bellekte yapılıyor.
        let descriptor = FetchDescriptor<LearningItemProgress>()
        let existing = ((try? modelContext.fetch(descriptor)) ?? []).filter { $0.itemKind == kind }

        var byID: [String: LearningItemProgress] = [:]
        for progress in existing where byID[progress.itemID] == nil {
            byID[progress.itemID] = progress
        }

        for item in allItems where byID[item.id] == nil {
            let newProgress = LearningItemProgress(itemID: item.id, itemKind: kind)
            modelContext.insert(newProgress)
            byID[item.id] = newProgress
        }
        try? modelContext.save()
        progressByID = byID
    }

    // MARK: - Oturum (kaldığı yerden devam + yanlışları tekrar turu)

    private func setupSession() {
        let key = sessionKey
        let descriptor = FetchDescriptor<LearningSessionState>(predicate: #Predicate { $0.moduleType == key })
        let existing = (try? modelContext.fetch(descriptor))?.first

        let session: LearningSessionState
        if let existing {
            session = existing
        } else {
            session = LearningSessionState(moduleType: key, remainingItemIDs: allItems.map(\.id).shuffled())
            modelContext.insert(session)
        }

        // Ana ekrandaki "Kaldığın yer" kartı en son açılan oturumu bu damgaya göre seçer.
        session.lastOpenedAt = .now

        // Öğe seti değişmiş olabilir (ör. "Tekrar Çalış" oturumlarında liste küçülür);
        // artık geçerli olmayan id'ler temizlenir ki tur boş kartlarla açılmasın.
        let validIDs = Set(allItems.map(\.id))
        session.remainingItemIDs.removeAll { !validIDs.contains($0) }
        session.wrongItemIDs.removeAll { !validIDs.contains($0) }

        if session.isCompleted {
            // Daha önce tüm kartlar art arda doğru bilinerek tamamlanmıştı;
            // tekrar açıldığında sıfırdan yeni bir pratik turu başlatıyoruz.
            session.isCompleted = false
            session.wrongItemIDs = []
            session.remainingItemIDs = allItems.map(\.id).shuffled()
            resetSessionStats(session)
        } else if session.remainingItemIDs.isEmpty && !session.wrongItemIDs.isEmpty {
            // Kaldığımız yer "ana tur bitti, tekrar turu bekleniyor" noktasıydı.
            session.remainingItemIDs = session.wrongItemIDs.shuffled()
            session.wrongItemIDs = []
        } else if session.remainingItemIDs.isEmpty {
            session.remainingItemIDs = allItems.map(\.id).shuffled()
            resetSessionStats(session)
        }

        try? modelContext.save()
        sessionState = session
        startRound(with: session.remainingItemIDs)
    }

    /// `ids`'i sıraya koyar (daha önce ekranda olan kart varsa en başa alır, geri kalanı
    /// karıştırır), sonra bu sabit sırayla bir QuizViewModel oluşturur — kullanıcı ekrandan
    /// çıkıp geri döndüğünde tam olarak bıraktığı kartla karşılaşır. Şık havuzu olarak
    /// `distractorPool`'u (genelde tüm modül) veriyoruz ki küçük tekrar turlarında bile 4 şık çıksın.
    private func startRound(with ids: [String]) {
        var orderedIDs = ids
        if let currentID = sessionState?.currentCardID, let idx = orderedIDs.firstIndex(of: currentID) {
            orderedIDs.remove(at: idx)
            orderedIDs.shuffle()
            orderedIDs.insert(currentID, at: 0)
        } else {
            orderedIDs.shuffle()
        }

        let itemsByID = Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
        let items = orderedIDs.compactMap { itemsByID[$0] }

        let vm = QuizViewModel(
            questions: items,
            itemKind: itemKind,
            modelContext: modelContext,
            progressLookup: { progressByID[$0] },
            shuffled: false,
            distractorPool: distractorPool
        )
        quizViewModel = vm
        isFlipped = false
        syncCurrentCard(vm)
    }

    /// O an ekranda olan kartın id'sini oturuma yazar (bkz. LearningSessionState.currentCardID).
    private func syncCurrentCard(_ vm: QuizViewModel<Item>?) {
        sessionState?.currentCardID = vm?.currentQuestion?.id
        try? modelContext.save()
    }

    /// Yeni bir oturum başlarken özet istatistiklerini sıfırlar.
    private func resetSessionStats(_ session: LearningSessionState) {
        session.totalAnswerCount = 0
        session.wrongAnswerCounts = [:]
    }

    /// Her cevaptan hemen sonra çağrılır: öğe artık "kalan" değildir; yanlışsa tekrar turu
    /// listesine eklenir, özet sayaçları güncellenir ve öğe "Tekrar Çalış" listesine
    /// işaretlenir. Kullanıcı ekrandan çıksa bile bunlar kayıtlı kalır.
    private func recordAnswer(for item: Item, correct: Bool) {
        guard let session = sessionState else { return }
        session.totalAnswerCount += 1
        session.remainingItemIDs.removeAll { $0 == item.id }
        
        let isRetry = session.wrongAnswerCounts[item.id] != nil
        if !isRetry {
            if let progress = progressByID[item.id] {
                let wasLearned = progress.isLearned
                SpacedRepetitionService.shared.updateProgress(for: progress, correct: correct)
                
                if correct {
                    let action: XPManager.XPAction = wasLearned ? .cardReviewed : .newCardLearned
                    sessionEarnedXP += action.points
                    XPManager.shared.addXP(action: action, context: modelContext)
                }
            }
        }

        if correct {
            session.wrongItemIDs.removeAll { $0 == item.id }
        } else {
            if !session.wrongItemIDs.contains(item.id) {
                session.wrongItemIDs.append(item.id)
            }
            session.wrongAnswerCounts[item.id, default: 0] += 1
            progressByID[item.id]?.needsReview = true
        }
        try? modelContext.save()
    }

    /// Bir tur bittiğinde (son karta cevap verilip ileri geçildiğinde) çağrılır. Yanlış
    /// yapılan öğe varsa modülü bitirmek yerine sadece onlarla yeni bir tur açar — kullanıcı
    /// tüm kartları art arda doğru yapana kadar bu döngü sürer.
    private func handleRoundCompletionIfNeeded(_ vm: QuizViewModel<Item>) {
        guard let session = sessionState else { return }

        if session.wrongItemIDs.isEmpty {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                isFlipped = false
                vm.moveToNext()
                session.isCompleted = true
            }
            try? modelContext.save()
        } else {
            let retryIDs = session.wrongItemIDs.shuffled()
            session.remainingItemIDs = retryIDs
            session.wrongItemIDs = []
            try? modelContext.save()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                isFlipped = false
                startRound(with: retryIDs)
            }
        }
    }

    // MARK: - Akış (tek tek gelen kartlar)

    @ViewBuilder
    private func flashcardContent(_ vm: QuizViewModel<Item>) -> some View {
        VStack(spacing: 24) {
            VStack(spacing: 4) {
                SwiftUI.ProgressView(value: moduleProgress)
                    .tint(accentColor)
                Text(moduleProgressLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)

            if let question = vm.currentQuestion {
                flipCard(question)
                    .id(question.id)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                    .padding(.horizontal)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard isFlipped else { return }
                        autoAdvanceTask?.cancel()
                        advanceToNext(vm)
                    }
                    
                if !isFlipped {
                    if vm.currentQuestionModeIsAlternate, let hint = question.contextHint {
                        VStack(spacing: 4) {
                            Text(hint.translation)
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryInk)
                                .multilineTextAlignment(.center)
                                .padding(.top, 4)
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 4)
                    } else if let hint = question.contextHint {
                        if showHint {
                            VStack(spacing: 4) {
                                Text(hint.sentence)
                                    .font(Theme.japanese(18, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                                    .multilineTextAlignment(.center)
                                Text(hint.translation)
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryInk)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.horizontal)
                            .padding(.bottom, 4)
                        } else {
                            Button(L10n.hintButton) {
                                withAnimation { showHint = true }
                            }
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.secondaryInk)
                            .padding(.bottom, 4)
                        }
                    }
                }

                optionsGrid(vm)

                // Doğru cevapta otomatik geçilir; yanlışta kullanıcı örnek kelimeyi
                // inceleyip karta dokunarak kendi geçer (bkz. flipCard'daki tap gesture).
                if isFlipped && vm.isAnswerCorrect == false {
                    Text(L10n.tapToContinue)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding(.top)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: vm.currentIndex)
        .onChange(of: vm.currentIndex) { _, _ in
            showHint = false
        }
    }

    @ViewBuilder
    private func flipCard(_ item: Item) -> some View {
        ZStack {
            cardFace {
                VStack(spacing: 10) {
                    if let reading = item.promptReading {
                        Text(reading)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Theme.secondaryInk)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                    }
                    
                    let isAlt = quizViewModel?.currentQuestionModeIsAlternate == true
                    let promptText = isAlt ? (item.alternatePrompt ?? item.prompt) : item.prompt
                    let fontSize: CGFloat = isAlt ? 24 : 80
                    
                    if itemKind == .hiraganaCharacter || itemKind == .katakanaCharacter {
                        Text(promptText)
                            .font(Theme.japanese(fontSize, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .minimumScaleFactor(0.3)
                            .lineLimit(1)
                    } else {
                        FuriganaText(text: promptText, font: Theme.japanese(fontSize, weight: .bold), color: Theme.ink)
                            .minimumScaleFactor(0.3)
                            .lineLimit(isAlt ? 3 : 1)
                    }
                    if itemKind != .hiraganaCharacter && itemKind != .katakanaCharacter {
                        Button {
                            AudioService.shared.speak(item.speechText)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .foregroundStyle(accentColor)
                        }
                        .accessibilityLabel(L10n.listenButton)
                    }
                }
            }
            .opacity(isFlipped ? 0 : 1)

            cardFace {
                exampleWordsView(item)
            }
            .opacity(isFlipped ? 1 : 0)
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        // İki yüz aynı ZStack'te: yükseklik uzun olan yüze göre belirlenir, çevirince değişmez.
    }

    /// En az 220 pt; içerik (ör. arka yüzdeki örnek kelimeler) sığmazsa büyür, ama boş alanı doldurmaz.
    private func cardFace<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding()
            .frame(maxWidth: .infinity, minHeight: 220)
            .background(Rectangle().fill(Theme.paper))
            .overlay(Rectangle().strokeBorder(Theme.accent, lineWidth: 2))
    }

    private func exampleWordsView(_ item: Item) -> some View {
        VStack(spacing: 10) {
            // Sorulan karakter/kelime cevapla birlikte görünür kalır.
            if itemKind == .hiraganaCharacter || itemKind == .katakanaCharacter {
                Text(item.prompt)
                    .font(Theme.japanese(48, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            } else {
                FuriganaText(text: item.prompt, font: Theme.japanese(32, weight: .bold), color: Theme.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }

            Text(item.flipRecap)
                .font(Theme.japanese(17, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)

            if item.exampleWords.isEmpty {
                // Örnek kelimesi olmayan öğelerde (ör. kelime kartları) kartın
                // arkasında doğru cevap (anlam) gösterilir.
                Text(item.correctAnswer)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
            } else {
                ForEach(item.exampleWords, id: \.hiragana) { word in
                    VStack(spacing: 2) {
                        Text(word.hiragana)
                            .font(.system(size: 20, weight: .bold))
                        Text("\(word.romaji) · \(word.turkishMeaning)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
    }

    // MARK: - 4 şıklı seçim

    @ViewBuilder
    private func optionsGrid(_ vm: QuizViewModel<Item>) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(vm.options, id: \.self) { option in
                optionButton(option, vm: vm)
            }
        }
        .padding(.horizontal)
    }

    private func optionButton(_ option: String, vm: QuizViewModel<Item>) -> some View {
        let state = optionState(option, vm: vm)

        return Button {
            guard vm.selectedAnswer == nil, let item = vm.currentQuestion else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                vm.submitAnswer(option)
            }
            let isCorrect = (vm.isAnswerCorrect == true)
            recordAnswer(for: item, correct: isCorrect)
            
            // Haptic & Sound Feedback
            if isCorrect {
                FeedbackManager.shared.playSuccess()
                AudioService.shared.playCorrectSound()
            } else {
                FeedbackManager.shared.playError()
                AudioService.shared.playWrongSound()
            }
            
            autoAdvanceTask = Task {
                try? await Task.sleep(for: .seconds(0.7))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                    isFlipped = true
                }
                if vm.isAnswerCorrect == true {
                    try? await Task.sleep(for: .seconds(2.8))
                    guard !Task.isCancelled else { return }
                    advanceToNext(vm)
                }
            }
        } label: {
            HStack(spacing: 6) {
                if let symbol = state.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .heavy))
                        .accessibilityHidden(true)
                }
                Text(option)
                    .font(.system(size: 17, weight: .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 68) // Metin kaç satır olursa olsun tüm şıklar aynı boyutta.
            .background(state.background)
            .foregroundStyle(state.foreground)
            .overlay(Rectangle().strokeBorder(state.border, lineWidth: 2))
            .opacity(state == .dimmed ? 0.45 : 1)
        }
        .disabled(vm.selectedAnswer != nil)
        .accessibilityValue(state.accessibilityValue)
    }

    /// Cevaptan sonra her şıkkın görünümü: doğru şık her zaman işaretlenir, yanlış
    /// seçilen ayrıca gösterilir, diğerleri soluklaşır.
    private enum OptionState: Equatable {
        case idle, correct, wrong, dimmed

        var background: Color {
            switch self {
            case .correct: Theme.success
            case .wrong: Theme.error
            case .idle, .dimmed: Theme.surface
            }
        }
        var foreground: Color {
            switch self {
            case .correct, .wrong: Theme.onAccent
            case .idle, .dimmed: Theme.ink
            }
        }
        var border: Color {
            switch self {
            case .correct: Theme.success
            case .wrong: Theme.error
            case .idle, .dimmed: Theme.ink
            }
        }
        var symbol: String? {
            switch self {
            case .correct: "checkmark"
            case .wrong: "xmark"
            case .idle, .dimmed: nil
            }
        }
        var accessibilityValue: String {
            switch self {
            case .correct: L10n.answerCorrectA11y
            case .wrong: L10n.answerWrongA11y
            case .idle, .dimmed: ""
            }
        }
    }

    private func optionState(_ option: String, vm: QuizViewModel<Item>) -> OptionState {
        guard let selected = vm.selectedAnswer, let item = vm.currentQuestion else { return .idle }
        let correctAnswer = vm.currentQuestionModeIsAlternate ? (item.alternateAnswer ?? item.correctAnswer) : item.correctAnswer
        if option == correctAnswer { return .correct }
        if option == selected { return .wrong }
        return .dimmed
    }

    private func advanceToNext(_ vm: QuizViewModel<Item>) {
        if vm.currentIndex + 1 >= vm.questions.count {
            handleRoundCompletionIfNeeded(vm)
        } else {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                isFlipped = false
                vm.moveToNext()
            }
            syncCurrentCard(vm)
        }
    }

    // MARK: - Bitiş

    private func completionView(_ vm: QuizViewModel<Item>) -> some View {
        let itemsByID = Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
        let wrongItems = (sessionState?.wrongAnswerCounts ?? [:])
            .compactMap { id, count -> SessionSummaryItem? in
                guard let item = itemsByID[id] else { return nil }
                return SessionSummaryItem(id: id, prompt: item.prompt, detail: item.flipRecap, wrongCount: count)
            }
            .sorted { $0.wrongCount > $1.wrongCount }

        return SessionSummaryView(
            totalAnswers: sessionState?.totalAnswerCount ?? vm.questions.count,
            wrongItems: wrongItems,
            onFinish: { dismiss() }
        )
        .onAppear { recordStreakIfNeeded() }
    }

    private func recordStreakIfNeeded() {
        guard !hasRecordedStreak, sessionState?.isCompleted == true else { return }
        hasRecordedStreak = true

        let userProgress = UserProgressService.shared.record(in: modelContext)
        let prevStreak = userProgress?.activeStreak ?? 0
        userProgress?.recordStudySession()
        let newStreak = userProgress?.activeStreak ?? 0

        completedStreak = newStreak
        didStreakIncrease = (newStreak > prevStreak)
        if sessionEarnedXP == 0 {
            sessionEarnedXP = max(allItems.count * 2, 10)
        }
        showLessonComplete = true

        // Seviye ve bölüm ilerlemesini kaydet (Intra/Inter-level gating)
        if let (module, level, partIdx) = Self.parseSessionKey(sessionKey) {
            LevelProgressionService.shared.markPartCompleted(
                module: module,
                level: level,
                partIndex: partIdx,
                context: modelContext
            )
        }

        try? modelContext.save()
    }

    private static func parseSessionKey(_ key: String) -> (module: String, level: JLPTLevel, partIndex: Int)? {
        let prefixes = [("kanji_", "kanji"), ("vocab_", "vocab")]
        for (prefix, mod) in prefixes {
            if key.hasPrefix(prefix) {
                let rest = key.dropFirst(prefix.count)
                let pieces = rest.components(separatedBy: "_part")
                if pieces.count == 2,
                   let level = JLPTLevel(rawValue: pieces[0]),
                   let number = Int(pieces[1]), number > 0 {
                    return (mod, level, number - 1)
                }
            }
        }
        return nil
    }
}
