import SwiftUI

// MARK: - Grammar Reference Main View

/// Dilbilgisi Başvuru Kütüphanesi — beş gramer kategorisini kart olarak listeler.
/// Fiil kategorisi → VerbCategoryListView (N5 sözcük listesinden fiiller)
/// Diğer kategoriler → GrammarCategoryListView (N5 gramer kuralları)
struct GrammarReferenceView: View {

    private let categories: [(category: GrammarCategory, icon: String, color: Theme.CategoryColor)] = [
        (.verb,        "arrowshape.turn.up.right.fill", Theme.grammarCategoryColor(.verb)),
        (.particle,    "link",                          Theme.grammarCategoryColor(.particle)),
        (.adjective,   "paintpalette.fill",             Theme.grammarCategoryColor(.adjective)),
        (.conjunction, "arrow.triangle.merge",          Theme.grammarCategoryColor(.conjunction)),
        (.expression,  "quote.bubble.fill",             Theme.grammarCategoryColor(.expression)),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {

                Text("Bir kategoriye tıkla, kuralları ve formları incele.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryInk)
                    .padding(.top, 4)

                VStack(spacing: 14) {
                    ForEach(categories, id: \.category) { entry in
                        navigationLinkForCategory(entry)
                    }
                }
            }
            .padding(20)
            .padding(.bottom, 90)
        }
        .scrollIndicators(.hidden)
        // Zemin, Sözlük ekranının `themeScreenBackground()`'ından gelir.
        .tint(Theme.accent)
    }

    // MARK: - Navigation Routing

    @ViewBuilder
    private func navigationLinkForCategory(
        _ entry: (category: GrammarCategory, icon: String, color: Theme.CategoryColor)
    ) -> some View {
        if entry.category == .verb {
            NavigationLink {
                VerbCategoryListView()
            } label: {
                categoryCard(entry, subtitle: verbSubtitle())
            }
        } else {
            NavigationLink {
                GrammarCategoryListView(
                    category: entry.category,
                    accentColor: entry.color.foreground
                )
            } label: {
                categoryCard(entry, subtitle: grammarSubtitle(entry.category))
            }
        }
    }

    // MARK: - Category Card

    private func categoryCard(
        _ entry: (category: GrammarCategory, icon: String, color: Theme.CategoryColor),
        subtitle: String
    ) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(entry.color.background)
                    .frame(width: 52, height: 52)
                Image(systemName: entry.icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(entry.color.foreground)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.category.displayName)
                    .themeFont(.cardTitle)
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryInk)
            }

            Spacer()

            Image(systemName: "arrow.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.secondaryInk)
        }
        .padding(16)
        .themeSurface()
    }

    // MARK: - Subtitles

    private func grammarSubtitle(_ category: GrammarCategory) -> String {
        let count = ContentStore.loadGrammar(level: "N5").filter { $0.category == category }.count
        return "\(count) kural · N5"
    }

    private func verbSubtitle() -> String {
        "Çekim tabloları · N5 fiilleri"
    }
}

#Preview {
    GrammarReferenceView()
}
