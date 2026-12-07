# AI sohbet sunucusu: kurulum adımları

Plan madde 2 ile Gemini anahtarı uygulamadan çıkarıldı. iOS uygulaması artık Firebase Cloud Functions'taki `chat` fonksiyonuna istek atıyor (`functions/src/index.ts`). Anahtar, sistem talimatı ve günlük kota sunucuda.

Kod hazır. Aşağıdaki adımlar Firebase/Google Cloud konsolunda **elle** yapılmalı. Bunlar yapılana kadar AI sohbeti "Beklenmeyen bir hata oluştu" mesajı gösterir (fonksiyon yayında değil).

## 1. Firebase projesini Blaze planına geçir

Cloud Functions ve Secret Manager yalnızca Blaze (kullandıkça öde) planında çalışır. Konsol → Proje ayarları → Kullanım ve faturalandırma.

Öneri: Google Cloud Billing'de düşük bir **bütçe uyarısı** (ör. 5 $) kur. Fonksiyon `maxInstances: 10` ile sınırlı ama uyarı yine de olsun.

## 2. Firebase CLI

```bash
npm i -g firebase-tools
```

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
2. Yeni anahtarı sunucuya gizli değer olarak kaydet (komut anahtarı sorar, terminal geçmişine düşmez):
   ```bash
   firebase functions:secrets:set GEMINI_API_KEY
   ```
3. Fonksiyon yayına alınıp çalıştığı görüldükten sonra **eski anahtarı sil/iptal et**.
4. Eski `Secrets.swift` yerelde `.local/Secrets.swift.old` olarak duruyor (gitignore'da). Eski anahtar iptal edilince bu dosyayı sil.

## 4. App Check

Fonksiyon `enforceAppCheck: true` ve `consumeAppCheckToken: true` ile çalışır: geçerli App Check jetonu olmayan istekler reddedilir.

### Geliştirme (simülatör ve Debug derlemeleri)

Debug derlemelerde `AppCheckDebugProvider` kullanılıyor (`Services/AppCheckProviderFactory.swift`).

1. Uygulamayı Xcode'dan çalıştır. Konsolda şu satır görünür:
   `[AppCheckCore][I-GAC004001] App Check debug token: '<jeton>'`
2. Firebase konsolu → App Check → Uygulamalar → iOS uygulaması → ⋮ → **Hata ayıklama jetonlarını yönet** → jetonu ekle.
3. Jeton simülatörün uygulama verisine bağlıdır; uygulama silinirse yenisi üretilir. Sabit jeton için şemada (Edit Scheme → Run → Arguments → Environment) `FIRAAppCheckDebugToken` değişkenine konsolda tanımladığın jetonu yazabilirsin. Bu jeton gizlidir, commit edilmez.

### Yayın (TestFlight ve App Store)

Release derlemeler **App Attest** kullanır.

- App Attest için **ücretli Apple Developer hesabı** gerekiyor. Proje şu an Personal Team ile imzalanıyor, bu yüzden App Attest yeteneği (capability) henüz eklenmedi.
- Ücretli hesaba geçince:
  1. Xcode → Signing & Capabilities → **App Attest** ekle. Entitlement'ta ortam `production` olmalı.
  2. Firebase konsolu → App Check → iOS uygulaması → **App Attest** sağlayıcısını kaydet (Team ID gerekli).
- Bu yapılmadan TestFlight derlemesinde AI sohbeti çalışmaz.

## 5. Firestore kuralları

Fonksiyon iki koleksiyon kullanır. İkisi de Admin SDK ile yazılır, istemciden **hiç erişilmemeli**:

| Koleksiyon | İçerik | Yazan |
|---|---|---|
| `aiUsage/{uid}` | `{ day: "YYYY-MM-DD" (UTC), count }` | `chat` fonksiyonu |
| `entitlements/{uid}` | `{ isPro: bool, expiresAt?: Timestamp }` | Şimdilik elle; madde 9'da satın alma doğrulaması |

Firestore kuralları bu repoda tutulmuyor (`firebase.json`'da bilerek yok, konsoldaki kurallar ezilmesin diye). Konsoldaki kurallarda bu iki koleksiyon için `allow` olmadığından emin ol. Kurallar eşleşmeyen yolu reddettiği için ek bir şey yazmak gerekmez. Açık olsun diye şu blok eklenebilir:

```
match /aiUsage/{uid} { allow read, write: if false; }
match /entitlements/{uid} { allow read, write: if false; }
```

Admin SDK kuralları atladığı için fonksiyon etkilenmez.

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

## 8. Kontrol listesi

- [ ] Blaze planı ve bütçe uyarısı
- [ ] `GEMINI_API_KEY` gizli değeri (yeni anahtar)
- [ ] `firebase deploy --only functions` başarılı
- [ ] Debug jetonu konsolda kayıtlı, simülatörde sohbet yanıt veriyor
- [ ] Eski Gemini anahtarı iptal edildi, `.local/Secrets.swift.old` silindi
- [ ] Firestore kurallarında `aiUsage` ve `entitlements` istemciye kapalı
- [ ] (Ücretli hesaptan sonra) App Attest yeteneği ve konsol kaydı
