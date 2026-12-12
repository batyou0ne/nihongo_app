import Foundation

/// Tüm arayüz string'lerini Türkçe / İngilizce olarak barındıran lokalizasyon katmanı.
/// View'lar `L10n.tabHome` gibi statik property'ler üzerinden erişir; LanguageManager.shared
/// değiştiğinde @Observable zinciri ile arayüz otomatik güncellenir.
enum L10n {
    private static var lang: LanguageManager.AppLanguage {
        LanguageManager.shared.current
    }

    // MARK: - Seviye satırları
    static func grammarTopicCount(_ count: Int) -> String { lang == .turkish ? "\(count) konu" : "\(count) topics" }
    static func vocabularyWordCount(_ count: Int) -> String { lang == .turkish ? "\(count) kelime" : "\(count) words" }
    static func lockedLevelSubtitle(_ detail: String) -> String { lang == .turkish ? "Kilitli · \(detail)" : "Locked · \(detail)" }

    /// Büyük/küçük harf dönüşümü ve tarih biçimi için dil yerel ayarı.
    static var locale: Locale { Locale(identifier: lang == .turkish ? "tr_TR" : "en_US") }
    /// Seri şeridinin VoiceOver özeti.
    static func streakWeekSummary(studied: Int, total: Int) -> String {
        lang == .turkish
            ? "Son \(total) gün: \(studied) gün çalışıldı"
            : "Last \(total) days: studied on \(studied)"
    }

    // MARK: - Marka
    /// Logo (Japonca, çevrilmez).
    static var appLogo: String { "開門" }

    // MARK: - Tab Bar
    static var tabHome: String { lang == .turkish ? "Ana" : "Home" }
    static var tabAlphabet: String { lang == .turkish ? "Alfabe" : "Alphabet" }
    static var tabGrammar: String { lang == .turkish ? "Gramer" : "Grammar" }
    static var tabVocabulary: String { lang == .turkish ? "Kelime" : "Vocab" }
    static var tabDictionary: String { lang == .turkish ? "Sözlük" : "Dictionary" }
    static var tabReference: String { lang == .turkish ? "Kütüphane" : "Library" }

    // MARK: - Home
    static func streakText(_ count: Int) -> String {
        lang == .turkish ? "\(count) günlük seri" : "\(count) day streak"
    }
    static var noStreak: String { lang == .turkish ? "Seri yok — bugün başla" : "No streak — start today" }
    static var resumeLabel: String { lang == .turkish ? "KALDIĞIN YER" : "WHERE YOU LEFT OFF" }
    static var resumeButton: String { lang == .turkish ? "Devam et" : "Continue" }

    /// Seri şeridindeki kısa gün adı ("Pt", "Sa" / "Mo", "Tu").
    static func weekdayShort(_ date: Date) -> String {
        let identifier = lang == .turkish ? "tr_TR" : "en_US"
        let formatter: DateFormatter
        if let cached = weekdayFormatters[identifier] {
            formatter = cached
        } else {
            formatter = DateFormatter()
            formatter.locale = Locale(identifier: identifier)
            formatter.setLocalizedDateFormatFromTemplate("EEEEEE")
            weekdayFormatters[identifier] = formatter
        }
        return formatter.string(from: date)
    }
    /// Dil başına bir biçimlendirici; her çizimde yeniden oluşturulmasın.
    private static var weekdayFormatters: [String: DateFormatter] = [:]

    // MARK: - Sections
    static var sectionReview: String { lang == .turkish ? "Tekrar ve ilerleme" : "Review and progress" }
    static var sectionPractice: String { lang == .turkish ? "Pratik" : "Practice" }
    static var sectionLearn: String { lang == .turkish ? "Öğren" : "Learn" }
    /// Kelime seviyesindeki tüm parçaların başlığı.
    static func allPartsTitle(_ count: Int) -> String {
        lang == .turkish ? "Tüm bölümler (\(count) parça)" : "All parts (\(count))"
    }

