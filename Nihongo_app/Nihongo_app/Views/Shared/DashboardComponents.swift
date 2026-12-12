import SwiftUI

/// Öğrenme modülü kartı: üstte büyük vermilyon Japonca karakter ve ok,
/// altta ad, örnek karakterler, öğrenilen sayısı ve ilerleme çubuğu.
struct ModuleCard: View {
    let kind: LearnableItemKind
    let subtitle: String
    let learned: Int

    private var total: Int { kind.totalCount }
    private var fraction: Double { total > 0 ? Double(learned) / Double(total) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xSmall) {
            HStack(alignment: .top) {
                Text(kind.symbol)
                    .font(Theme.japanese(34, weight: .bold))
                    .foregroundStyle(Theme.accentText)
                Spacer(minLength: Theme.Spacing.xSmall)
                CircleIcon(systemImage: "arrow.up.right", style: .ink, diameter: 32)
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: Theme.Spacing.xxSmall) {
                Text(kind.displayName)
                    .themeFont(.cardTitle)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)

                Text(subtitle)
                    .themeFont(.caption)
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
            }

            Text("\(learned)/\(total)")
                .themeFont(.label)
                .monospacedDigit()
                .foregroundStyle(Theme.secondaryInk)

            ThemeProgressBar(fraction: fraction)
        }
        .themeCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.displayName)
        .accessibilityValue("\(learned)/\(total)")
    }
}

/// Seviye satırı (Gramer, Kelime): solda ikon kabı, ortada ad ve alt bilgi,
/// sağda açıksa siyah ok, kilitliyse kilit.
struct LevelRowCard: View {
    let systemImage: String
    let title: String
    let subtitle: String
    let isUnlocked: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            IconChip(systemImage: systemImage, tint: isUnlocked ? Theme.accentText : Theme.secondaryInk)

            VStack(alignment: .leading, spacing: Theme.Spacing.xxSmall) {
                Text(title)
                    .themeFont(.cardTitle)
                    .foregroundStyle(isUnlocked ? Theme.ink : Theme.secondaryInk)
                Text(subtitle)
                    .themeFont(.subheadline)
                    .foregroundStyle(Theme.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            CircleIcon(
                systemImage: isUnlocked ? "arrow.up.right" : "lock.fill",
                style: isUnlocked ? .ink : .surface,
                diameter: 32
            )
        }
        // Kilit durumu gri başlık ve kilit ikonuyla anlatılır; saydamlık kontrastı düşürürdü.
        .themeCard()
        .accessibilityElement(children: .combine)
    }
}
