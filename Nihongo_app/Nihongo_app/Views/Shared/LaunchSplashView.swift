import SwiftUI

/// Hesap durumu netleşip ilerleme veritabanı açılana kadar gösterilen açılış ekranı.
struct LaunchSplashView: View {
    var body: some View {
        VStack(spacing: 18) {
            Text(L10n.appName)
                .font(Theme.display(40))
                .foregroundStyle(Theme.ink)

            ProgressView()
                .tint(Theme.accent)

            Text(L10n.launchPreparing)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LaunchSplashView()
}