    // MARK: - Review & Progress cards
    static var reviewTitle: String { lang == .turkish ? "Tekrar Çalış" : "Review" }
    static var reviewNoItems: String { lang == .turkish ? "Bekleyen öğe yok" : "No items pending" }
    /// Tekrar kartında sayının altındaki birim ("12" → "öğe bekliyor").
    static var reviewWaitingUnit: String { lang == .turkish ? "öğe bekliyor" : "items waiting" }
    static var progressTitle: String { lang == .turkish ? "İlerleme" : "Progress" }
    /// İlerleme kartında sayının altındaki birim ("142" → "öğrenildi").
    static var learnedUnit: String { lang == .turkish ? "öğrenildi" : "learned" }

    // MARK: - Practice
    static var scenarioPractice: String { lang == .turkish ? "Sohbet Pratiği" : "Chat Practice" }
    static var scenarioPracticeSubtitle: String {
        lang == .turkish ? "Hazır sahnelerde rol yap" : "Role-play everyday scenes"
    }
    static var aiChat: String { lang == .turkish ? "AI ile Sohbet" : "Chat with AI" }
    static var aiChatSubtitle: String {
        lang == .turkish ? "Serbest konuş, düzeltme al" : "Talk freely, get corrections"
    }

    // MARK: - Alphabet
    static var alphabetTitle: String { lang == .turkish ? "Alfabe" : "Alphabet" }
    static var alphabetChartTitle: String { lang == .turkish ? "Alfabe Tablosu" : "Alphabet Chart" }
    static var alphabetChartSubtitle: String { lang == .turkish ? "Harfe dokunarak sesini dinle" : "Tap any character to listen" }
    static var basicAlphabetTab: String { lang == .turkish ? "Temel (46 Harf)" : "Basic (46)" }
    static var dakutenAlphabetTab: String { lang == .turkish ? "Tenten & Maru" : "Dakuten" }
    static var practiceCardsTab: String { lang == .turkish ? "Kartlarla Çalış" : "Practice Cards" }
    static var kanjiChartSubtitle: String { lang == .turkish ? "Kanji'ye dokunarak sesini ve anlamını incele" : "Tap any kanji to listen and inspect meaning" }

    // MARK: - Grammar
    static var grammarTitle: String { lang == .turkish ? "Gramer" : "Grammar" }
    static func grammarLevel(_ level: String) -> String {
        lang == .turkish ? "\(level) Gramer" : "\(level) Grammar"
    }
    static func grammarSubtitle(_ topics: Int, _ categories: Int) -> String {
        lang == .turkish ? "\(topics) konu · \(categories) kategori" : "\(topics) topics · \(categories) categories"
    }

    // MARK: - Vocabulary
    static var vocabularyTitle: String { lang == .turkish ? "Kelimeler" : "Words" }
    static func vocabularyLevel(_ level: String) -> String {
        lang == .turkish ? "\(level) Kelimeler" : "\(level) Words"
    }
    static func vocabularySubtitle(_ words: Int, _ parts: Int) -> String {
        lang == .turkish ? "\(words) kelime · \(parts) bölüm" : "\(words) words · \(parts) parts"
    }

    // MARK: - Reading
    static var readingTitle: String { lang == .turkish ? "Okuma" : "Reading" }
    static var readingCardTitle: String { lang == .turkish ? "Hikayeler" : "Stories" }
    static var readingCardSubtitle: String {
        lang == .turkish ? "Seviyene uygun kısa hikayeler" : "Short stories for your level"
    }
    static func sentenceCount(_ count: Int) -> String {
        lang == .turkish ? "\(count) cümle" : "\(count) sentences"
    }

    // MARK: - Dictionary
    static var dictionaryVocabularyTab: String { lang == .turkish ? "Kelime sözlüğü" : "Vocabulary" }
    static var grammarLibraryTitle: String { lang == .turkish ? "Dilbilgisi kütüphanesi" : "Grammar library" }
    static var dictionaryTitle: String { lang == .turkish ? "Sözlük" : "Dictionary" }
    static var dictionarySearch: String { lang == .turkish ? "Kelime veya anlam ara..." : "Search word or meaning..." }

    // MARK: - Soon / locked
    static var comingSoon: String { lang == .turkish ? "Yakında" : "Coming soon" }

    // MARK: - Kanji
    static func kanjiLevel(_ level: String) -> String {
        "\(level) Kanji's"
    }
    static func kanjiSubtitle(_ count: Int, _ parts: Int) -> String {
        lang == .turkish ? "\(count) kanji · \(parts) bölüm" : "\(count) kanji · \(parts) parts"
    }
    static func kanjiPartTitle(_ level: String, _ part: Int) -> String {
        "\(level) Kanji's Part \(part)"
    }
    static func kanjiCount(_ count: Int) -> String {
        "\(count) kanji"
    }

