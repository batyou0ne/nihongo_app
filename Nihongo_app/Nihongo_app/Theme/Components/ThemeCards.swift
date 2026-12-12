import SwiftUI

// MARK: - Kart yüzeyi

/// Kenarlıksız kart: yüzey zemin, 20 pt köşe, ince ayırıcı çizgi ve açık modda yumuşak gölge.
/// Uygulamanın standart kartı.
struct ThemeCardModifier: ViewModifier {
    var padding: CGFloat = Theme.Spacing.medium
    var cornerRadius: CGFloat = Theme.Radius.medium

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .themeSurface(cornerRadius: cornerRadius)
    }
}

/// Kart yüzeyi: beyaz (koyu modda gri) dolgu, ince çizgi ve yumuşak gölge.
/// İç boşluk ve genişlik çağırana kalır; hazır boşluk için `themeCard()`.
struct ThemeSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = Theme.Radius.medium
    var showsShadow: Bool = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(Theme.surface, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .shadow(color: showsShadow ? Theme.shadow : .clear, radius: Theme.Elevation.cardRadius, y: Theme.Elevation.cardY)
    }
}

/// Seçenek kutusu ve küçük düğme kenarı: kendi zemini korunur, küçük köşe ve ince çizgi eklenir.
struct ThemeTileModifier: ViewModifier {
    var cornerRadius: CGFloat = Theme.Radius.small

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(shape)
    }
}

extension View {
    func themeCard(padding: CGFloat = Theme.Spacing.medium, cornerRadius: CGFloat = Theme.Radius.medium) -> some View {
        modifier(ThemeCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    func themeSurface(cornerRadius: CGFloat = Theme.Radius.medium) -> some View {
        modifier(ThemeSurfaceModifier(cornerRadius: cornerRadius))
    }

    /// Metin alanı ve arama çubuğu zemini: gölgesiz, küçük köşe.
    func themeField() -> some View {
        modifier(ThemeSurfaceModifier(cornerRadius: Theme.Radius.small, showsShadow: false))
    }

    func themeTile(cornerRadius: CGFloat = Theme.Radius.small) -> some View {
        modifier(ThemeTileModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - İkon kabı

/// Kart içindeki yuvarlak ikon kabı. İsteğe bağlı vermilyon rozet noktası
/// "bekleyen bir şey var" anlamına gelir; anlamı kartın metni de söyler.
struct IconChip: View {
    let systemImage: String
    var tint: Color = Theme.ink
    var showsBadge: Bool = false
    var diameter: CGFloat = Theme.Size.iconChip

    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 17

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: min(iconSize, 24), weight: .medium))
            .foregroundStyle(tint)
            .frame(width: diameter, height: diameter)
            .background(Theme.chip, in: Circle())
            .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if showsBadge {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 2))
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Öne çıkan kart

/// Ekranın tek renkli kartı ("Kaldığın yer"). Vermilyon degrade, beyaz yazı, büyük sayı
/// ve beyaz kapsül eylem. Kartın tamamı tek bir butondur; VoiceOver hepsini tek öğe okur.
struct HeroCard: View {
    let systemImage: String
    /// Küçük üst etiket ("KALDIĞIN YER").
    let eyebrow: String
    let title: String
    /// Büyük sayı ("18").
    let value: String
    /// Sayının yanındaki küçük kısım ("/40"); yoksa `nil`.
    var valueSuffix: String? = nil
    /// 0...1 ilerleme; çubuk istenmiyorsa `nil`.
    var fraction: Double? = nil
    let actionTitle: String
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                HStack(spacing: Theme.Spacing.small) {
                    Image(systemName: systemImage)
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: Theme.Size.minTouchTarget, height: Theme.Size.minTouchTarget)
                        .background(Theme.onAccent.opacity(0.16), in: Circle())
                        .overlay(Circle().strokeBorder(Theme.onAccent.opacity(0.35), lineWidth: 1))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(eyebrow)
                            .themeFont(.label)
                            .tracking(0.6)
                        Text(title)
                            .themeFont(.sectionTitle)
                            .multilineTextAlignment(.leading)
                    }
                }

                valueRow

                if let fraction {
                    ThemeProgressBar(fraction: fraction, tint: Theme.onAccent, track: Theme.onAccent.opacity(0.25))
                }
            }
            .foregroundStyle(Theme.onAccent)
            .padding(Theme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .shadow(color: Theme.accentFill.opacity(0.28), radius: 15, y: 10)
        }
        .buttonStyle(.themeCard)
        // VoiceOver: "Kaldığın yer: Hiragana, 5/46, düğme. Devam et."
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(eyebrow.capitalized(with: L10n.locale)): \(title)")
        .accessibilityValue(value + (valueSuffix ?? ""))
        .accessibilityHint(actionTitle)
        .accessibilityAddTraits(.isButton)
    }

    private var valueRow: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: Theme.Spacing.small))

        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .themeFont(.largeNumber)
                if let valueSuffix {
                    Text(valueSuffix)
                        .themeFont(.sectionTitle)
                }
            }
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)

            HStack(spacing: Theme.Spacing.xSmall) {
                Text(actionTitle)
                // Ok, buton yazısıyla birlikte ölçeklenir.
                Image(systemName: "arrow.up.right")
                    .imageScale(.small)
                    .fontWeight(.bold)
                    .accessibilityHidden(true)
            }
            .themeFont(.button)
            .foregroundStyle(Theme.darkInk)
            .padding(.horizontal, Theme.Spacing.large)
            .padding(.vertical, Theme.Spacing.xSmall)
            .frame(minHeight: 48)
            .background(Theme.onAccent, in: Capsule())
            // Normal boyutta buton daralıp satıra kırılmasın; büyük yazıda alt satıra iner.
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.accentFill, Theme.accentFillDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Theme.accentGlow.opacity(0.75), Theme.accentGlow.opacity(0)],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 220
            )
        }
    }
}

