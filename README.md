# Issız Ada: Hayatta Kal

Gemisi batan bir kazazedenin korsanlarla dolu adada hayatta kalma oyunu. Android uygulaması Flutter ile,
oyunun kendisi `assets/oyun/index.html` dosyasında. Derleme, okul uygulamasındaki gibi GitHub'da otomatik yapılır.

## Klasörler

| Dosya | Ne işe yarar |
|---|---|
| `assets/oyun/index.html` | Oyunun tamamı. Oyunu değiştirmek için sadece bu dosyayı güncellemek yeterli. |
| `lib/main.dart` | Oyunu telefonda açan kabuk: kayıtlar, ödüllü reklam, geri tuşu. |
| `ci/android_ayarla.py` | Derleme sırasında Android ayarlarını yapar (ad, AdMob, API 36, imza). |
| `.github/workflows/derle.yml` | GitHub'da APK + Play Store AAB dosyasını üretir. |
| `docs/gizlilik.html` | Play Store'un istediği gizlilik politikası sayfası. |

## 1. GitHub'a yükle

1. GitHub'da **issiz-ada** adında yeni bir depo aç (Public).
2. Bu klasördeki her şeyi (gizli `.github` klasörü dahil) depoya yükle.
3. **Actions** sekmesinde "Oyunu Derle" kendiliğinden çalışır. Bitince en alttaki dosyayı indir:
   - `issiz-ada-telefona-kur.apk` → telefona kurup dene (Google'ın test reklamlarıyla).
   - `issiz-ada-play-store.aab` → Play Console'a yüklenecek dosya.

## 2. Gizli ayarlar (Settings → Secrets and variables → Actions)

| Ad | Ne yazılacak |
|---|---|
| `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` | Okul uygulamasında kullandığın imza anahtarının **aynısı** olabilir. |
| `ADMOB_APP_ID` | AdMob'daki uygulama kimliği (`ca-app-pub-...~...`, içinde **~** var). |
| `ADMOB_ODULLU_ID` | AdMob'daki ödüllü reklam birimi kimliği (`ca-app-pub-.../...`, içinde **/** var). |

AdMob kimlikleri eklenmezse oyun Google'ın **test reklamlarını** gösterir. Bu deneme için doğrudur ama para kazandırmaz.
Kendi reklamına tıklamak AdMob hesabının kapatılmasına yol açar, denemeleri test reklamlarıyla yap.

## 3. Gizlilik sayfası

Settings → Pages → Branch: `main`, klasör: `/docs` → Save.
Adres: `https://zifona.github.io/issiz-ada/gizlilik.html`

## 4. Play Console

- Uygulama türü **Oyun**, **Ücretsiz**, **Reklam içerir: Evet**.
- Hedef kitle: **13 yaş ve üzeri**.
- Veri güvenliği: "Cihaz veya diğer kimlikler" (reklam kimliği) **toplanıyor**, **reklam** amacıyla Google'la **paylaşılıyor**. Başka veri yok.
- İçerik derecelendirme anketinde şiddet: "çizgi film / fantastik, kan yok".
- Yeni uygulamada "Üretim" kilitliyse önce 12 kişilik, 14 günlük **kapalı test** gerekir.