    // MARK: - Flashcard / Quiz
    static var quickQuiz: String { lang == .turkish ? "Hızlı Quiz" : "Quick Quiz" }
    static func learnedCount(_ learned: Int, _ total: Int) -> String {
        lang == .turkish ? "\(learned)/\(total) öğrenildi" : "\(learned)/\(total) learned"
    }
    static var hintButton: String { lang == .turkish ? "İpucu" : "Hint" }
    /// Kart özetinde Türkçe okunuş etiketi (ör. "Türkçe: şi").
    static func turkishReading(_ value: String) -> String {
        lang == .turkish ? "Türkçe: \(value)" : "Turkish: \(value)"
    }
    static var answerCorrectA11y: String { lang == .turkish ? "doğru cevap" : "correct answer" }
    static var answerWrongA11y: String { lang == .turkish ? "yanlış cevap" : "wrong answer" }
    static var tapToContinue: String { lang == .turkish ? "Devam etmek için karta dokun" : "Tap card to continue" }
    static var continueButton: String { lang == .turkish ? "Devam Et" : "Continue" }
    static var closeButton: String { lang == .turkish ? "Kapat" : "Close" }
    static var finishButton: String { lang == .turkish ? "Bitir" : "Finish" }
    static func scoreResult(_ score: Int, _ total: Int) -> String {
        lang == .turkish ? "\(score) / \(total) doğru" : "\(score) / \(total) correct"
    }

    // MARK: - Lesson Complete
    static var lessonCompleteTitle: String { lang == .turkish ? "Harika iş, ders tamamlandı" : "Great job, lesson complete" }

    // MARK: - Session Summary
    static var sessionSummary: String { lang == .turkish ? "Oturum Özeti" : "Session Summary" }
    static var cardsSeenLabel: String { lang == .turkish ? "Gördüğün kart" : "Cards seen" }
    static var wrongAnswersLabel: String { lang == .turkish ? "Yanlış cevap" : "Wrong answers" }
    static var perfectScore: String { lang == .turkish ? "Hiç yanlışın yok — mükemmel! 🎉" : "No mistakes — perfect! 🎉" }
    static var wrongItemsTitle: String { lang == .turkish ? "Yanlış yaptıkların" : "Items you got wrong" }
    static var addedToReview: String { lang == .turkish ? "Bunlar \"Tekrar Çalış\" listesine eklendi." : "These were added to your review list." }

    // MARK: - Review List
    static var reviewNavTitle: String { lang == .turkish ? "Tekrar Çalış" : "Review" }
    static var reviewEmptyTitle: String { lang == .turkish ? "Harika!" : "Great!" }
    static var reviewEmptyMessage: String { lang == .turkish ? "Tekrar çalışman gereken bir şey yok. Yanlış yaptığın kartlar burada birikir." : "Nothing to review. Cards you get wrong will appear here." }
    static func practiceWithThese() -> String { lang == .turkish ? "Bunlarla çalış →" : "Practice these →" }
    static var learnedButton: String { lang == .turkish ? "Öğrendim ✓" : "Learned ✓" }
    static func reviewPrefix(_ name: String) -> String {
        lang == .turkish ? "Tekrar: \(name)" : "Review: \(name)"
    }

    // MARK: - Progress Overview
    static var progressNavTitle: String { lang == .turkish ? "İlerleme" : "Progress" }
    static var learnedSection: String { lang == .turkish ? "Öğrenilenler" : "Learned" }
    static var streakSection: String { lang == .turkish ? "Seri" : "Streak" }
    static func longestStreak(_ count: Int) -> String {
        lang == .turkish ? "En uzun: \(count)" : "Longest: \(count)"
    }
    static func levelLabel(_ level: Int) -> String {
        lang == .turkish ? "Seviye \(level)" : "Level \(level)"
    }
    static var studyTime: String { lang == .turkish ? "Çalışma Süresi" : "Study Time" }
    static func permanentlyLearned(_ count: Int) -> String {
        lang == .turkish ? "🏆 \(count) tanesi kalıcı öğrenildi (4+ doğru tekrar)" : "🏆 \(count) permanently learned (4+ correct reviews)"
    }
    static func timeFormatted(hours: Int, minutes: Int) -> String {
        if lang == .turkish {
            return hours > 0 ? "\(hours) sa \(minutes) dk" : "\(minutes) dk"
        } else {
            return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        }
    }
    static var chartDay: String { lang == .turkish ? "Gün" : "Day" }
    static var chartMinutes: String { lang == .turkish ? "Dakika" : "Minutes" }

