# Kaimon (nihongo_app) — Claude Çalışma Kuralları

Bu depo iki platformu içerir: iOS (`Nihongo_app/`) ve Android (`Nihongo_android/`). Bu dosya her oturumda yüklenen kısa kural setidir. Ayrıntılı mimari ve faz protokolü için: [.agents/rules/architecture_protocol.md](.agents/rules/architecture_protocol.md). Git akışının tam metni için: [.agents/rules/git_workflow.md](.agents/rules/git_workflow.md). İki dosya çelişirse bu dosyadaki kural geçerlidir.

## 0. Güncel Odak: Yalnızca iOS

- Hedef, iOS uygulamasını App Store'da yayınlamak. Yol haritası ve öncelik sırası: [docs/plan-2026-12.md](docs/plan-2026-12.md). İnceleme notları: [docs/review-2026-12-07.md](docs/review-2026-12-07.md).
- **Android (`Nihongo_android/`) şimdilik kapsam dışı.** Kullanıcı açıkça istemedikçe Android dosyalarını değiştirme, Android derlemesi veya testi çalıştırma, iOS'taki bir değişikliği Android'e taşımaya çalışma.
- Android ileride geri gelecek. Bu yüzden:
  - `Nihongo_app/Nihongo_app/Resources/` altındaki dosyaların adını, yerini ve JSON şemasını değiştirme. Android bu klasörü doğrudan kullanıyor. Şema değişikliği gerekirse önce sor.
  - Sunucu uç noktaları ve Firestore veri yapısı platformdan bağımsız tasarlanır (iOS'a özgü alan adı veya format kullanılmaz).
- Bu bölüm kaldırılana kadar aşağıdaki Android kuralları (bölüm 7) yalnızca Android'e dönüldüğünde geçerlidir.

## 1. Genel

- Yanıtlar Türkçe olsun. Kod yorumları, `///` doc-comment'ları ve bölüm ayraçları Türkçe kalsın.
- Kullanıcıya görünen tüm metinler (TR/EN) `L10n.swift` içinde tanımlanır. Arayüze sabit string yazılmaz.
- Kullanıcının adını, e-postasını veya kişisel bilgisini dış servislere gönderme.
- Gizli anahtarları (`Secrets.swift`, `GoogleService-Info.plist`) loglama ve commit etme.

## 2. Büyük Dosyalar ve Ortak Veri

- Tek doğruluk kaynağı: `Nihongo_app/Nihongo_app/Resources/` (JLPT JSON dosyaları ve `Resources/Audio/`).
- `Resources/*.json` ve `Resources/Audio/*` dosyalarının tamamını bağlama okuma. Şema incelemesi için en fazla ilk 30 satır.

## 3. Mimari Sınırlar (iOS)

- `Models/` içinde `SwiftUI` veya `UIKit` import edilmez.
- View'lar HTTP çağrısı, Firestore, veritabanı yazımı (`ModelContext.insert/save`) veya SRS hesabı yapmaz. Bunlar ViewModel veya Service katmanında olur.
- JSON yükleme ve parçalama `ContentStore` üzerinden yapılır. Seviye ve bölüm kilitleri `LevelProgressionService`, Pro kotaları `FeatureGate` üzerinden yönetilir.
- Sekme çubuğunun görünürlüğü şu an `TabBarManager` ile yönetiliyor. Plan madde 5'te sistem `TabView` + `.toolbar(.hidden, for: .tabBar)` yapısına geçilecek. O iş bittikten sonra `TabBarManager` kullanılmaz.

## 4. Kodlama Standartları (iOS)

- Tipler ve dosyalar `PascalCase`; üyeler `camelCase`. Boolean'lar `is`, `has`, `can`, `needs` ile başlar.
- `ObservableObject`, `@Published`, `@StateObject` kullanılmaz. `@Observable final class` ve servisler için `@Observable @MainActor final class` + `static let shared` + `private init()` kalıbı kullanılır.
- UI renkleri yalnızca `Theme` üzerinden gelir (`Theme.paper`, `Theme.ink`, `Theme.secondaryInk`, `Theme.accent` ve ileride eklenecek tema renkleri). `Color.blue`, `Color.red` gibi sabit renkler yasak.
- Ana thread'de disk I/O, JSON parse veya tokenizasyon yapılmaz. Ağır işler Swift `Task` veya bir `actor` ile arka planda çalışır.
- `print()` yerine `os.Logger` kullanılır. Kişisel veri ve anahtar loglanmaz.

## 5. Özellik Geliştirme Akışı (4 Faz)

Yeni özellik veya tam UI işinde doğrulanmamış kod yazmadan önce fazları sırayla uygula. Her fazın sonunda dur ve onay bekle.

1. **Veri & Kontrat:** Modeller, SwiftData varlıkları (`VersionedSchema` ile), `QuizItem`/`FlashcardItem` kontratları, dosya yol haritası. UI kodu, stil, ağ veya ödeme çağrısı yok.
2. **UI:** Veri almayan, değer ve closure ile çalışan sunum bileşenleri. Yalnızca Faz 1 kontratları kullanılır.
3. **Entegrasyon:** ViewModel, Service ve kalıcılık bağlantısı. Faz 2 hiyerarşisi ve tema bozulmaz.
4. **Güvenlik & QA:** `Task` iptali ve `[weak self]`, AIService'te offline/429/503, satın alma geri yükleme, anonimden UID'ye veritabanı geçişi, Dynamic Type ve VoiceOver kontrolü.
   - Doğrulama (depo kökünden):
     ```bash
     xcodebuild -project Nihongo_app.xcodeproj -scheme Nihongo_app -destination 'generic/platform=iOS Simulator' build
     ```
   - Test hedefi eklendikten sonra testler de geçmeli (plan madde 17).
   - Arayüz değişikliklerinde uygulama simülatörde açılıp ilgili ekran görülerek kontrol edilir.

Altyapı, veri veya motor odaklı küçük işlerde ilgili faz kapsamı tamamlanır, doğrulanır ve özet sunulur.

## 6. Git Akışı

1. Her yeni özellik veya önemli değişiklik için `main`'den dal açılır: `feature/<ad>`.
2. Değişiklikler mantıksal parçalar halinde commit edilir ve dala push edilir. İş sonuna bırakılmaz.
3. Dal, derleme ve testler geçtikten sonra `main`'e merge edilir. **Merge yalnızca kullanıcının açık onayıyla yapılır** ("Onaylandı", "Devam et" veya "Proceed"). Bu kural git dosyasındaki otomatik merge maddesinin yerine geçer.
4. Her faz veya merge kontrol noktasında şunları özetle: tamamlanan faz, değiştirilen/oluşturulan dosyalar, mimari kararlar, doğrulama sonuçları, sonraki adım.

## 7. Android Kuralları (şu an askıda)

Bölüm 0 kaldırıldığında veya kullanıcı Android işi istediğinde geçerlidir.

- Metinler `L10n.kt` içinde. Gizli anahtarlar `local.properties` → `BuildConfig` ile gelir, commit edilmez.
- Android, `Resources/` klasörünü Gradle `sourceSets` ile kullanır. Kopya commit edilmez.
- `data/model/` ve `domain/engine/` içinde `androidx.compose.*` veya `android.view.*` import edilmez. `@Composable` fonksiyonlar ağ, Firestore, DAO yazımı veya SRS hesabı yapmaz.
- `@HiltViewModel` içinde immutable `StateFlow<UiState>`. Servisler `@Singleton` ile Hilt üzerinden enjekte edilir. Renkler `KaimonTheme` üzerinden gelir.
- QA: `viewModelScope`, `DisposableEffect` temizliği, `collectAsStateWithLifecycle`. Ağır işler `Dispatchers.IO` / `Dispatchers.Default`.
- Doğrulama (`Nihongo_android/` içinde): `./gradlew assembleDebug` ve `./gradlew testDebugUnitTest` hatasız ve yeşil olmalı.
- Bilinen kritik sorun: Room `fallbackToDestructiveMigration()` ile kurulu. Android'e dönüldüğünde ilk iş bu olmalı (bkz. inceleme notları 1.4).

## 8. Onay Kapıları

- Kullanıcı bir fazın ya da merge'in onayını vermeden bir sonraki faza veya `main`'e geçme.
- Yıkıcı veya geri alınamaz işlemler (dal silme, force push, veri silme) için önce sor.
