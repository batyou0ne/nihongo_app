import SwiftUI

/// Pro'ya özel içerikte kilit ikonunun yerine gösterilen küçük rozet.
struct ProBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "crown.fill")
            Text("PRO")
        }
        .font(.system(size: 11, weight: .heavy, design: .rounded))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.accentFill))
        .foregroundStyle(Theme.onAccent)
    }
}

/// Günlük AI mesaj hakkı bitince sohbet ekranında gösterilen davet kartı.
struct AIQuotaBanner: View {
    let remaining: Int
    /// Sunucunun bildirdiği günlük sınır; bilinmiyorsa yalnızca kalan sayı gösterilir.
    var limit: Int? = nil
    let onUpgrade: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: remaining > 0 ? "bubble.left.fill" : "lock.fill")
                .foregroundStyle(Theme.accent)
            Text(remaining > 0 ? L10n.aiQuotaRemaining(remaining, of: limit) : L10n.aiQuotaExhausted)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button(action: onUpgrade) {
                ProBadge()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Theme.paper)
    }
}

/// Satın almanın sunucuda hesaba bağlanma durumu (ödeme ekranında, satın alma düğmesinin altında).
/// `.idle` iken hiçbir şey göstermez.
struct PurchaseVerificationStatusView: View {
    let state: PurchaseVerificationState
    let onRetry: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .verifying:
            row {
                ProgressView()
                    .tint(Theme.secondaryInk)
                Text(L10n.purchaseVerifying)
                    .foregroundStyle(Theme.secondaryInk)
            }
            .accessibilityElement(children: .combine)
        case .verified:
            row {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(Theme.success)
                    .accessibilityHidden(true)
                Text(L10n.purchaseVerified)
                    .foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .combine)
        case .otherAccount:
            row {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .foregroundStyle(Theme.error)
                    .accessibilityHidden(true)
                Text(L10n.purchaseOtherAccount)
                    .foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .combine)
        case .failed:
            VStack(alignment: .leading, spacing: 10) {
                row {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.error)
                        .accessibilityHidden(true)
                    Text(L10n.purchaseVerifyFailed)
                        .foregroundStyle(Theme.ink)
                }
                Button(L10n.retry, action: onRetry)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        // Erişilebilirlik yazı boyutlarında simge metnin üstüne alınır; yan yana dururken
        // metne kalan dar sütunda kelimeler satır satır bölünüyordu.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return layout {
            content()
        }
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview("Doğrulama durumları") {
    VStack(alignment: .leading, spacing: 24) {
        PurchaseVerificationStatusView(state: .verifying) {}
        PurchaseVerificationStatusView(state: .verified) {}
        PurchaseVerificationStatusView(state: .failed) {}
        PurchaseVerificationStatusView(state: .otherAccount) {}
    }
    .padding()
}

#Preview("AI kota banner'ı") {
    VStack(spacing: 0) {
        AIQuotaBanner(remaining: 3, limit: 5) {}
        AIQuotaBanner(remaining: 2) {}
        AIQuotaBanner(remaining: 0, limit: 5) {}
    }
}
