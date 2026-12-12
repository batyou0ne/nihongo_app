import SwiftUI
import UIKit

/// Uygulamanın tasarım sistemi (plan madde 10).
///
/// Yön: sıcak krem zemin, kenarlıksız beyaz kartlar, büyük köşeler ve tek vurgu rengi
/// olarak vermilyon. Koyu modda zemin saf siyah değil, sıcak koyu gri; kartlar kenarlık
/// yerine ince bir çizgi ve ton farkıyla ayrılır.
///
/// Renkler, köşe yarıçapları ve boşluklar yalnızca buradan gelir. Yazı ölçeği
/// `ThemeTypography.swift` içinde.
enum Theme {

    // MARK: - Marka

    /// Vermilyon: markanın vurgu rengi (açık/koyu modda sabit). Büyük yazı, logo, ikon,
    /// nokta ve rozetler içindir. Beyaz zeminde küçük metin için yetersiz (4,1:1);
    /// küçük metinde `accentText` kullanılır.
    static let accent = Color(hex: 0xEB3B0D)

    /// Küçük vermilyon metin ve seçili durum etiketi. Açıkta 5,4:1 (beyaz), koyuda 5,6:1.
    static let accentText = Color(light: 0xC8320A, dark: 0xFF6A3D)

    /// Vermilyon dolgulu buton ve öne çıkan kart zemini. Üzerindeki beyaz yazı 5,4:1.
    static let accentFill = Color(hex: 0xC8320A)

    /// Öne çıkan kartın degradesinin koyu ucu.
    static let accentFillDeep = Color(hex: 0x8F2306)

    /// Öne çıkan kartın sağ üst köşesindeki sıcak amber ışık.
    static let accentGlow = Color(hex: 0xFF8C3C)

    /// Vermilyon veya durum renkleriyle dolu zeminlerin üzerindeki yazı ve ikon.
    static let onAccent = Color(hex: 0xFFFFFF)

    // MARK: - Zemin ve yüzeyler

    /// Ekran zemini: açıkta sıcak krem, koyuda sıcak koyu gri (saf siyah değil).
    static let paper = Color(light: 0xF6F2EC, dark: 0x161618)

    /// Ekranın üst kısmındaki sıcak ışık (yalnızca üstte, içeriğin arkasında).
    static let backgroundGlow = Color(light: 0xF59646, lightAlpha: 0.26, dark: 0xEB5A1E, darkAlpha: 0.16)

    /// Kart yüzeyi.
    static let surface = Color(light: 0xFFFFFF, dark: 0x222226)

    /// Kartın üstünde duran ikinci katman (sayfa, açılır pencere).
    static let surfaceRaised = Color(light: 0xFFFFFF, dark: 0x2C2C31)

    /// İkon kabı ve hafif dolgulu alanlar.
    static let chip = Color(light: 0x1A1816, lightAlpha: 0.035, dark: 0xFFFFFF, darkAlpha: 0.05)

    /// Kenarlığın yerini alan ince ayırıcı çizgi (1 pt).
    static let hairline = Color(light: 0x1A1816, lightAlpha: 0.07, dark: 0xFFFFFF, darkAlpha: 0.07)

    /// Kart gölgesi. Koyu modda gölge yok; ayrımı ton farkı ve `hairline` sağlar.
    static let shadow = Color(light: 0x3C2814, lightAlpha: 0.06, dark: 0x000000, darkAlpha: 0)

    // MARK: - Metin

    /// Ana metin ve koyu dolgulu (birincil) buton zemini.
    static let ink = Color(light: 0x1A1816, dark: 0xF2F0ED)

    /// İkincil metin. Krem zeminde 5,2:1, koyu yüzeyde 6,1:1.
    static let secondaryInk = Color(light: 0x6B6560, dark: 0xA3A09B)

    /// `ink` dolgulu zeminin üzerindeki yazı ve ikon.
    static let onInk = Color(light: 0xFFFFFF, dark: 0x1A1816)

    /// İki modda da koyu mürekkep: renkli kartın üstündeki beyaz butonun yazısı.
    static let darkInk = Color(hex: 0x1A1816)

    /// Pasif öğeler (boş seri noktası, kapalı çubuk).
    static let inactive = Color(light: 0x1A1816, lightAlpha: 0.14, dark: 0xFFFFFF, darkAlpha: 0.18)

    // MARK: - Durum

    /// Doğru cevap zemini. Üzerine beyaz yazı okunur (5,0:1); iki modda da aynı.
    static let success = Color(hex: 0x178045)

    /// Doğru cevap metni ve ikonu (yüzey üzerinde).
    static let successText = Color(light: 0x146C3B, dark: 0x4CC38A)

    /// Doğru cevap için yumuşak zemin (seçenek kutusu, tamamlanan satır).
    static let successSoft = Color(light: 0x178045, lightAlpha: 0.12, dark: 0x4CC38A, darkAlpha: 0.16)

    /// Yanlış cevap zemini. Marka vermilyonundan ayırt edilsin diye daha koyu, mora çalan
    /// kırmızı; renk tek başına anlam taşımaz, yanında her zaman ✕ simgesi bulunur.
    static let error = Color(hex: 0xB3173D)

