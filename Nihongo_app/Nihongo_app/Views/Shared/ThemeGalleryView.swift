#if DEBUG
import SwiftUI

/// Yalnızca DEBUG derlemesinde: tasarım sistemi bileşenlerini tek ekranda gösterir.
/// Simülatörde `-themeGallery` başlatma argümanıyla açılır (bkz. `NihongoApp`).
/// Örnek metinler mevcut `L10n` anahtarlarından, sayılar örnek değerlerdir.
struct ThemeGalleryView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.large) {
                PageHeader(L10n.tabHome, subtitle: L10n.progressSubtitle) {
                    CircleIconButton(systemImage: "crown", accessibilityLabel: L10n.proName, style: .surfaceAccent) {}
                    CircleIconButton(systemImage: "person", accessibilityLabel: L10n.accountTitle) {}
                }

                HeroCard(
                    systemImage: "rectangle.stack",
                    eyebrow: L10n.resumeLabel,
                    title: LearnableItemKind.hiraganaCharacter.displayName,
                    value: "18",
                    valueSuffix: "/46",
                    fraction: 18.0 / 46.0,
                    actionTitle: L10n.resumeButton
                ) {}

                SectionHeader(L10n.progressTitle)

                StreakDays(days: sampleDays)
                    .themeCard()

                CardGrid {
                    StatCard(systemImage: "arrow.triangle.2.circlepath", title: L10n.reviewTitle,
                             value: "12", unit: L10n.reviewItemsWaiting(12), showsBadge: true) {
                        MiniBars(values: [0.3, 0.5, 0.4, 0.7, 1])
                    }
                    StatCard(systemImage: "chart.bar", title: L10n.progressTitle,
                             value: "142", unit: L10n.progressSubtitle) {
                        Sparkline(points: [0.1, 0.3, 0.2, 0.6, 0.5, 0.95])
                    }
                }

                SectionHeader(L10n.sectionPractice)

                VStack(spacing: Theme.Spacing.small) {
                    Button {} label: {
                        ListRowCard(systemImage: "person.2", title: L10n.scenarioPractice)
                    }
                    .buttonStyle(.themeCard)
                    Button {} label: {
                        ListRowCard(systemImage: "book", title: L10n.readingCardTitle, subtitle: L10n.readingCardSubtitle)
                    }
                    .buttonStyle(.themeCard)
                }

                FlowTags()

                VStack(spacing: Theme.Spacing.small) {
                    Button(L10n.signInButton) {}
                        .buttonStyle(.themePrimary)
                    Button(L10n.reviewTitle) {}
                        .buttonStyle(.themeSecondary)
                    Button(L10n.proName) {}
                        .buttonStyle(.themeAccent)
                    Button(L10n.signInButton) {}
                        .buttonStyle(.themePrimary)
                        .disabled(true)
                }

                ThemeProgressBar(fraction: 0.45, accessibilityLabel: L10n.progressTitle)
            }
            .padding(.horizontal, Theme.Spacing.large)
            .padding(.bottom, Theme.Spacing.xxLarge)
        }
        .background(Theme.paper)
    }

    private var sampleDays: [StreakDays.Day] {
        let symbols = Calendar.current.shortWeekdaySymbols
        return (0..<7).map { index in
            StreakDays.Day(id: index, label: symbols[index], isStudied: index != 0 && index != 6, isToday: index == 6)
        }
    }
}

/// Kategori etiketleri örneği.
private struct FlowTags: View {
    var body: some View {
        // Etiketler için mevcut FlowLayout (FuriganaText.swift) kullanılır.
        FlowLayout(spacing: Theme.Spacing.xSmall, lineSpacing: Theme.Spacing.xSmall) {
            CategoryTag(text: GrammarCategory.verb.displayName, color: Theme.Category.verb)
            CategoryTag(text: GrammarCategory.particle.displayName, color: Theme.Category.particle)
            CategoryTag(text: GrammarCategory.adjective.displayName, color: Theme.Category.adjective)
            CategoryTag(text: GrammarCategory.conjunction.displayName, color: Theme.Category.conjunction)
            CategoryTag(text: GrammarCategory.expression.displayName, color: Theme.Category.expression)
        }
    }
}

#Preview("Açık") {
    ThemeGalleryView()
}

#Preview("Koyu") {
    ThemeGalleryView()
        .preferredColorScheme(.dark)
}
#endif