// MARK: - İstatistik kartı

/// İkili ızgaradaki kart: ikon, başlık, büyük sayı + birim ve sağda küçük bir görselleştirme.
/// Dokunulabilirlik dışarıdan verilir (`NavigationLink { } label: { StatCard(...) }`).
struct StatCard<Accessory: View>: View {
    let systemImage: String
    let title: String
    let value: String
    let unit: String
    var showsBadge: Bool = false
    private let accessory: Accessory

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        systemImage: String,
        title: String,
        value: String,
        unit: String,
        showsBadge: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.systemImage = systemImage
        self.title = title
        self.value = value
        self.unit = unit
        self.showsBadge = showsBadge
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            HStack(spacing: Theme.Spacing.xSmall) {
                IconChip(systemImage: systemImage, showsBadge: showsBadge, diameter: 36)
                Text(title)
                    .themeFont(.cardTitle)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .bottom, spacing: Theme.Spacing.xSmall) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(value)
                        .themeFont(.statNumber)
                        .foregroundStyle(Theme.ink)
                    Text(unit)
                        .themeFont(.caption)
                        .foregroundStyle(Theme.secondaryInk)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                // Büyük yazıda küçük görselleştirme yer kaplamasın.
                if !dynamicTypeSize.isAccessibilitySize {
                    accessory
                        .accessibilityHidden(true)
                }
            }
        }
        .themeCard()
        .accessibilityElement(children: .combine)
    }
}

extension StatCard where Accessory == EmptyView {
    init(systemImage: String, title: String, value: String, unit: String, showsBadge: Bool = false) {
        self.init(systemImage: systemImage, title: title, value: value, unit: unit, showsBadge: showsBadge) {
            EmptyView()
        }
    }
}

// MARK: - Satır kartı

/// Listedeki kart: solda ikon, ortada başlık ve alt başlık, sağda mürekkep dolgulu ok.
/// Dokunulabilirlik dışarıdan verilir.
struct ListRowCard: View {
    let systemImage: String
    let title: String
    var subtitle: String? = nil
    var iconTint: Color = Theme.ink
    var showsBadge: Bool = false

    var body: some View {
        HStack(spacing: Theme.Spacing.medium) {
            IconChip(systemImage: systemImage, tint: iconTint, showsBadge: showsBadge, diameter: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .themeFont(.cardTitle)
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .themeFont(.subheadline)
                        .foregroundStyle(Theme.secondaryInk)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

            CircleIcon(systemImage: "arrow.up.right", style: .ink, diameter: 40)
        }
        .themeCard(padding: 14, cornerRadius: Theme.Radius.medium)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Kategori etiketi

/// Fiil grubu, kelime türü gibi anlamlı kategoriler için kapsül etiket.
struct CategoryTag: View {
    let text: String
    let color: Theme.CategoryColor

    var body: some View {
        Text(text)
            .themeFont(.label)
            .foregroundStyle(color.foreground)
            .lineLimit(1)
            .padding(.horizontal, Theme.Spacing.small)
            .padding(.vertical, 6)
            .background(color.background, in: Capsule())
            .fixedSize()
    }
}

// MARK: - Yerleşim

/// İkili kart ızgarası. Büyük yazıda (erişilebilirlik boyutları) tek sütuna düşer,
/// böylece kart içindeki sayı ve metin daralmaz.
struct CardGrid<Content: View>: View {
    private let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: Theme.Spacing.small, alignment: .top),
            count: count
        )
        LazyVGrid(columns: columns, spacing: Theme.Spacing.small) {
            content
        }
    }
}

// MARK: - İlerleme çubuğu

/// İnce kapsül ilerleme çubuğu. Sayısal değer genelde yanındaki metinde yazdığı için
/// VoiceOver'da gizlidir; tek başına kullanılırsa `accessibilityLabel` verilir.
struct ThemeProgressBar: View {
    let fraction: Double
    var tint: Color = Theme.accent
    var track: Color = Theme.inactive
    var height: CGFloat = 6
    var accessibilityLabel: String? = nil

