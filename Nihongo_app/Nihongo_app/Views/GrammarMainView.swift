import SwiftUI
import SwiftData

struct GrammarMainView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var levelRecords: [UserLevelProgress]

    @State private var selectedLockedLevel: JLPTLevel?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xLarge) {
                    PageHeader(L10n.grammarTitle)

                    VStack(spacing: Theme.Spacing.small) {
                        ForEach(JLPTLevel.allCases) { level in
                            let isUnlocked = LevelProgressionService.shared.isLevelUnlocked(level, context: modelContext)

                            if isUnlocked {
                                NavigationLink {
                                    AccountRequiredView {
                                        GrammarSessionView(level: level.rawValue)
                                    }
                                } label: {
                                    levelRow(level, isUnlocked: true)
                                }
                                .buttonStyle(.themeCard)
                            } else {
                                Button {
                                    selectedLockedLevel = level
                                } label: {
                                    levelRow(level, isUnlocked: false)
                                }
                                .buttonStyle(.themeCard)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.large)
                .padding(.bottom, Theme.Spacing.xxLarge)
            }
            .scrollIndicators(.hidden)
            .themeScreenBackground()
            .toolbarVisibility(.hidden, for: .navigationBar)
            .sheet(item: $selectedLockedLevel) { level in
                LockedLevelInfoSheet(level: level)
            }
            .onAppear {
                LevelProgressionService.shared.ensureInitialProgress(context: modelContext)
            }
        }
        .tint(Theme.accent)
    }

    private func levelRow(_ level: JLPTLevel, isUnlocked: Bool) -> some View {
        let counts = level.targetCounts
        return LevelRowCard(
            systemImage: "text.alignleft",
            title: L10n.grammarLevel(level.rawValue),
            subtitle: isUnlocked ? L10n.grammarTopicCount(counts.grammar) : L10n.lockedLevelSubtitle(level.subtitle),
            isUnlocked: isUnlocked
        )
    }
}

#Preview {
    GrammarMainView()
        .modelContainer(for: [UserLevelProgress.self, LearningItemProgress.self, UserProgress.self], inMemory: true)
}
