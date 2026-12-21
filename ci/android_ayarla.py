"""`flutter create` sonrası Android ayarlarını düzenler (GitHub'da otomatik çalışır).

- Uygulama adı, internet izni ve AdMob uygulama kimliği (AndroidManifest.xml)
- En düşük Android sürümü (minSdk 23) ve Google Play'in istediği hedef sürüm (API 36)
- Play Store için imza ayarı (KEYSTORE_PATH ortam değişkeni varsa)
"""
import os
import re
import sys
from pathlib import Path

UYGULAMA_ADI = "Issız Ada"
MIN_SDK = 23
HEDEF_SDK = 36  # Google Play: yeni uygulamalar ve güncellemeler Android 16 (API 36) hedeflemeli

# Google'ın herkese açık TEST uygulama kimliği. Gerçeği GitHub Secrets'tan gelir.
TEST_ADMOB_UYGULAMA_ID = "ca-app-pub-3940256099942544~3347511713"
admob_id = os.environ.get("ADMOB_APP_ID", "").strip() or TEST_ADMOB_UYGULAMA_ID
if admob_id == TEST_ADMOB_UYGULAMA_ID:
    print("::warning::ADMOB_APP_ID yok. Test reklamları gösterilecek (Play Store'a yüklemeden önce gerçeğini ekleyin).")

# ---------------- AndroidManifest.xml ----------------
manifest = Path("android/app/src/main/AndroidManifest.xml")
m = manifest.read_text(encoding="utf-8")
m = re.sub(r'android:label="[^"]*"', f'android:label="{UYGULAMA_ADI}"', m, count=1)
if "android.permission.INTERNET" not in m:
    m = m.replace(
        "<application",
        '<uses-permission android:name="android.permission.INTERNET"/>\n    <application',
        1,
    )
if "com.google.android.gms.ads.APPLICATION_ID" not in m:
    # <application ...> açılış etiketinin hemen sonrasına ekle
    bas = m.index("<application")
    son = m.index(">", bas) + 1
    meta = (
        '\n        <meta-data\n'
        '            android:name="com.google.android.gms.ads.APPLICATION_ID"\n'
        f'            android:value="{admob_id}"/>'
    )
    m = m[:son] + meta + m[son:]
# Google Play Oyun Hizmetleri (liderlik tablosu) proje kimliği
OYUN_HIZMETLERI_ID = os.environ.get("PGS_APP_ID", "").strip() or "1036417110999"
if "com.google.android.gms.games.APP_ID" not in m:
    bas = m.index("<application")
    son = m.index(">", bas) + 1
    m = m[:son] + (
        '\n        <meta-data\n'
        '            android:name="com.google.android.gms.games.APP_ID"\n'
        '            android:value="@string/game_services_project_id"/>'
    ) + m[son:]
deger = Path("android/app/src/main/res/values")
deger.mkdir(parents=True, exist_ok=True)
(deger / "oyun_hizmetleri.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    f'    <string name="game_services_project_id" translatable="false">{OYUN_HIZMETLERI_ID}</string>\n'
    '</resources>\n', encoding="utf-8")
manifest.write_text(m, encoding="utf-8")
print("AndroidManifest.xml düzenlendi")

# ---------------- R8 koruma kuralları ----------------
# Release derlemede R8, Google reklam kütüphanesinin açılışta kullandığı WorkManager/Room
# sınıflarını siliyordu; uygulama açılır açılmaz çöküyordu. Bu kurallar onları korur.
Path("android/app/proguard-rules.pro").write_text("""
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.** { *; }
-keepclassmembers class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class androidx.startup.** { *; }
-keep class * implements androidx.startup.Initializer { <init>(); }
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.gms.games.** { *; }
-dontwarn com.google.android.gms.**
""".lstrip(), encoding="utf-8")
print("proguard-rules.pro yazıldı")

# ---------------- build.gradle(.kts) ----------------
kts = Path("android/app/build.gradle.kts")
groovy = Path("android/app/build.gradle")

if kts.exists():
    g = kts.read_text(encoding="utf-8")
    g = re.sub(r"minSdk\s*=\s*[\w.]+", f"minSdk = {MIN_SDK}", g, count=1)
    g = re.sub(r"targetSdk\s*=\s*[\w.]+", f"targetSdk = maxOf(flutter.targetSdkVersion, {HEDEF_SDK})", g, count=1)
    g = re.sub(r"compileSdk\s*=\s*[\w.]+", f"compileSdk = maxOf(flutter.compileSdkVersion, {HEDEF_SDK})", g, count=1)
    imza = '''
    signingConfigs {
        create("release") {
            val ks = System.getenv("KEYSTORE_PATH")
            if (ks != null) {
                storeFile = file(ks)
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KEY_ALIAS")
                keyPassword = System.getenv("KEY_PASSWORD")
            }
        }
    }

    buildTypes {'''
    if "signingConfigs {" not in g:
        g = g.replace("\n    buildTypes {", imza, 1)
    if "proguard-rules.pro" not in g:
        g = re.sub(r"(\n        release \{)",
                   r'\1\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                   g, count=1)
    g = re.sub(
        r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
        'signingConfig = if (System.getenv("KEYSTORE_PATH") != null) '
        'signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
        g,
        count=1,
    )
    kts.write_text(g, encoding="utf-8")
    print("build.gradle.kts düzenlendi")
elif groovy.exists():
    g = groovy.read_text(encoding="utf-8")
    g = re.sub(r"minSdk(Version)?\s*=?\s*[\w.]+", f"minSdk = {MIN_SDK}", g, count=1)
    g = re.sub(r"targetSdk(Version)?\s*=?\s*[\w.]+", f"targetSdk = Math.max(flutter.targetSdkVersion, {HEDEF_SDK})", g, count=1)
    g = re.sub(r"compileSdk(Version)?\s*=?\s*[\w.]+", f"compileSdk = Math.max(flutter.compileSdkVersion, {HEDEF_SDK})", g, count=1)
    imza = '''
    signingConfigs {
        release {
            if (System.getenv("KEYSTORE_PATH") != null) {
                storeFile file(System.getenv("KEYSTORE_PATH"))
                storePassword System.getenv("KEYSTORE_PASSWORD")
                keyAlias System.getenv("KEY_ALIAS")
                keyPassword System.getenv("KEY_PASSWORD")
            }
        }
    }

    buildTypes {'''
    if "signingConfigs {" not in g:
        g = g.replace("\n    buildTypes {", imza, 1)
    if "proguard-rules.pro" not in g:
        g = re.sub(r"(\n        release \{)",
                   r"\1\n            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'",
                   g, count=1)
    g = re.sub(
        r"signingConfig\s*=?\s*signingConfigs\.debug",
        'signingConfig = System.getenv("KEYSTORE_PATH") != null ? '
        "signingConfigs.release : signingConfigs.debug",
        g,
        count=1,
    )
    groovy.write_text(g, encoding="utf-8")
    print("build.gradle düzenlendi")
else:
    sys.exit("Android build.gradle dosyası bulunamadı")
