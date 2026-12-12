import SwiftUI

/// Tek bir hiragana/katakana kartı. Öne Japonca karakteri büyük gösterir,
/// dokununca 3B flip animasyonuyla arkaya döner ve romaji + Türkçe okunuşu gösterir.
struct CharacterCardView: View {
    let character: JapaneseCharacter
    var accentColor: Color = Theme.accent

    @State private var isFlipped = false

    var body: some View {
        ZStack {
            front
                .opacity(isFlipped ? 0 : 1)
            back
                .opacity(isFlipped ? 1 : 0)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .onTapGesture {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                isFlipped.toggle()
            }
        }
        .frame(width: 160, height: 200)
    }

    private var front: some View {
        cardBackground {
            VStack(spacing: 8) {
                Text(character.character)
                    .font(Theme.japanese(72, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
        }
    }

    private var back: some View {
        cardBackground {
            VStack(spacing: 6) {
                Text(character.romaji)
                    .themeFont(.pageTitle)
                Text(character.turkishPronunciation)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func cardBackground<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Rectangle()
            .fill(Theme.paper)
            .overlay(Rectangle().strokeBorder(Theme.accent, lineWidth: 2))
            .overlay(content())
    }
}

#Preview {
    CharacterCardView(
        character: JapaneseCharacter(character: "あ", romaji: "a", turkishPronunciation: "a", row: "a", strokeCount: 3),
        accentColor: Theme.accent
    )
    .padding()
}
