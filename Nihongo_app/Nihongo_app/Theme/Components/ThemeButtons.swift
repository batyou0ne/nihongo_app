import SwiftUI

// MARK: - Birincil buton

/// Uygulamanın tek birincil buton stili: tam genişlik kapsül.
///
/// - `.ink` (varsayılan): mürekkep dolgu. Açıkta siyah zemin/beyaz yazı, koyuda tersi.
/// - `.accent`: koyu vermilyon dolgu, beyaz yazı (5,4:1). Pro ve öne çıkan eylemler için.
///
/// Yazı büyüdükçe buton da uzar; metin kesilmez.
struct PrimaryButtonStyle: ButtonStyle {
    enum Tone {
        case ink
        case accent
    }

    var tone: Tone = .ink

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, tone: tone)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tone: PrimaryButtonStyle.Tone
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .themeFont(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(tone == .ink ? Theme.onInk : Theme.onAccent)
            .padding(.horizontal, Theme.Spacing.large)
            .padding(.vertical, Theme.Spacing.small)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(tone == .ink ? Theme.ink : Theme.accentFill, in: Capsule())
            .contentShape(Capsule())
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
    }
}

// MARK: - İkincil buton

/// Birincilin yanında duran daha sakin eylem: yüzey zemin, ince çizgi, mürekkep yazı.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration)
    }
}

private struct SecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .themeFont(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.Spacing.large)
            .padding(.vertical, Theme.Spacing.small)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(Capsule())
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
    }
}

// MARK: - Kart butonu

/// Kartın kendisi dokunulabilir olduğunda (NavigationLink, Button) basılma geri bildirimi.
/// Kartın görünümünü değiştirmez; yalnızca hafifçe küçültür.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardButtonBody(configuration: configuration)
    }
}

private struct CardButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .contentShape(Rectangle())
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    /// Mürekkep dolgulu birincil buton.
    static var themePrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
    /// Vermilyon dolgulu birincil buton.
    static var themeAccent: PrimaryButtonStyle { PrimaryButtonStyle(tone: .accent) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var themeSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == CardButtonStyle {
    static var themeCard: CardButtonStyle { CardButtonStyle() }
}

// MARK: - Yuvarlak ikon butonu

/// 44 pt yuvarlak ikon butonu (geri, hesap, Pro). Yalnızca ikon gösterdiği için
/// VoiceOver etiketi zorunlu parametredir.
struct CircleIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var style: CircleIcon.Style = .surface
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CircleIcon(systemImage: systemImage, style: style)
        }
        .buttonStyle(.themeCard)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Yuvarlak ikon görseli. Buton olmadan da kullanılır (ör. satır kartının sağındaki ok).
struct CircleIcon: View {
    enum Style {
        /// Yüzey zemin, ince çizgi, gölge; ikon mürekkep.
        case surface
        /// Yüzey zemin; ikon vermilyon (Pro gibi marka eylemleri).
        case surfaceAccent
        /// Mürekkep dolgu (ana eylem oku).
        case ink
        /// Beyaz dolgu; renkli kartın üstünde.
        case onAccent
    }

    let systemImage: String
    var style: Style = .surface
    var diameter: CGFloat = Theme.Size.minTouchTarget

    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 17

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: min(iconSize, 24), weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: diameter, height: diameter)
            .background(background, in: Circle())
            .overlay {
                if style == .surface || style == .surfaceAccent {
                    Circle().strokeBorder(Theme.hairline, lineWidth: 1)
                }
            }
            .shadow(color: style == .onAccent ? .clear : Theme.shadow,
                    radius: Theme.Elevation.cardRadius, y: Theme.Elevation.cardY)
            .accessibilityHidden(true)
    }

    private var foreground: Color {
        switch style {
        case .surface: Theme.ink
        case .surfaceAccent: Theme.accentText
        case .ink: Theme.onInk
        case .onAccent: Theme.darkInk
        }
    }

    private var background: Color {
        switch style {
        case .surface, .surfaceAccent: Theme.surface
        case .ink: Theme.ink
        case .onAccent: Theme.onAccent
        }
    }
}

// MARK: - Ortak basılma geri bildirimi

private extension View {
    func pressFeedback(isPressed: Bool, isEnabled: Bool) -> some View {
        self
            .scaleEffect(isPressed ? 0.97 : 1)
            .opacity(isEnabled ? (isPressed ? 0.85 : 1) : 0.4)
            .animation(.easeOut(duration: 0.15), value: isPressed)
    }
}
