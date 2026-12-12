import SwiftUI

/// Tek bir gramer konusunun ders ekranı. Kullanıcıya sırasıyla:
/// kısa açıklama → formül → 2-3 örnek cümle → "Pratiğe geç" gösterir.
/// (Bkz. modül tasarımındaki öğrenme akışı; içerik N5GrammarData.json'dan gelir.)
struct GrammarLessonView: View {
    let point: GrammarPoint
    var isSessionMode: Bool = false
    var onNext: (() -> Void)? = nil

    @State private var showConjugationTable = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                formulaBox
                examplesSection

                // Fiil kategorisindeyse çekim tablosu butonu göster
                if point.category == .verb {
                    conjugationTableButton
                }

                if isSessionMode {
                    Button {
                        onNext?()
                    } label: {
                        Text("Anladım, Devam Et →")
                            .font(.system(size: 17, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Theme.ink)
                            .foregroundStyle(Theme.onInk)
                    }
                    .padding(.top, 4)
                } else {
                    NavigationLink {
                        AccountRequiredView {
                            GrammarPracticeView(points: [point], title: point.title)
                        }
                    } label: {
                        Text("Pratiğe geç →")
                            .font(.system(size: 17, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Theme.ink)
                            .foregroundStyle(Theme.onInk)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .background(Theme.paper)
        .navigationTitle(point.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showConjugationTable) {
            VerbConjugationView(
                hiragana: "たべる",
                kanji: "食べる",
                turkishMeaning: "yemek (örnek fiil)"
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(point.pattern)
                .font(Theme.japanese(34, weight: .bold))
                .foregroundStyle(Theme.accent)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(point.romaji)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryInk)
            Text(point.explanation)
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var formulaBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Formül")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Theme.secondaryInk)
            Text(point.formula)
                .font(Theme.japanese(18, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .themeSurface()
    }

    // MARK: - Conjugation Table Button

    private var conjugationTableButton: some View {
        Button {
            showConjugationTable = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "tablecells")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fiil Çekim Tablosu")
                        .themeFont(.cardTitle)
                        .foregroundStyle(Theme.ink)
                    Text("Geçmiş, Olumsuz, て, ます formlarını gör")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryInk)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .padding()
            .themeSurface()
        }
        .buttonStyle(.plain)
    }

    private var examplesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Örnekler")
                .themeFont(.sectionTitle)
                .foregroundStyle(Theme.ink)

            ForEach(point.examples, id: \.japanese) { example in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        FuriganaText(text: example.japanese, font: Theme.japanese(20, weight: .semibold), color: Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button {
                            AudioService.shared.speak(example.hiragana ?? example.japanese)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text(example.romaji)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryInk)
                    Text(example.turkish)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .themeSurface()
            }
        }
    }
}

#Preview {
    NavigationStack {
        GrammarLessonView(point: ContentStore.loadGrammar().first ?? GrammarPoint(
            key: "demo", pattern: "～は～です", romaji: "~ wa ~ desu", title: "A wa B desu",
            explanation: "En temel cümle yapısı.", formula: "[A] + は + [B] + です",
            category: .particle, difficulty: 1,
            examples: [GrammarExample(japanese: "私は学生です。", hiragana: "わたしはがくせいです。", romaji: "watashi wa gakusei desu.", turkish: "Ben öğrenciyim.")],
            questions: []
        ))
    }
}
