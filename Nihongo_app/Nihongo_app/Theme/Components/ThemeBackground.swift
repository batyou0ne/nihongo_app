import SwiftUI

/// Sekme sayfalarının zemini: `Theme.paper` ve üst kısımda yumuşak sıcak bir ışık.
/// Işık yalnızca dekor; içerik ve kontrast `paper` üzerinden hesaplanır.
struct ThemeScreenBackground: View {
    var showsGlow: Bool = true

    var body: some View {
        Theme.paper
            .overlay(alignment: .top) {
                if showsGlow {
                    RadialGradient(
                        colors: [Theme.backgroundGlow, Theme.backgroundGlow.opacity(0)],
                        center: UnitPoint(x: 0.85, y: 0),
                        startRadius: 0,
                        endRadius: 420
                    )
                    .frame(height: 460)
                    .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

extension View {
    /// Sayfanın arkasına tema zeminini koyar.
    func themeScreenBackground(showsGlow: Bool = true) -> some View {
        background { ThemeScreenBackground(showsGlow: showsGlow) }
    }
}