    // MARK: - Auth / Account
    static var accountTitle: String { lang == .turkish ? "Hesabım" : "My Account" }
    static func ageLabel(_ age: Int) -> String {
        lang == .turkish ? "Yaş: \(age)" : "Age: \(age)"
    }
    static var accountSyncInfo: String {
        lang == .turkish
        ? "İlerlemen bu hesaba bağlı. Başka bir cihazda aynı hesapla giriş yaptığında kaldığın yerden devam edersin."
        : "Your progress is linked to this account. Sign in on another device to pick up where you left off."
    }
    static var signOutButton: String { lang == .turkish ? "Çıkış Yap" : "Sign Out" }

    // MARK: - Sign In
    static var signUpTitle: String { lang == .turkish ? "Hesap oluştur" : "Create Account" }
    static var signInTitle: String { lang == .turkish ? "Giriş yap" : "Sign In" }
    static var signInDescription: String {
        lang == .turkish
        ? "İlerlemen hesabına kaydedilir; başka bir cihazdan giriş yaptığında kaldığın yerden devam edersin."
        : "Your progress is saved to your account. Sign in from another device to continue where you left off."
    }
    static var firstNamePlaceholder: String { lang == .turkish ? "Ad" : "First Name" }
    static var lastNamePlaceholder: String { lang == .turkish ? "Soyad" : "Last Name" }
    static var agePlaceholder: String { lang == .turkish ? "Yaş (opsiyonel)" : "Age (optional)" }
    static var emailPlaceholder: String { "Email" }
    static var passwordPlaceholder: String { lang == .turkish ? "Şifre (en az 6 karakter)" : "Password (min 6 chars)" }
    static var signUpButton: String { lang == .turkish ? "Kayıt Ol" : "Sign Up" }
    static var signInButton: String { lang == .turkish ? "Giriş Yap" : "Sign In" }
    static var alreadyHaveAccount: String { lang == .turkish ? "Zaten hesabın var mı? Giriş yap" : "Already have an account? Sign in" }
    static var noAccount: String { lang == .turkish ? "Hesabın yok mu? Kayıt ol" : "Don't have an account? Sign up" }
    static var forgotPassword: String { lang == .turkish ? "Şifremi unuttum" : "Forgot password" }
    static var orDivider: String { lang == .turkish ? "veya" : "or" }
    static var googleSignIn: String { lang == .turkish ? "Google ile devam et" : "Continue with Google" }
    static var appleSignInFailed: String {
        lang == .turkish
            ? "Apple ile giriş tamamlanamadı. Ayarlar'da Apple Kimliğine giriş yaptığından emin olup tekrar dene."
            : "Couldn't complete Sign in with Apple. Make sure you're signed in to your Apple Account in Settings and try again."
    }
    static var accountExistsWithDifferentProvider: String {
        lang == .turkish
            ? "Bu e-posta başka bir giriş yöntemiyle kayıtlı. Önce o yöntemle (Google veya e-posta) giriş yap."
            : "This email is already registered with another sign-in method. Sign in with that method (Google or email) instead."
    }
    static var continueAsGuest: String { lang == .turkish ? "Şimdilik göz atmaya devam et" : "Keep browsing for now" }
    static var emptyEmailPassword: String { lang == .turkish ? "Email ve şifre boş bırakılamaz." : "Email and password cannot be empty." }
    static var emptyName: String { lang == .turkish ? "Ad ve soyad boş bırakılamaz." : "First and last name cannot be empty." }
    static var passwordResetPrompt: String { lang == .turkish ? "Şifre sıfırlama için üstteki alana email adresini yaz." : "Enter your email above to reset your password." }
    static func passwordResetSent(_ email: String) -> String {
        lang == .turkish ? "Şifre sıfırlama bağlantısı \(email) adresine gönderildi." : "Password reset link sent to \(email)."
    }

