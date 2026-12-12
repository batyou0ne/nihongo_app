import SwiftUI
import SwiftData

struct AlphabetMainView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allProgress: [LearningItemProgress]

    enum AlphabetDisplayMode: Int {
        case practice
        case chart
    }

    @State private var displayMode: AlphabetDisplayMode = .practice

    private func learnedCount(_ kind: LearnableItemKind) -> Int {
        allProgress.filter { $0.itemKind == kind && $0.repetitionCount >= 1 }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                PageHeader(L10n.alphabetTitle)
                    .padding(.horizontal, Theme.Spacing.large)
                    .padding(.bottom, Theme.Spacing.small)

                // Tab Değiştirici: Kartlarla Çalış (Varsayılan) / Alfabe Tablosu (Sesli)
                Picker("", selection: $displayMode) {
                    Text(L10n.practiceCardsTab).tag(AlphabetDisplayMode.practice)
                    Text(L10n.alphabetChartTitle).tag(AlphabetDisplayMode.chart)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.Spacing.large)
                .padding(.bottom, Theme.Spacing.small)

                if displayMode == .practice {
                    practiceCardsView
                } else {
                    AlphabetChartView()
                }
            }
            .themeScreenBackground()
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .tint(Theme.accent)
    }

    private var practiceCardsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                SectionHeader(L10n.sectionLearn)

                CardGrid {
                    NavigationLink {
                        AccountRequiredView {
                            LearningView(characterType: .hiragana)
                        }
                    } label: {
                        ModuleCard(kind: .hiraganaCharacter, subtitle: "あいうえお", learned: learnedCount(.hiraganaCharacter))
                    }
                    .buttonStyle(.themeCard)

                    NavigationLink {
                        AccountRequiredView {
                            LearningView(characterType: .katakana)
                        }
                    } label: {
                        ModuleCard(kind: .katakanaCharacter, subtitle: "アイウエオ", learned: learnedCount(.katakanaCharacter))
                    }
                    .buttonStyle(.themeCard)

                    NavigationLink {
                        KanjiLevelSelectionView()
                    } label: {
                        ModuleCard(kind: .kanji, subtitle: "N5 · 4 bölüm", learned: learnedCount(.kanji))
                    }
                    .buttonStyle(.themeCard)
                }
            }
            .padding(.horizontal, Theme.Spacing.large)
            .padding(.bottom, Theme.Spacing.xxLarge)
        }
        .scrollIndicators(.hidden)
    }
}

#Preview {
    AlphabetMainView()
        .modelContainer(for: LearningItemProgress.self, inMemory: true)
}