    var body: some View {
        let clamped = min(max(fraction, 0), 1)
        Capsule()
            .fill(track)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(tint)
                        .frame(width: geometry.size.width * clamped)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(accessibilityLabel ?? "")
            .accessibilityValue(Text(clamped, format: .percent.precision(.fractionLength(0))))
            .accessibilityHidden(accessibilityLabel == nil)
    }
}

// MARK: - Küçük görselleştirmeler

/// Son günlerin seri durumu: her gün için yuvarlak işaret ve altında kısa gün adı.
struct StreakDays: View {
    struct Day: Identifiable {
        let id: Int
        /// Kısa gün adı ("Pt").
        let label: String
        let isStudied: Bool
        let isToday: Bool
    }

    let days: [Day]

    @ScaledMetric(relativeTo: .body) private var dotSize: CGFloat = 30

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(day.isStudied ? Theme.accentFill : Color.clear)
                        Circle()
                            .strokeBorder(day.isStudied ? Color.clear : Theme.inactive,
                                          lineWidth: day.isToday ? 2.5 : 1.5)
                        if day.isStudied {
                            Image(systemName: "checkmark")
                                .font(.system(size: min(dotSize, 40) * 0.42, weight: .bold))
                                .foregroundStyle(Theme.onAccent)
                        }
                    }
                    .frame(width: min(dotSize, 40), height: min(dotSize, 40))

                    // Büyük yazıda gün adı harf harf kırılmasın; sığmazsa küçülür.
                    Text(day.label)
                        .themeFont(.caption)
                        .foregroundStyle(day.isToday ? Theme.ink : Theme.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.streakWeekSummary(
            studied: days.filter(\.isStudied).count,
            total: days.count
        ))
    }
}

/// Küçük çubuk grafik; son çubuk vurgulu.
struct MiniBars: View {
    /// 0...1 aralığında yükseklikler.
    let values: [Double]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(values.indices, id: \.self) { index in
                Capsule()
                    .fill(color(at: index))
                    .frame(width: 4, height: max(4, 26 * min(max(values[index], 0), 1)))
            }
        }
        .frame(height: 26, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func color(at index: Int) -> Color {
        if index == values.count - 1 { return Theme.accent }
        if index == values.count - 2 { return Theme.ink }
        return Theme.inactive
    }
}

/// Küçük çizgi grafik; son nokta vurgulu.
struct Sparkline: View {
    /// 0...1 aralığında noktalar, soldan sağa.
    let points: [Double]

    var body: some View {
        GeometryReader { geometry in
            let path = linePath(in: geometry.size)
            ZStack(alignment: .topLeading) {
                path.stroke(Theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                if let last = position(of: points.count - 1, in: geometry.size) {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 6, height: 6)
                        .position(last)
                }
            }
        }
        .frame(width: 56, height: 26)
        .accessibilityHidden(true)
    }

    private func position(of index: Int, in size: CGSize) -> CGPoint? {
        guard points.indices.contains(index), points.count > 1 else { return nil }
        let inset: CGFloat = 3
        let x = inset + (size.width - inset * 2) * CGFloat(index) / CGFloat(points.count - 1)
        let y = inset + (size.height - inset * 2) * (1 - CGFloat(min(max(points[index], 0), 1)))
        return CGPoint(x: x, y: y)
    }

    private func linePath(in size: CGSize) -> Path {
        Path { path in
            for index in points.indices {
                guard let point = position(of: index, in: size) else { continue }
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}

// MARK: - Cevap sonucu

/// Cevap seçeneğinin sonucu. Renk tek başına anlam taşımasın diye doğru ve yanlış
/// seçenekte ✓ / ✕ simgesi gösterilir ve VoiceOver sonucu okur.
enum AnswerResult {
    case none, correct, wrong

    var systemImage: String? {
        switch self {
        case .none: nil
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        }
    }

    var accessibilityText: String {
        switch self {
        case .none: ""
        case .correct: L10n.answerCorrect
        case .wrong: L10n.answerWrong
        }
    }
}

private struct AnswerResultModifier: ViewModifier {
    let result: AnswerResult
    let tint: Color
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if let symbol = result.systemImage {
                    Image(systemName: symbol)
                        .font(.system(size: min(iconSize, 22), weight: .bold))
                        .foregroundStyle(tint)
                        .padding(Theme.Spacing.xSmall)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityValue(result.accessibilityText)
    }
}

extension View {
    /// Seçenek kutusunun köşesine sonuç simgesi koyar. `tint`, kutunun zeminine göre seçilir.
    func answerResult(_ result: AnswerResult, tint: Color = Theme.onAccent) -> some View {
        modifier(AnswerResultModifier(result: result, tint: tint))
    }
}
