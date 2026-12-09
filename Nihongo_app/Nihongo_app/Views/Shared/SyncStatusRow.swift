import SwiftUI

/// Hesap ekranında ilerlemenin bulutla eşitlenme durumunu gösteren satır (plan madde 4).
/// Yalnızca değer ve closure alır; eşitlemeyi çağıran taraf yönetir.
struct SyncStatusRow: View {
    let status: SyncStatus
    let onRetry: () -> Void

    /// İkon sütunu yazı boyutuyla birlikte büyür; büyük boyutlarda ikon metne binmesin.
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 22
    @ScaledMetric(relativeTo: .subheadline) private var columnSpacing: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: columnSpacing) {
                icon
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.syncTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)

                    Text(primaryText)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    if let secondaryText {
                        Text(secondaryText)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
            }
            .accessibilityElement(children: .combine)

            if status.canRetry {
                Button(L10n.syncRetry, action: onRetry)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
                    .padding(.leading, iconWidth + columnSpacing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var icon: some View {
        switch status {
        case .syncing:
            ProgressView()
                .controlSize(.small)
        case .upToDate:
            Image(systemName: "checkmark.icloud")
                .foregroundStyle(Theme.ink)
        case .notSyncedYet:
            Image(systemName: "icloud")
                .foregroundStyle(Theme.secondaryInk)
        case .waitingForConnection:
            Image(systemName: "icloud.slash")
                .foregroundStyle(Theme.secondaryInk)
        case .failed:
            Image(systemName: "exclamationmark.icloud")
                .foregroundStyle(Theme.accent)
        }
    }

    private var primaryText: String {
        switch status {
        case .notSyncedYet: return L10n.syncNotYet
        case .syncing: return L10n.syncInProgress
        case .upToDate(let date): return L10n.syncUpToDate(date)
        case .waitingForConnection: return L10n.syncWaiting
        case .failed: return L10n.syncFailed
        }
    }

    /// Bekleme ve hata durumlarında son başarılı eşitlemenin zamanı.
    private var secondaryText: String? {
        switch status {
        case .waitingForConnection(let date?), .failed(let date?):
            return L10n.syncLastAt(date)
        default:
            return nil
        }
    }
}

#Preview("Tüm durumlar") {
    VStack(alignment: .leading, spacing: 24) {
        SyncStatusRow(status: .notSyncedYet) {}
        SyncStatusRow(status: .syncing) {}
        SyncStatusRow(status: .upToDate(lastSyncedAt: .now.addingTimeInterval(-120))) {}
        SyncStatusRow(status: .waitingForConnection(lastSyncedAt: .now.addingTimeInterval(-3_600))) {}
        SyncStatusRow(status: .failed(lastSyncedAt: nil)) {}
    }
    .padding(24)
}
