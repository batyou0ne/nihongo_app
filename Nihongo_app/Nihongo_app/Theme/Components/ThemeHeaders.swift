import SwiftUI

/// Bütün sekmelerin ortak sayfa başlığı (plan madde 10). Sayfanın kaydırılan içeriğinin
/// en üstünde durur; `navigationTitle` yerine kullanılır.
///
/// Solda başlık (ve isteğe bağlı alt başlık), sağda isteğe bağlı eylemler (ör. `CircleIconButton`).
/// Büyük yazıda eylemler başlığın altına iner, başlık sıkışmaz.
struct PageHeader<Title: View, Trailing: View>: View {
    private let title: Title
    private let trailing: Trailing

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Özel başlık görünümüyle (ör. ana ekrandaki 開門 logosu).
    init(@ViewBuilder title: () -> Title, @ViewBuilder trailing: () -> Trailing) {
        self.title = title()
        self.trailing = trailing()
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.small))

        layout {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.Spacing.xSmall) {
                trailing
            }
        }
        .padding(.top, Theme.Spacing.xSmall)
    }
}

extension PageHeader where Title == PageTitleText {
    /// Metin başlıklı sayfa başlığı ve sağda eylemler.
    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: { PageTitleText(title: title, subtitle: subtitle) }, trailing: trailing)
    }
}

extension PageHeader where Title == PageTitleText, Trailing == EmptyView {
    /// Yalnızca metin başlıklı sayfa başlığı.
    init(_ title: String, subtitle: String? = nil) {
        self.init(title: { PageTitleText(title: title, subtitle: subtitle) }, trailing: { EmptyView() })
    }
}

/// `PageHeader`'ın metin başlığı: marka fontunda büyük başlık, altında ikincil metin.
struct PageTitleText: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxSmall) {
            Text(title)
                .themeFont(.pageTitle)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .themeFont(.subheadline)
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
    }
}

/// Sayfa içindeki bölüm başlığı ("Tekrar ve ilerleme").
struct SectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .themeFont(.sectionTitle)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
