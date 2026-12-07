# AI sohbet sunucusu: kurulum adımları

Plan madde 2 ile Gemini anahtarı uygulamadan çıkarıldı. iOS uygulaması artık Firebase Cloud Functions'taki `chat` fonksiyonuna istek atıyor (`functions/src/index.ts`). Anahtar, sistem talimatı ve günlük kota sunucuda.

Aşağıdaki adımlar Firebase/Google Cloud konsolunda **elle** yapılır. Yeni bir projede bu adımlar bitmeden AI sohbeti hata mesajı gösterir. Mevcut projedeki durum için en alttaki kontrol listesine bakın.

## 1. Firebase projesini Blaze planına geçir

Cloud Functions ve Secret Manager yalnızca Blaze (kullandıkça öde) planında çalışır. Konsol → Proje ayarları → Kullanım ve faturalandırma.

Öneri: Google Cloud Billing'de düşük bir **bütçe uyarısı** (ör. 5 $) kur. Fonksiyon `maxInstances: 10` ile sınırlı ama uyarı yine de olsun.

## 2. Firebase CLI

```bash
npm i -g firebase-tools
```

`EACCES` hatası alınırsa npm'in global klasörünü ev dizinine al, sonra komutu tekrarla:

```bash
npm config set prefix ~/.npm-global
```

`~/.npm-global/bin` klasörü `PATH`'e eklenmeli (ör. `~/.zshrc` içinde `export PATH="$HOME/.npm-global/bin:$PATH"`).

Bütün `firebase` komutları **depo kökünde** çalıştırılır (`firebase.json` ve `.firebaserc` orada).

```bash
firebase login
```

Depo kökünde:

```bash
firebase use --add
```

Bu komut `.firebaserc` dosyasını oluşturur. Dosya `.gitignore`'da, commit edilmez.

## 3. Yeni Gemini anahtarı ve eski anahtarın iptali

Eski anahtar uygulama paketine gömülü olarak dağıtıldığı için ele geçmiş sayılmalı.

1. Google AI Studio veya Google Cloud Console → API anahtarları → **yeni anahtar** oluştur.
   - Anahtarın bağlı olduğu projede AI Studio faturalandırması yoksa ve ücretsiz katman o projede kullanılamıyorsa Gemini **402** döner (sohbette "AI şu an yanıt veremiyor"). Geliştirme için AI Studio'nun "Default Gemini Project"indeki ücretsiz anahtar yeterli.
   - Ücretsiz katmanda Google gönderilen içeriği ürünlerini geliştirmek için kullanabilir ve istek sınırları düşüktür. **Yayından önce** anahtarın projesinde faturalandırma açılıp ücretli katmana geçilmeli, gizlilik politikası buna göre yazılmalı.
2. Yeni anahtarı sunucuya gizli değer olarak kaydet (komut anahtarı sorar, terminal geçmişine düşmez):
   ```bash
   firebase functions:secrets:set GEMINI_API_KEY
   ```
