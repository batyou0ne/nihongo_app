import SwiftUI

/// Misafir olarak çalışmış kullanıcı, kendi ilerlemesi olan bir hesaba girdiğinde
/// hangi ilerlemeyle devam edeceğini seçtiği ekran (plan madde 3).
///
/// Yalnızca değer ve closure alır; dosya taşıma işini çağıran taraf yapar.
struct StoreHandoffChoiceView: View {
    let guest: ProgressSummary
    let account: ProgressSummary
    /// Seçim uygulanırken `true`; butonlar kilitlenir ve ilerleme göstergesi çıkar.
    let isWorking: Bool
    let onChoose: (StoreHandoffChoice) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)

                Text(L10n.handoffTitle)
                    .font(Theme.display(28))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text(L10n.handoffMessage)
                    .font(.body)
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)

                // Kullanıcı hangi karta basmış olursa olsun görünsün diye kartların üstünde.
                if isWorking {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(L10n.handoffWorking)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    .accessibilityElement(children: .combine)
                }

                optionCard(
                    title: L10n.handoffAccountTitle,
                    summary: account,
                    buttonTitle: L10n.handoffKeepAccount,
                    choice: .keepAccountProgress
                )

                optionCard(
                    title: L10n.handoffGuestTitle,
                    summary: guest,
                    buttonTitle: L10n.handoffKeepGuest,
                    choice: .keepGuestProgress
                )
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 32)
        }
        .background(Theme.paper)
    }

    private func optionCard(
        title: String,
        summary: ProgressSummary,
        buttonTitle: String,
        choice: StoreHandoffChoice
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(Theme.heading(20))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)

                ForEach(summaryLines(for: summary), id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            .accessibilityElement(children: .combine)

            Button(buttonTitle) { onChoose(choice) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isWorking)
                // `PrimaryButtonStyle` kilitli durumu göstermediği için burada soluklaştırılır.
                .opacity(isWorking ? 0.4 : 1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .inkBordered()
    }

    private func summaryLines(for summary: ProgressSummary) -> [String] {
        [
            L10n.summaryStudiedItems(summary.studiedItemCount),
            L10n.summaryLearnedItems(summary.learnedItemCount),
            L10n.summaryActiveDays(summary.activeDayCount),
            L10n.summaryXP(summary.totalXP),
            summary.lastStudyDate.map(L10n.summaryLastStudy) ?? L10n.summaryNoLastStudy
        ]
    }
}

// MARK: - Önizleme

private extension ProgressSummary {
    static let previewGuest = ProgressSummary(
        studiedItemCount: 46, learnedItemCount: 12, activeDayCount: 3, totalXP: 420,
        lastStudyDate: .now
    )
    static let previewAccount = ProgressSummary(
        studiedItemCount: 210, learnedItemCount: 95, activeDayCount: 18, totalXP: 3150,
        lastStudyDate: Calendar.current.date(byAdding: .day, value: -12, to: .now)
    )
}

#Preview("Seçim") {
    StoreHandoffChoiceView(guest: .previewGuest, account: .previewAccount, isWorking: false) { _ in }
}

#Preview("Uygulanıyor") {
    StoreHandoffChoiceView(guest: .previewGuest, account: .previewAccount, isWorking: true) { _ in }
}