    // MARK: - Chat
    static var aiPracticeTitle: String { lang == .turkish ? "AI Pratik" : "AI Practice" }
    static var chatInputPlaceholder: String { lang == .turkish ? "Japonca veya Türkçe yaz..." : "Write in Japanese or English..." }

    // MARK: - Scenarios
    static var scenariosTitle: String { lang == .turkish ? "Senaryolar" : "Scenarios" }
    static var howToRespond: String { lang == .turkish ? "Nasıl cevap verirsin?" : "How would you respond?" }
    /// Sesli okuma düğmesinin VoiceOver etiketi.
    static var showTranslation: String { lang == .turkish ? "Çeviriyi göster" : "Show translation" }
    static var hideTranslation: String { lang == .turkish ? "Çeviriyi gizle" : "Hide translation" }
    static var listenButton: String { lang == .turkish ? "Dinle" : "Listen" }
    /// Seçenek kutusunun VoiceOver sonucu.
    static var answerCorrect: String { lang == .turkish ? "Doğru cevap" : "Correct answer" }
    static var answerWrong: String { lang == .turkish ? "Yanlış cevap" : "Wrong answer" }
    static var correctFeedback: String { lang == .turkish ? "Doğru!" : "Correct!" }
    static var wrongFeedback: String { lang == .turkish ? "Yanlış, tekrar dene!" : "Wrong, try again!" }
    static var typingIndicator: String { lang == .turkish ? "Yazıyor..." : "Typing..." }
    static var congratulations: String { lang == .turkish ? "Tebrikler!" : "Congratulations!" }
    static var scenarioComplete: String {
        lang == .turkish ? "Bu konuşma senaryosunu başarıyla tamamladın." : "You successfully completed this conversation scenario."
    }

    // MARK: - Story Reader
    static var storyVocabulary: String { lang == .turkish ? "Hikayenin Kelimeleri" : "Story Vocabulary" }
    static var completeStory: String { lang == .turkish ? "Hikayeyi Tamamla" : "Complete Story" }
    static var backButton: String { lang == .turkish ? "Geri" : "Back" }
    static var sentenceReview: String { lang == .turkish ? "Cümle İncelemesi" : "Sentence Review" }
    static var translationLabel: String { lang == .turkish ? "Türkçe Çeviri" : "Translation" }
    static var keyVocabulary: String { lang == .turkish ? "Anahtar Kelimeler" : "Key Vocabulary" }
    static var noNewVocab: String { lang == .turkish ? "Bu cümle için yeni kelime yok." : "No new vocabulary for this sentence." }

    // MARK: - Story Types
    static func storyTypeName(_ type: String) -> String {
        switch type {
        case "hiragana":
            return lang == .turkish ? "Sadece Hiragana" : "Hiragana Only"
        case "hiraganaKatakana":
            return lang == .turkish ? "Hiragana + Katakana" : "Hiragana + Katakana"
        case "hiraganaKanji":
            return lang == .turkish ? "Hiragana + Kanji" : "Hiragana + Kanji"
        case "all":
            return lang == .turkish ? "Hiragana + Katakana + Kanji" : "Hiragana + Katakana + Kanji"
        default:
            return type
        }
    }

    // MARK: - LearnableItemKind display names
    static func itemKindName(_ kind: String) -> String {
        switch kind {
        case "hiraganaCharacter":
            return "Hiragana"
        case "katakanaCharacter":
            return "Katakana"
        case "vocabularyWord":
            return lang == .turkish ? "Kelimeler" : "Words"
        case "kanji":
            return "Kanji"
        case "grammar":
            return lang == .turkish ? "Gramer" : "Grammar"
        default:
            return kind
        }
    }

    // MARK: - Grammar Categories
    static func grammarCategoryName(_ category: String) -> String {
        switch category {
        case "particle":
            return lang == .turkish ? "Edatlar" : "Particles"
        case "verb":
            return lang == .turkish ? "Fiiller" : "Verbs"
        case "adjective":
            return lang == .turkish ? "Sıfatlar" : "Adjectives"
        case "conjunction":
            return lang == .turkish ? "Bağlaçlar" : "Conjunctions"
        case "expression":
            return lang == .turkish ? "İfadeler" : "Expressions"
        default:
            return category
        }
    }

