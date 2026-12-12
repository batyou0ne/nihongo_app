import SwiftUI
import UIKit
import os

/// Yazı ölçeğinin rolleri (plan madde 10 ve 13).
///
/// - Marka yazısı (Bricolage Grotesque): sayfa ve bölüm başlıkları, kart başlıkları, büyük sayılar.
/// - Sistem yazısı (SF Pro): gövde, alt metin, buton ve küçük etiketler.
/// - Japonca metin: `Theme.japanese(_:weight:relativeTo:)` (sistem Japonca fontu).
///
/// Hepsi Dynamic Type ile ölçeklenir. Görünüme `.themeFont(_:)` ile uygulanır.
enum ThemeTextStyle: CaseIterable {
    /// Öne çıkan sayı ("18/40"). 54 pt kalın, eşit genişlikli rakam.
    case largeNumber
    /// Kart içindeki istatistik sayısı ("142"). 36 pt kalın, eşit genişlikli rakam.
    case statNumber
    /// Sayfa başlığı. 34 pt kalın.
    case pageTitle
    /// Bölüm başlığı. 20 pt kalın.
    case sectionTitle
    /// Kart başlığı. 17 pt yarı kalın.
    case cardTitle
    /// Gövde metni (SF Pro, 17 pt).
    case body
    /// Kart alt başlığı ve açıklama (SF Pro, 15 pt).
    case subheadline
    /// Küçük açıklama ve birim (SF Pro, 13 pt).
    case caption
    /// Küçük üst etiket, ör. "KALDIĞIN YER" (SF Pro, 12 pt yarı kalın).
    case label
    /// Buton yazısı (SF Pro, 17 pt yarı kalın).
    case button
}

extension Theme {
    /// Bir yazı rolünün verilen Dynamic Type boyutundaki fontu. Çoğu yerde doğrudan
    /// `.themeFont(_:)` kullanılır; `Text` birleştirmede bu fonksiyon gerekir.
    static func font(_ style: ThemeTextStyle, dynamicTypeSize: DynamicTypeSize = .large) -> Font {
        switch style {
        case .largeNumber:
            BrandFont.font(size: 54, weight: .bold, relativeTo: .largeTitle, tabularDigits: true, dynamicTypeSize: dynamicTypeSize)
        case .statNumber:
            BrandFont.font(size: 36, weight: .bold, relativeTo: .title1, tabularDigits: true, dynamicTypeSize: dynamicTypeSize)
        case .pageTitle:
            BrandFont.font(size: 34, weight: .bold, relativeTo: .largeTitle, dynamicTypeSize: dynamicTypeSize)
        case .sectionTitle:
            BrandFont.font(size: 20, weight: .bold, relativeTo: .title3, dynamicTypeSize: dynamicTypeSize)
        case .cardTitle:
            BrandFont.font(size: 17, weight: .semibold, relativeTo: .headline, dynamicTypeSize: dynamicTypeSize)
        case .body:
            .body
        case .subheadline:
            .subheadline
        case .caption:
            .footnote
        case .label:
            .caption.weight(.semibold)
        case .button:
            .headline
        }
    }

    /// Japonca metin (kana, kanji, 開門 logosu). Marka fontunda Japonca karakter yok;
    /// sistem Japonca fontu (Hiragino Sans) kullanılır ve Dynamic Type ile ölçeklenir.
    /// `relativeTo` verilmezse boyuta en yakın Dynamic Type stili seçilir.
    static func japanese(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo textStyle: Font.TextStyle? = nil) -> Font {
        .custom("Hiragino Sans", size: size, relativeTo: textStyle ?? Font.TextStyle.closest(to: size)).weight(weight)
    }
}

extension View {
    /// Yazı rolünü uygular ve kullanıcının yazı boyutu değişince fontu yeniden hesaplar.
    func themeFont(_ style: ThemeTextStyle) -> some View {
        modifier(ThemeFontModifier(style: style))
    }
}

