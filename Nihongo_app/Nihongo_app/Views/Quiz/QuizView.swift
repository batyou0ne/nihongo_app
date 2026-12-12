import SwiftUI
import SwiftData

/// Çoktan seçmeli quiz ekranı. `Item` hem JapaneseCharacter hem Kanji olabilir
/// (bkz. QuizViewModel.swift'teki QuizItem protokolü) — modül fark etmeksizin aynı UI.
struct QuizView<Item: QuizItem>: View {
    let itemKind: LearnableItemKind
    let accentColor: Color

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: QuizViewModel<Item>?
    @State private var hasRecordedStreak = false
    @State private var showHint = false
    @State private var showLessonComplete = false
    @State private var sessionEarnedXP = 0
    @State private var completedStreak = 0
    @State private var didStreakIncrease = false

    private let questions: [Item]
    private let progressLookup: (String) -> LearningItemProgress?

    init(
        questions: [Item],
        itemKind: LearnableItemKind,
        accentColor: Color,
        progressLookup: @escaping (String) -> LearningItemProgress?
    ) {
        self.questions = questions
        self.itemKind = itemKind
        self.accentColor = accentColor
        self.progressLookup = progressLookup
    }

    var body: some View {
        Group {
            if let viewModel {
                if viewModel.isFinished {
                    resultView(score: viewModel.score, total: viewModel.questions.count)
                        .onAppear { recordStreakIfNeeded() }
                } else {
                    quizContent(viewModel)
                }
            } else {
                SwiftUI.ProgressView()
            }
        }
        .navigationTitle("Quiz")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.closeButton) { dismiss() }
            }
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
        .onAppear {
            if viewModel == nil {
                viewModel = QuizViewModel(
                    questions: questions,
                    itemKind: itemKind,
                    modelContext: modelContext,
                    progressLookup: progressLookup
                )
            }
        }
    }

    @ViewBuilder
    private func quizContent(_ viewModel: QuizViewModel<Item>) -> some View {
        VStack(spacing: 24) {
            SwiftUI.ProgressView(value: viewModel.progressFraction)
                .tint(accentColor)
                .padding(.horizontal)

            if let question = viewModel.currentQuestion {
                VStack(spacing: 8) {
                    Text(question.prompt)
                        .font(Theme.japanese(88, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    
                    if itemKind != .hiraganaCharacter && itemKind != .katakanaCharacter,
                       let flashcardItem = question as? any FlashcardItem {
                        Button {
                            AudioService.shared.speak(flashcardItem.speechText)
                        } label: {
                            Image(systemName: "speaker.wave.2.circle.fill")
                                .font(.title)
                                .foregroundStyle(accentColor)
                        }
                        .accessibilityLabel(L10n.listenButton)
                    }
                }
                .padding(.top, 24)
                    
                if let flashcardItem = question as? any FlashcardItem, let hint = flashcardItem.contextHint {
                    if showHint {
                        VStack(spacing: 4) {
                            Text(hint.sentence)
                                .font(Theme.japanese(20, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .multilineTextAlignment(.center)
                            Text(hint.translation)
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryInk)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 12)
                    } else {
                        Button(L10n.hintButton) {
                            withAnimation { showHint = true }
                        }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.secondaryInk)
                        .padding(.bottom, 12)
                    }
                }

                VStack(spacing: 12) {
                    ForEach(viewModel.options, id: \.self) { option in
                        optionButton(option, viewModel: viewModel)
                    }
                }
                .padding(.horizontal)

                if viewModel.selectedAnswer != nil {
                    Button(L10n.continueButton) {
                        withAnimation { viewModel.moveToNext() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
            }

            Spacer()
        }
        .padding(.top)
        .onChange(of: viewModel.currentIndex) { _, _ in
            showHint = false
        }
    }

    private func optionButton(_ option: String, viewModel: QuizViewModel<Item>) -> some View {
        let isSelected = viewModel.selectedAnswer == option
        let isCorrectAnswer = option == viewModel.currentQuestion?.correctAnswer
        let showResult = viewModel.selectedAnswer != nil

        return Button {
            guard viewModel.selectedAnswer == nil, let item = viewModel.currentQuestion else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                viewModel.submitAnswer(option)
            }
            
            let correct = (option == item.correctAnswer)
            
            if correct {
                AudioService.shared.playCorrectSound()
            } else {
                AudioService.shared.playWrongSound()
            }
            
            if let progress = progressLookup(item.id) {
                let wasLearned = progress.isLearned
                SpacedRepetitionService.shared.updateProgress(for: progress, correct: correct)
                if correct {
                    let action: XPManager.XPAction = wasLearned ? .cardReviewed : .newCardLearned
                    sessionEarnedXP += action.points
                    XPManager.shared.addXP(action: action, context: modelContext)
                }
                try? modelContext.save()
            }
        } label: {
            HStack {
                Text(option)
                Spacer()
                if showResult && isCorrectAnswer {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.successText)
                        .accessibilityHidden(true)
                } else if showResult && isSelected {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.errorText)
                        .accessibilityHidden(true)
                }
            }
            .font(.system(size: 17, weight: .bold))
            .padding()
            .background(optionBackground(isSelected: isSelected, isCorrectAnswer: isCorrectAnswer, showResult: showResult))
            .foregroundStyle(Theme.ink)
            .themeTile()
            .accessibilityValue(
                showResult && isCorrectAnswer ? L10n.answerCorrect
                    : (showResult && isSelected ? L10n.answerWrong : "")
            )
        }
        .disabled(showResult)
        .onChange(of: viewModel.currentIndex) { _, _ in
            showHint = false
        }
    }

    private func optionBackground(isSelected: Bool, isCorrectAnswer: Bool, showResult: Bool) -> Color {
        guard showResult else { return Theme.surface }
        if isCorrectAnswer { return Theme.successSoft }
        if isSelected { return Theme.errorSoft }
        return Theme.surface
    }

    private func recordStreakIfNeeded() {
        guard !hasRecordedStreak else { return }
        hasRecordedStreak = true

        let userProgress = UserProgressService.shared.record(in: modelContext)
        let prevStreak = userProgress?.activeStreak ?? 0
        userProgress?.recordStudySession()
        let newStreak = userProgress?.activeStreak ?? 0

        completedStreak = newStreak
        didStreakIncrease = (newStreak > prevStreak)
        if sessionEarnedXP == 0 {
            sessionEarnedXP = max(viewModel?.score ?? 0, 1) * 5
        }
        showLessonComplete = true
        try? modelContext.save()
    }

    private func resultView(score: Int, total: Int) -> some View {
        VStack(spacing: 16) {
            Image(systemName: score == total ? "star.fill" : "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent)
            Text(L10n.scoreResult(score, total))
                .themeFont(.sectionTitle)
                .foregroundStyle(Theme.ink)
            Button(L10n.finishButton) { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 40)
        }
    }
}
