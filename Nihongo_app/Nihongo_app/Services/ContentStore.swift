import Foundation
import os

/// Statik içerik JSON'larını (hiragana/katakana/kanji/kelime/gramer/hikaye/senaryo) yükleyen
/// tek nokta. Ekranlar dosya okumaz; buradan alır.
///
/// - Her dosya bir kez çözülür ve bellekte tutulur (içerik uygulama boyunca değişmez).
/// - `preload()` açılışta tüm dosyaları arka planda çözer; böylece ekranlardaki çağrılar
///   ana thread'de disk okumadan önbellekten döner.
/// - Dosya yoksa ya da çözülemezse hata loglanır, debug derlemede `assertionFailure` ile
///   yakalanır; kullanıcıya boş liste döner.
nonisolated enum ContentStore {
    static let levels = ["N5", "N4", "N3", "N2", "N1"]

    private static let logger = Logger(subsystem: "com.batuhankeskn0.Nihongo-app", category: "ContentStore")
    private static let cache = OSAllocatedUnfairLock<[String: any Sendable]>(initialState: [:])

    static func loadCharacters(_ type: CharacterType) -> [JapaneseCharacter] {
        let fileName = type == .hiragana ? "HiraganaData" : "KatakanaData"
        guard var loaded: [JapaneseCharacter] = load(fileName) else { return [] }
        for index in loaded.indices { loaded[index].type = type }
        return loaded
    }

    static func loadKanji(level: String = "N5") -> [Kanji] {
        load("\(level)KanjiData") ?? []
    }

    static func loadVocabulary(level: String = "N5") -> [VocabularyWord] {
        load("\(level)VocabularyData") ?? []
    }

    static func loadGrammar(level: String = "N5") -> [GrammarPoint] {
        load("\(level)GrammarData") ?? []
    }

    static func loadGrammarSyllabus(level: String = "N5") -> [GrammarUnit] {
        load("\(level)GrammarSyllabus") ?? []
    }

    static func loadStories(level: String = "N5") -> [Story] {
        load("\(level)StoriesData") ?? []
    }

    static func loadScenarios() -> [ConversationScenario] {
        load("ScenariosData") ?? []
    }

    // MARK: - Önceden yükleme

    /// Tüm içerik dosyalarını arka planda çözüp önbelleğe koyar. Açılışta bir kez çağrılır.
    static func preload() async {
        await Task.detached(priority: .utility) {
            let start = ContinuousClock.now
            _ = loadCharacters(.hiragana)
            _ = loadCharacters(.katakana)
            for level in levels {
                _ = loadKanji(level: level)
                _ = loadVocabulary(level: level)
                _ = loadGrammar(level: level)
                _ = loadGrammarSyllabus(level: level)
                _ = loadStories(level: level)
            }
            _ = loadScenarios()
            let elapsed = ContinuousClock.now - start
            logger.info("İçerik önbelleğe alındı: \(elapsed, privacy: .public)")
        }.value
    }

    // MARK: - Bölümler (part)

    /// Kanji seviyesini eşit 4 parçaya böler. Hem KanjiPartSelectionView hem de ana
    /// ekrandaki "Kaldığın yer" kartı bunu kullanır — bölümleme mantığı tek yerde
    /// kalsın ki iki taraf farklı kartlara işaret etmesin.
    static func kanjiParts(level: String = "N5", partCount: Int = 4) -> [[Kanji]] {
        chunks(of: loadKanji(level: level), partCount: partCount)
    }

    /// Kelime seviyesini 25'erlik parçalara böler (aynı gerekçe: bkz. kanjiParts).
    static func vocabularyParts(level: String = "N5", partSize: Int = 25) -> [[VocabularyWord]] {
        chunks(of: loadVocabulary(level: level), size: partSize)
    }

    private static func chunks<T>(of items: [T], partCount: Int) -> [[T]] {
        guard !items.isEmpty, partCount > 0 else { return [] }
        let size = Int(ceil(Double(items.count) / Double(partCount)))
        return chunks(of: items, size: size)
    }

    private static func chunks<T>(of items: [T], size: Int) -> [[T]] {
        guard !items.isEmpty, size > 0 else { return [] }
        return stride(from: 0, to: items.count, by: size).map {
            Array(items[$0..<min($0 + size, items.count)])
        }
    }

    // MARK: - Dosya okuma

    private static func load<T: Decodable & Sendable>(_ fileName: String) -> T? {
        if let cached = cache.withLock({ $0[fileName] }) as? T {
            return cached
        }
        guard let decoded: T = decode(fileName) else { return nil }
        cache.withLock { $0[fileName] = decoded }
        return decoded
    }

    private static func decode<T: Decodable>(_ fileName: String) -> T? {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json") else {
            logger.error("İçerik dosyası bulunamadı: \(fileName, privacy: .public)")
            assertionFailure("İçerik dosyası bulunamadı: \(fileName)")
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            logger.error("İçerik çözülemedi: \(fileName, privacy: .public) — \(String(describing: error), privacy: .public)")
            assertionFailure("İçerik çözülemedi: \(fileName): \(error)")
            return nil
        }
    }
}
