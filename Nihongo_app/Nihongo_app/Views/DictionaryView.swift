import SwiftUI

enum DictionaryTab: CaseIterable {
    case vocabulary
    case grammar

    var title: String {
        switch self {
        case .vocabulary: L10n.dictionaryVocabularyTab
        case .grammar: L10n.grammarLibraryTitle
        }
    }
}

struct DictionaryView: View {
    @State private var allWords: [VocabularyWord] = []
    @State private var searchText = ""
    @State private var selectedTab: DictionaryTab = .vocabulary

    var filteredWords: [VocabularyWord] {
        if searchText.isEmpty {
            return allWords
        } else {
            return allWords.filter { word in
                word.turkishMeaning.localizedCaseInsensitiveContains(searchText) ||
                word.kanji.contains(searchText) ||
                word.hiragana.contains(searchText) ||
                word.romaji.localizedCaseInsensitiveContains(searchText)
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                PageHeader(selectedTab == .vocabulary ? L10n.dictionaryTitle : L10n.grammarLibraryTitle)
                    .padding(.horizontal, Theme.Spacing.large)

                Picker("", selection: $selectedTab) {
                    ForEach(DictionaryTab.allCases, id: \.self) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.Spacing.large)
                .padding(.vertical, Theme.Spacing.small)

                if selectedTab == .vocabulary {
                    vocabularyContent
                } else {
                    GrammarReferenceView()
                }
            }
            .themeScreenBackground()
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .onAppear {
            if allWords.isEmpty {
                allWords = ContentStore.loadVocabulary(level: "N5")
            }
        }
    }

    private var vocabularyContent: some View {
        VStack(spacing: 0) {
            // Custom Search Bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.secondaryInk)
                
                TextField(L10n.dictionarySearch, text: $searchText)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.secondaryInk)
                    }
                }
            }
            .padding(12)
            .themeField()
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            List(filteredWords) { word in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(word.displayText)
                                .font(Theme.japanese(20, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            if !word.kanji.isEmpty {
                                Text(word.hiragana)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.secondaryInk)
                            }
                        }
                        Text(word.turkishMeaning)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                    }
                    
                    Spacer()
                    
                    Button {
                        AudioService.shared.speak(word.speechText)
                    } label: {
                        Image(systemName: "speaker.wave.2.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityLabel(L10n.listenButton)
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(Theme.hairline)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }
}

#Preview {
    DictionaryView()
}