    /// Yanlış cevap metni ve ikonu (yüzey üzerinde).
    static let errorText = Color(light: 0xB3173D, dark: 0xFF6B86)

    /// Yanlış cevap için yumuşak zemin.
    static let errorSoft = Color(light: 0xB3173D, lightAlpha: 0.10, dark: 0xFF6B86, darkAlpha: 0.16)

    /// Uyarı metni ve ikonu (ör. çevrimdışı, kota uyarısı).
    static let warningText = Color(light: 0x8A5300, dark: 0xF2B04C)

    // MARK: - Kategori renkleri

    /// Anlam taşıyan kategori renkleri: açık tonlu zemin + koyu metin (koyu modda tersi).
    /// Renk tek başına anlam taşımaz; etiket metni her zaman yazılır.
    struct CategoryColor {
        /// Etiket metni ve ikon.
        let foreground: Color
        /// Etiket zemini.
        let background: Color
    }

    enum Category {
        static let vermilion = CategoryColor(
            foreground: Color(light: 0xA82A08, dark: 0xFF8A66),
            background: Color(light: 0xFBE9E3, dark: 0xEB3B0D, darkAlpha: 0.20))
        static let indigo = CategoryColor(
            foreground: Color(light: 0x2B4A94, dark: 0x9DB6F5),
            background: Color(light: 0xE6ECF8, dark: 0x5B7FD6, darkAlpha: 0.20))
        static let matcha = CategoryColor(
            foreground: Color(light: 0x356A27, dark: 0x95CF80),
            background: Color(light: 0xE5F0E1, dark: 0x5DA548, darkAlpha: 0.20))
        static let amber = CategoryColor(
            foreground: Color(light: 0x80520F, dark: 0xEBBA66),
            background: Color(light: 0xF7EEDC, dark: 0xC98A2A, darkAlpha: 0.20))
        static let plum = CategoryColor(
            foreground: Color(light: 0x7A3270, dark: 0xE09AD6),
            background: Color(light: 0xF3E6F1, dark: 0xB054A4, darkAlpha: 0.20))
        static let teal = CategoryColor(
            foreground: Color(light: 0x1D6464, dark: 0x84D4D0),
            background: Color(light: 0xE2F1F0, dark: 0x2F9A95, darkAlpha: 0.20))

        // Fiil grupları
        /// 1. grup (godan)
        static let verbGroup1 = vermilion
        /// 2. grup (ichidan)
        static let verbGroup2 = indigo
        /// 3. grup (düzensiz: する, くる, ある)
        static let verbGroup3 = plum

        // Gramer başvuru kategorileri
        static let verb = vermilion
        static let particle = indigo
        static let adjective = matcha
        static let conjunction = amber
        static let expression = plum
    }

    /// Fiil tipine göre grup rengi: 1. grup vermilyon, 2. grup çivit, düzensizler erik.
    static func verbGroupColor(_ type: VerbType) -> CategoryColor {
        switch type {
        case .ichidan: Category.verbGroup2
        case .suru, .kuru, .aru: Category.verbGroup3
        default: Category.verbGroup1
        }
    }

    /// Gramer başvuru kategorisinin rengi.
    static func grammarCategoryColor(_ category: GrammarCategory) -> CategoryColor {
        switch category {
        case .verb: Category.verb
        case .particle: Category.particle
        case .adjective: Category.adjective
        case .conjunction: Category.conjunction
        case .expression: Category.expression
        }
    }

    // MARK: - Köşe yarıçapı

    /// Üç köşe yarıçapı ve kapsül. Kapsül için `Capsule()` kullanılır.
    enum Radius {
        /// Küçük öğeler: etiket, küçük buton, giriş alanı.
        static let small: CGFloat = 12
        /// Kartlar.
        static let medium: CGFloat = 20
        /// Öne çıkan kart, sayfa.
        static let large: CGFloat = 28
    }

    // MARK: - Boşluk

    enum Spacing {
        static let xxSmall: CGFloat = 4
        static let xSmall: CGFloat = 8
        static let small: CGFloat = 12
        static let medium: CGFloat = 16
        /// Ekran kenar boşluğu.
        static let large: CGFloat = 20
        static let xLarge: CGFloat = 24
        static let xxLarge: CGFloat = 32
    }

    // MARK: - Yükseklik (gölge)

    enum Elevation {
        /// Kart gölgesinin bulanıklık yarıçapı.
        static let cardRadius: CGFloat = 12
        /// Kart gölgesinin dikey kayması.
        static let cardY: CGFloat = 6
    }

    // MARK: - Boyutlar

    enum Size {
        /// En küçük dokunma alanı (HIG).
        static let minTouchTarget: CGFloat = 44
        /// Kart içindeki yuvarlak ikon kabı.
        static let iconChip: CGFloat = 40
    }
}

// MARK: - Renk yardımcıları

extension Color {
    /// 0xRRGGBB biçimindeki sabit renk.
    init(hex: UInt32, alpha: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: alpha))
    }

    /// Açık ve koyu modda ayrı değer alan renk.
    init(light: UInt32, lightAlpha: Double = 1, dark: UInt32, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32, alpha: Double) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: CGFloat(alpha)
        )
    }
}