3. Fonksiyon yayına alınıp çalıştığı görüldükten sonra **eski anahtarı sil/iptal et**.
4. Eski `Secrets.swift` yerelde `.local/Secrets.swift.old` olarak duruyor (gitignore'da). Eski anahtar iptal edilince bu dosyayı sil.

## 4. App Check

Fonksiyon `enforceAppCheck: true` ve `consumeAppCheckToken: true` ile çalışır: geçerli App Check jetonu olmayan istekler reddedilir.

### Hizmet hesabına doğrulama rolü

`consumeAppCheckToken` jetonu tek kullanımlık yapmak için App Check API'sini çağırır. Bunun için fonksiyonun çalıştığı hizmet hesabına rol verilmeli:

- Google Cloud Console → IAM → `PROJE_NUMARASI-compute@developer.gserviceaccount.com` → **Firebase App Check Token Verifier** rolü.
- Rol yoksa fonksiyon loglarında `firebaseappcheck.appCheckTokens.verify denied` görünür, uygulamada "uygulama doğrulanamadı" hatası çıkar.

### Geliştirme (simülatör ve Debug derlemeleri)

Debug derlemelerde `AppCheckDebugProvider` kullanılıyor (`Services/AppCheckProviderFactory.swift`).

1. Önce Firebase konsolu → App Check → Uygulamalar → iOS uygulamasında bir sağlayıcı (**App Attest**) kaydet. "Hata ayıklama jetonlarını yönet" menüsü ancak bir sağlayıcı kayıtlıyken görünür. Kayıt için ücretli hesap gerekmez; ücretli hesap yalnızca uygulamada App Attest yeteneğini açmak için gerekir.
2. Uygulamayı Xcode'dan çalıştır ve AI sohbetinden bir mesaj gönder. Jeton konsola bazen yalnızca ilk App Check isteğinde yazılır:
   `[AppCheckCore][I-GAC004001] App Check debug token: '<jeton>'`
3. Konsol → App Check → iOS uygulaması → ⋮ → **Hata ayıklama jetonlarını yönet** → jetonu ekle.
3. Jeton simülatörün uygulama verisine bağlıdır; uygulama silinirse yenisi üretilir. Sabit jeton için şemada (Edit Scheme → Run → Arguments → Environment) `FIRAAppCheckDebugToken` değişkenine konsolda tanımladığın jetonu yazabilirsin. Bu jeton gizlidir, commit edilmez.

### Yayın (TestFlight ve App Store)

Release derlemeler **App Attest** kullanır.

- App Attest için **ücretli Apple Developer hesabı** gerekiyor. Proje şu an Personal Team ile imzalanıyor, bu yüzden App Attest yeteneği (capability) henüz eklenmedi.
- App Attest sağlayıcısı konsolda kayıtlı (yukarıdaki adım 1). Ücretli hesaba geçince:
  1. Xcode → Signing & Capabilities → **App Attest** ekle. Entitlement'ta ortam `production` olmalı.
  2. Konsoldaki App Attest kaydında Team ID'nin ücretli hesabınkiyle aynı olduğunu kontrol et.
- Bu yapılmadan TestFlight derlemesinde AI sohbeti çalışmaz.

## 5. Firestore kuralları

Fonksiyon iki koleksiyon kullanır. İkisi de Admin SDK ile yazılır, istemciden **hiç erişilmemeli**:

| Koleksiyon | İçerik | Yazan |
|---|---|---|
| `aiUsage/{uid}` | `{ day: "YYYY-MM-DD" (UTC), count }` | `chat` fonksiyonu |
| `entitlements/{uid}` | `{ isPro: bool, expiresAt?: Timestamp }` | Şimdilik elle; madde 9'da satın alma doğrulaması |

Kurallar repoda `firestore.rules` dosyasında tutulur ve `firebase.json`'a bağlıdır. Konsolda elle değiştirme; dosyayı düzenleyip yayınla:

```bash
firebase deploy --only firestore:rules
```

- `users/{uid}`: yalnızca sahibi okur/yazar.
- `aiUsage` ve `entitlements`: istemciye tamamen kapalı. Admin SDK kuralları atladığı için fonksiyon etkilenmez.

`firebase deploy` komutunu `--only` olmadan çalıştırmak kuralları da yayınlar. Konsolda dosyada olmayan bir değişiklik yapılırsa ezilir.

## 6. Test ve yayın

```bash
npm --prefix functions ci
```

```bash
npm --prefix functions test
```

```bash
firebase deploy --only functions
```

`firebase.json`'daki predeploy adımı testleri de çalıştırır; testler geçmezse yayın durur.

## 7. Kota ve Pro

- Ücretsiz: günde 3 mesaj, Pro: günde 100 mesaj (`functions/src/quota.ts` → `DAILY_LIMITS`). Gün UTC'ye göre döner.
- Gemini yanıt veremezse o mesaj kotadan düşülmez.
- Pro bilgisi yalnızca `entitlements/{uid}` belgesinden okunur. Madde 9 (satın alma doğrulaması) bitene kadar StoreKit'ten Pro alan kullanıcı sunucuda ücretsiz kota alır. Test için konsoldan bir kullanıcıya elle belge ekle: `isPro: true`, istersen `expiresAt`.

## 8. Xcode

Depo **kökündeki** `Nihongo_app.xcodeproj` açılmalı. `Nihongo_app/Nihongo_app.xcodeproj` eski bir kopya: FirebaseAppCheck ve FirebaseFunctions paketlerini içermez, "Unable to resolve module dependency" hatası verir. Plan madde 18'de silinecek.

## 9. Kontrol listesi

Durum 2026-12-07 itibarıyla (proje `nihongo-app-1d67d`):

- [x] Blaze planı ve bütçe uyarısı
- [x] `GEMINI_API_KEY` gizli değeri (Default Gemini Project'teki ücretsiz anahtar)
- [x] Hizmet hesabına "Firebase App Check Token Verifier" rolü
- [x] `firebase deploy --only functions` başarılı
- [x] App Attest sağlayıcısı konsolda kayıtlı, simülatör debug jetonu eklendi
- [x] Uçtan uca test: yanıt geliyor, ücretsiz kota 3'te kesiliyor, `entitlements/{uid}` ile Pro kotası çalışıyor
- [x] Firestore kuralları: `aiUsage` ve `entitlements` istemciye kapalı
- [ ] `firestore.rules` dosyasının konsoldakiyle aynı olduğu `firebase deploy --only firestore:rules` ile doğrulandı
- [ ] Eski Gemini anahtarı iptal edildi, `.local/Secrets.swift.old` silindi
- [ ] (Yayından önce) Gemini anahtarı ücretli katmana geçti
- [ ] (Ücretli hesaptan sonra) App Attest yeteneği uygulamaya eklendi