    // MARK: - Language Settings
    static var languageSettingsTitle: String { lang == .turkish ? "Uygulama Dili" : "App Language" }
    static var languageSettingsSubtitle: String {
        lang == .turkish ? "Arayüz dilini değiştir" : "Change interface language"
    }

    // MARK: - Notifications
    static var notificationsTitle: String { lang == .turkish ? "Bildirimler" : "Notifications" }
    static var dailyReminderToggle: String { lang == .turkish ? "Günlük Hatırlatıcı" : "Daily Reminder" }
    static var reminderTimeLabel: String { lang == .turkish ? "Hatırlatma Saati" : "Reminder Time" }

    // MARK: - Paywall / Pro
    static var proName: String { "Kaimon Pro" }
    static var paywallHeadline: String { lang == .turkish ? "Japoncaya\ntam erişim." : "Full access\nto Japanese." }
    static var paywallBenefitContent: String { lang == .turkish ? "Tüm N5 kanji, kelime ve gramer bölümleri" : "All N5 kanji, vocabulary and grammar parts" }
    static var paywallBenefitAI: String { lang == .turkish ? "Sınırsız AI sohbet partneri" : "Unlimited AI chat partner" }
    static var paywallBenefitExams: String { lang == .turkish ? "Sınırsız JLPT deneme sınavı" : "Unlimited JLPT practice exams" }
    static var paywallBenefitNoAds: String { lang == .turkish ? "Reklamsız, kesintisiz çalışma" : "Ad-free, uninterrupted study" }
    static var proUnlockHint: String { lang == .turkish ? "Pro ile aç" : "Unlock with Pro" }
    /// Kalan AI mesaj hakkı. Sunucu günlük sınırı bildirdiyse "3/5" biçiminde gösterilir.
    static func aiQuotaRemaining(_ count: Int, of limit: Int? = nil) -> String {
        if let limit {
            return lang == .turkish ? "Bugün \(count)/\(limit) ücretsiz mesaj hakkın kaldı" : "\(count) of \(limit) free messages left today"
        }
        return lang == .turkish ? "Bugün \(count) ücretsiz mesaj hakkın kaldı" : "\(count) free messages left today"
    }
    static var aiQuotaExhausted: String {
        lang == .turkish ? "Günlük ücretsiz mesaj hakkın bitti. Sınırsız sohbet için Pro'ya geç." : "You've used today's free messages. Go Pro for unlimited chat."
    }
    static var planYearly: String { lang == .turkish ? "Yıllık" : "Yearly" }
    static var planMonthly: String { lang == .turkish ? "Aylık" : "Monthly" }
    static var planBestValue: String { lang == .turkish ? "EN AVANTAJLI" : "BEST VALUE" }
    static var planPerYear: String { lang == .turkish ? "/ yıl" : "/ year" }
    static var planPerMonth: String { lang == .turkish ? "/ ay" : "/ month" }
    static func planPerMonthEquivalent(_ price: String) -> String {
        lang == .turkish ? "ayda \(price)" : "\(price) per month"
    }
    static var startTrial: String { lang == .turkish ? "7 GÜN ÜCRETSİZ BAŞLAT" : "START 7-DAY FREE TRIAL" }
    static var subscribeButton: String { lang == .turkish ? "PRO'YA GEÇ" : "GO PRO" }
    static var restorePurchases: String { lang == .turkish ? "Satın Alımları Geri Yükle" : "Restore Purchases" }
    static var termsOfUse: String { lang == .turkish ? "Kullanım Koşulları" : "Terms of Use" }
    static var privacyPolicy: String { lang == .turkish ? "Gizlilik Politikası" : "Privacy Policy" }
    static var productsUnavailable: String { lang == .turkish ? "Planlar şu an yüklenemedi." : "Plans couldn't be loaded right now." }
    // MARK: Satın alma doğrulaması / StoreKit hataları
    static var purchaseVerifying: String {
        lang == .turkish ? "Satın alman hesabına bağlanıyor…" : "Linking your purchase to your account…"
    }
    static var purchaseVerified: String {
        lang == .turkish ? "Pro hesabına bağlandı." : "Pro is linked to your account."
    }
    static var purchaseOtherAccount: String {
        lang == .turkish
            ? "Bu Apple Kimliğindeki abonelik başka bir Kaimon hesabına bağlı. Pro'yu kullanmak için o hesapla giriş yap."
            : "The subscription on this Apple Account is linked to another Kaimon account. Sign in with that account to use Pro."
    }
    static var purchaseRequiresAccount: String {
        lang == .turkish ? "Satın almak için önce giriş yap." : "Sign in first to make a purchase."
    }
    static var paywallSignInButton: String {
        lang == .turkish ? "GİRİŞ YAP VE DEVAM ET" : "SIGN IN TO CONTINUE"
    }
    static var paywallSignInNote: String {
        lang == .turkish
            ? "Pro, Kaimon hesabına bağlanır ve giriş yaptığın her cihazda açılır. Satın almak için önce giriş yap."
            : "Pro is linked to your Kaimon account and works on every device you sign in to. Sign in to purchase."
    }
    static var purchaseVerifyFailed: String {
        lang == .turkish
            ? "Satın alman hesabına bağlanamadı. Pro özelliklerin açık; AI hakların için bağlantını kontrol edip tekrar dene."
            : "Couldn't link your purchase to your account. Pro features are on; check your connection and try again for AI limits."
    }
    static var storePurchaseFailed: String {
        lang == .turkish ? "Satın alma tamamlanamadı. Ücret alınmadı; tekrar deneyebilirsin." : "The purchase didn't go through. You weren't charged; you can try again."
    }
    static var storeRestoreFailed: String {
        lang == .turkish ? "Satın almalar geri yüklenemedi. Bağlantını kontrol edip tekrar dene." : "Couldn't restore purchases. Check your connection and try again."
    }
    static var retry: String { lang == .turkish ? "Tekrar Dene" : "Try Again" }
    static var purchasePending: String { lang == .turkish ? "Satın alma onay bekliyor." : "Purchase is awaiting approval." }
    static var proActiveTitle: String { lang == .turkish ? "Pro aktif" : "Pro is active" }
    static var proActiveSubtitle: String { lang == .turkish ? "Tüm içeriğe erişimin var. Teşekkürler!" : "You have access to everything. Thank you!" }
    static var manageSubscription: String { lang == .turkish ? "Aboneliği Yönet" : "Manage Subscription" }
    static func renewsOn(_ date: String) -> String {
        lang == .turkish ? "Yenilenme/bitiş: \(date)" : "Renews/ends: \(date)"
    }
    static func paywallFinePrint(trial: Bool) -> String {
        if lang == .turkish {
            return (trial ? "Ücretsiz deneme bitince seçtiğin plan otomatik başlar. " : "")
                + "Abonelik, dönem bitiminden en az 24 saat önce iptal edilmezse otomatik yenilenir. Ödeme Apple Kimliği hesabından alınır; iptal için Ayarlar > Apple Kimliği > Abonelikler."
        }
        return (trial ? "Your plan starts automatically when the free trial ends. " : "")
            + "Subscriptions renew automatically unless cancelled at least 24 hours before the period ends. Payment is charged to your Apple ID; manage in Settings > Apple ID > Subscriptions."
    }