private struct ThemeFontModifier: ViewModifier {
    let style: ThemeTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.font(Theme.font(style, dynamicTypeSize: dynamicTypeSize))
    }
}

extension Font.TextStyle {
    /// Verilen punto boyutuna en yakın Dynamic Type stili (ölçekleme eğrisi için).
    static func closest(to size: CGFloat) -> Font.TextStyle {
        switch size {
        case 34...: .largeTitle
        case 28..<34: .title
        case 22..<28: .title2
        case 20..<22: .title3
        case 17..<20: .body
        case 15..<17: .subheadline
        case 13..<15: .footnote
        default: .caption
        }
    }
}

// MARK: - Marka fontu

/// Bricolage Grotesque (SIL Open Font License, `Fonts/BricolageGrotesque-OFL.txt`).
///
/// Değişken font: ağırlık (wght) ve optik boyut (opsz) eksenleri açıkça verilir. Aile
/// adıyla istenince CoreText optik boyutu 14'te sabit bırakıyor; büyük başlıklarda fontun
/// asıl karakteri yüksek opsz değerinde çıktığı için opsz yazı boyutuna eşitlenir.
enum BrandFont {
    static let familyName = "Bricolage Grotesque"

    private static let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "Theme")
    private static var cache: [CacheKey: Font] = [:]
    private static var didLogMissingFont = false

    private struct CacheKey: Hashable {
        let size: CGFloat
        let weight: CGFloat
        let tabularDigits: Bool
    }

    /// Dynamic Type'a göre ölçeklenmiş marka fontu. Font yüklenemezse aynı boyut ve
    /// ağırlıkta sistem fontuna düşer.
    static func font(
        size: CGFloat,
        weight: Font.Weight,
        relativeTo textStyle: UIFont.TextStyle,
        tabularDigits: Bool = false,
        dynamicTypeSize: DynamicTypeSize
    ) -> Font {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        let scaledSize = UIFontMetrics(forTextStyle: textStyle).scaledValue(for: size, compatibleWith: traits).rounded()
        let key = CacheKey(size: scaledSize, weight: weight.axisValue, tabularDigits: tabularDigits)
        if let cached = cache[key] { return cached }

        let font: Font
        if let uiFont = uiFont(size: scaledSize, weight: weight.axisValue, tabularDigits: tabularDigits) {
            font = Font(uiFont)
        } else {
            if !didLogMissingFont {
                didLogMissingFont = true
                logger.error("Marka fontu yüklenemedi, sistem fontu kullanılıyor.")
            }
            let fallback = Font.system(size: scaledSize, weight: weight)
            font = tabularDigits ? fallback.monospacedDigit() : fallback
        }
        cache[key] = font
        return font
    }

    /// Marka fontunun bu süreçte yüklenip yüklenmediği.
    static var isAvailable: Bool {
        UIFont.familyNames.contains(familyName)
    }

    private static func uiFont(size: CGFloat, weight: CGFloat, tabularDigits: Bool) -> UIFont? {
        var attributes: [UIFontDescriptor.AttributeName: Any] = [
            .family: familyName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [
                axisTag("wght"): weight,
                axisTag("opsz"): min(max(size, 12), 96)
            ]
        ]
        if tabularDigits {
            attributes[.featureSettings] = [[
                UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector
            ]]
        }
        let font = UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: size)
        return font.familyName == familyName ? font : nil
    }

    /// Dört harfli OpenType eksen etiketini CoreText'in beklediği sayıya çevirir.
    private static func axisTag(_ tag: String) -> NSNumber {
        NSNumber(value: tag.unicodeScalars.reduce(UInt32(0)) { ($0 << 8) | $1.value })
    }
}

private extension Font.Weight {
    /// Değişken fontun wght ekseni değeri (CSS ağırlık ölçeği).
    var axisValue: CGFloat {
        switch self {
        case .ultraLight: 200
        case .thin: 200
        case .light: 300
        case .regular: 400
        case .medium: 500
        case .semibold: 600
        case .bold: 700
        case .heavy: 800
        case .black: 800
        default: 400
        }
    }
}