    // MARK: - Veritabanı kurtarma
    static var storeRecoveryTitle: String {
        lang == .turkish ? "İlerleme kaydı açılamadı" : "Couldn't open your progress"
    }
    static var storeRecoveryResetMessage: String {
        lang == .turkish
            ? "Bu cihazdaki ilerleme kaydın okunamadı. Uygulamanın çalışmaya devam etmesi için yeni bir kayıt başlatıldı. Eski kayıt silinmedi, cihazda yedeklendi."
            : "Your progress on this device couldn't be read. A new record was started so the app can keep working. The old record wasn't deleted; it was backed up on this device."
    }
    static var storeRecoveryInMemoryMessage: String {
        lang == .turkish
            ? "İlerleme kaydı şu anda cihaza yazılamıyor. Uygulamayı kullanabilirsin ama bu oturumdaki ilerleme kaydedilmeyecek. Cihazda boş alan olduğundan emin olup uygulamayı yeniden başlat."
            : "Progress can't be saved to this device right now. You can keep using the app, but progress from this session won't be saved. Make sure the device has free space, then restart the app."
    }
    static var ok: String { lang == .turkish ? "Tamam" : "OK" }

    // MARK: - AI sohbet hataları
    static var aiErrorQuotaExceeded: String {
        lang == .turkish
            ? "Bugünkü AI mesaj hakkın doldu. Yarın tekrar deneyebilir ya da Pro'ya geçebilirsin."
            : "You've used today's AI messages. Try again tomorrow or upgrade to Pro."
    }
    static var aiErrorUnavailable: String {
        lang == .turkish
            ? "AI şu anda yanıt veremiyor. İnternet bağlantını kontrol edip birkaç saniye sonra tekrar dene."
            : "The AI can't respond right now. Check your connection and try again in a few seconds."
    }
    static var aiErrorNotAuthorized: String {
        lang == .turkish
            ? "Uygulama doğrulanamadı. Uygulamayı kapatıp açmayı dene; sorun sürerse güncellemeyi kontrol et."
            : "The app couldn't be verified. Try restarting it; if the problem persists, check for an update."
    }
    static var aiErrorUnexpected: String {
        lang == .turkish ? "Beklenmeyen bir hata oluştu. Lütfen tekrar dene." : "Something went wrong. Please try again."
    }

    // MARK: - Açılış
    static var appName: String { "Kaimon" }
    static var launchPreparing: String { lang == .turkish ? "Hazırlanıyor…" : "Getting ready…" }

    // MARK: - Hesap kapısı
    static var accountRequiredTitle: String {
        lang == .turkish ? "Çalışmak için giriş yap" : "Sign in to start studying"
    }
    static var accountRequiredMessage: String {
        lang == .turkish
            ? "Uygulamada göz atmak serbest. Çalışmaya başlamak, ilerlemeni kaydetmek ve AI ile pratik yapmak için bir hesap gerekiyor."
            : "You can browse the app freely. To start studying, save your progress and practice with AI, you need an account."
    }
    static var accountRequiredButton: String {
        lang == .turkish ? "Giriş yap veya hesap aç" : "Sign in or create an account"
    }

    // MARK: - Bulut eşitleme
    static var syncTitle: String { lang == .turkish ? "Bulut eşitleme" : "Cloud sync" }
    static var syncNotYet: String { lang == .turkish ? "Henüz eşitlenmedi" : "Not synced yet" }
    static var syncInProgress: String { lang == .turkish ? "Eşitleniyor…" : "Syncing…" }
    static func syncUpToDate(_ date: Date) -> String {
        lang == .turkish ? "Eşitlendi · \(relativeTime(date))" : "Synced · \(relativeTime(date))"
    }
    static var syncWaiting: String {
        lang == .turkish
            ? "Bağlantı bekleniyor. Değişikliklerin bu cihazda saklanıyor, bağlantı gelince gönderilecek."
            : "Waiting for a connection. Your changes are kept on this device and will be sent when you're back online."
    }
    static var syncFailed: String {
        lang == .turkish
            ? "Eşitleme başarısız oldu. İlerlemen bu cihazda güvende."
            : "Sync failed. Your progress is safe on this device."
    }
    static func syncLastAt(_ date: Date) -> String {
        lang == .turkish ? "Son eşitleme: \(relativeTime(date))" : "Last synced: \(relativeTime(date))"
    }
    static var syncRetry: String { lang == .turkish ? "Tekrar dene" : "Try again" }

    /// "2 dk. önce" / "2 min. ago" gibi göreli zaman.
    private static func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: lang == .turkish ? "tr_TR" : "en_US")
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named // "şimdi", "dün"
        return formatter.localizedString(for: date, relativeTo: .now)
    }

    // MARK: - Çıkış onayı
    static var signOutConfirmTitle: String { lang == .turkish ? "Çıkış yapılsın mı?" : "Sign out?" }
    static var signOutConfirmMessage: String {
        lang == .turkish
            ? "İlerlemen bu hesapta kalır; bu cihazda tekrar giriş yaptığında geri gelir. Çıkış yaptıktan sonra uygulamada gezinebilirsin, çalışmak için yeniden giriş yapman gerekir."
            : "Your progress stays with this account and comes back when you sign in again on this device. After signing out you can still browse the app, but you'll need to sign in again to study."
    }
    static var cancel: String { lang == .turkish ? "Vazgeç" : "Cancel" }
}

