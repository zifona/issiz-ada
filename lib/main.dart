import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:games_services/games_services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

// ---------------------------------------------------------------------------
// OYUN AYARLARI
// ---------------------------------------------------------------------------
const String oyunAdi = 'Issız Ada';
const String oyunDosyasi = 'assets/oyun/index.html';
const Color arkaPlanRengi = Color(0xFF0B1D2E);
const Color anaRenk = Color(0xFFF0763B);

/// Google'ın herkese açık TEST ödüllü reklamı. Gerçek reklam kimliği
/// derleme sırasında GitHub Secrets'tan (ADMOB_ODULLU_ID) gelir.
const String testOdulluReklamId = 'ca-app-pub-3940256099942544/5224354917';
const String _odulluReklamAyari = String.fromEnvironment('ADMOB_ODULLU_ID');
String get odulluReklamId =>
    _odulluReklamAyari.isEmpty ? testOdulluReklamId : _odulluReklamAyari;

/// Google Play Oyun Hizmetleri skor tabloları (Play Console → Skor tabloları)
const Map<String, String> skorTablolari = {
  'kolay': 'CgkI16eY-pQeEAIQAQ',
  'orta': 'CgkI16eY-pQeEAIQAg',
  'zor': 'CgkI16eY-pQeEAIQAw',
};

/// Oyunun kayıtları telefonda bu önekle saklanır.
const String kayitOneki = 'oyun_';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const IssizAdaUygulamasi());
}

class IssizAdaUygulamasi extends StatelessWidget {
  const IssizAdaUygulamasi({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: oyunAdi,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: anaRenk,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: arkaPlanRengi,
      ),
      home: const OyunEkrani(),
    );
  }
}

class OyunEkrani extends StatefulWidget {
  const OyunEkrani({super.key});

  @override
  State<OyunEkrani> createState() => _OyunEkraniState();
}

class _OyunEkraniState extends State<OyunEkrani> with WidgetsBindingObserver {
  late final WebViewController _web;
  SharedPreferences? _kayitlar;
  bool _sayfaHazir = false;
  bool _acilisGosteriliyor = true;

  RewardedAd? _reklam;
  bool _reklamYukleniyor = false;
  bool _reklamlarBasladi = false;
  bool _oyunHizmetiAcik = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(arkaPlanRengi)
      // Oyun bir ayarı kaydedince (rekor, mod, ses) buraya gönderir.
      ..addJavaScriptChannel('AdaKayit', onMessageReceived: _kaydet)
      // Oyun "reklam izle" düğmesine basılınca buraya haber verir.
      ..addJavaScriptChannel('AdaReklam',
          onMessageReceived: (_) => _odulluReklamGoster())
      // Oyun skor gönderir ya da liderlik tablosunu açmak ister.
      ..addJavaScriptChannel('AdaSkor', onMessageReceived: _skorMesaji)
      // Oyuncu reklam iznini değiştirmek ister (Avrupa).
      ..addJavaScriptChannel('AdaGizlilik',
          onMessageReceived: (_) => _gizlilikAyarlariniAc())
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _sayfaHazir = true;
            _kayitlariOyunaGonder();
            _oyunaHizmetDurumuBildir();
            _gizlilikDugmesiniBildir();
            if (mounted) setState(() => _acilisGosteriliyor = false);
          },
        ),
      )
      ..loadFlutterAsset(oyunDosyasi);

    _kayitlariAc();
    _reklamIzniVeBaslat();
    _oyunHizmetineGir();
  }

  // ---------------- Kayıtlar ----------------

  Future<void> _kayitlariAc() async {
    _kayitlar = await SharedPreferences.getInstance();
    _kayitlariOyunaGonder();
  }

  void _kaydet(JavaScriptMessage mesaj) {
    try {
      final veri = jsonDecode(mesaj.message) as Map<String, dynamic>;
      final anahtar = veri['k'];
      if (anahtar is! String || anahtar.isEmpty) return;
      _kayitlar?.setString('$kayitOneki$anahtar', jsonEncode(veri['v']));
    } catch (_) {
      // Bozuk mesajı yok say.
    }
  }

  /// Telefonda saklanan rekor ve ayarları oyuna gönderir.
  void _kayitlariOyunaGonder() {
    final k = _kayitlar;
    if (k == null || !_sayfaHazir) return;
    final veriler = <String, dynamic>{};
    for (final anahtar in k.getKeys()) {
      if (!anahtar.startsWith(kayitOneki)) continue;
      try {
        veriler[anahtar.substring(kayitOneki.length)] =
            jsonDecode(k.getString(anahtar) ?? 'null');
      } catch (_) {}
    }
    _web.runJavaScript(
        'window.adaKayitYukle && window.adaKayitYukle(${jsonEncode(veriler)});');
  }

  // ---------------- Reklamlar ----------------

  /// Avrupa Birliği ve İngiltere'deki oyunculara Google'ın onay formunu
  /// gösterir (zorunlu), ardından reklamları başlatır.
  void _reklamIzniVeBaslat() {
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((FormError? _) {
            _gizlilikDugmesiniBildir();
            _reklamlariBaslat();
          });
        },
        (FormError _) => _reklamlariBaslat(),
      );
    } catch (_) {
      _reklamlariBaslat();
    }
  }

  /// İzin formu gereken ülkelerde oyunun menüsünde "Gizlilik ayarları" görünür.
  Future<void> _gizlilikDugmesiniBildir() async {
    if (!_sayfaHazir) return;
    try {
      final durum = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();
      final gerekli = durum == PrivacyOptionsRequirementStatus.required;
      await _web.runJavaScript(
          'window.adaGizlilik && window.adaGizlilik($gerekli);');
    } catch (_) {}
  }

  void _gizlilikAyarlariniAc() {
    try {
      ConsentForm.showPrivacyOptionsForm((FormError? _) {
        _gizlilikDugmesiniBildir();
      });
    } catch (_) {}
  }

  Future<void> _reklamlariBaslat() async {
    if (_reklamlarBasladi) return;
    _reklamlarBasladi = true;
    try {
      await MobileAds.instance.initialize();
      _odulluReklamYukle();
    } catch (_) {
      _reklamlarBasladi = false;
    }
  }

  void _odulluReklamYukle() {
    if (!_reklamlarBasladi || _reklam != null || _reklamYukleniyor) return;
    _reklamYukleniyor = true;
    RewardedAd.load(
      adUnitId: odulluReklamId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _reklam = ad;
          _reklamYukleniyor = false;
        },
        onAdFailedToLoad: (_) {
          _reklamYukleniyor = false;
          // Bir süre sonra yeniden dene.
          Future.delayed(const Duration(seconds: 30), _odulluReklamYukle);
        },
      ),
    );
  }

  void _odulluReklamGoster() {
    final ad = _reklam;
    if (ad == null) {
      _oyunaSonucBildir(false);
      _odulluReklamYukle();
      return;
    }
    _reklam = null;
    var odulKazanildi = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      // Reklam ekrana gelince oyuna haber ver: oyun artık reklam bitene kadar bekler.
      onAdShowedFullScreenContent: (_) {
        _web.runJavaScript(
            'window.adaReklamBasladi && window.adaReklamBasladi();');
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        _oyunaSonucBildir(odulKazanildi);
        _odulluReklamYukle();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _oyunaSonucBildir(false);
        _odulluReklamYukle();
      },
    );
    ad.show(onUserEarnedReward: (_, __) => odulKazanildi = true);
  }

  void _oyunaSonucBildir(bool odul) {
    _web.runJavaScript('window.adaOdul && window.adaOdul($odul);');
  }

  // ---------------- Liderlik tablosu (Google Play Oyun Hizmetleri) ----------------

  Future<void> _oyunHizmetineGir() async {
    try {
      await GameAuth.signIn();
      _oyunHizmetiAcik = await GameAuth.isSignedIn;
    } catch (_) {
      _oyunHizmetiAcik = false;
    }
    _oyunaHizmetDurumuBildir();
  }

  void _oyunaHizmetDurumuBildir() {
    if (!_sayfaHazir) return;
    _web.runJavaScript(
        'window.adaOyunHizmeti && window.adaOyunHizmeti($_oyunHizmetiAcik);');
  }

  Future<void> _skorMesaji(JavaScriptMessage mesaj) async {
    try {
      final veri = jsonDecode(mesaj.message) as Map<String, dynamic>;
      final tablo = skorTablolari[veri['mod']];
      if (tablo == null) return;
      if (!_oyunHizmetiAcik) await _oyunHizmetineGir();
      if (veri['t'] == 'skor') {
        final deger = veri['deger'];
        if (!_oyunHizmetiAcik || deger is! num || deger < 1) return;
        await Leaderboards.submitScore(
          score: Score(androidLeaderboardID: tablo, value: deger.toInt()),
        );
      } else if (veri['t'] == 'tablo') {
        if (!_oyunHizmetiAcik) {
          _web.runJavaScript(
              'window.adaTabloAcilamadi && window.adaTabloAcilamadi();');
          return;
        }
        await Leaderboards.showLeaderboards(androidLeaderboardID: tablo);
      }
    } catch (_) {
      // İnternet yoksa ya da giriş yapılmadıysa sessizce geç.
    }
  }

  // ---------------- Geri tuşu ----------------

  Future<void> _geriTusu() async {
    try {
      final sonuc = await _web.runJavaScriptReturningResult(
          'window.adaGeri ? window.adaGeri() : false');
      if (sonuc == true || sonuc.toString() == 'true') return;
    } catch (_) {}
    await SystemNavigator.pop();
  }

  /// Uygulama arka plana geçince ya da reklam açılınca ortam sesleri susar.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_sayfaHazir) return;
    final arkada = state != AppLifecycleState.resumed;
    _web.runJavaScript('window.adaArka && window.adaArka($arkada);');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reklam?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _geriTusu();
      },
      child: Scaffold(
        backgroundColor: arkaPlanRengi,
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _web),
              if (_acilisGosteriliyor)
                const ColoredBox(
                  color: arkaPlanRengi,
                  child: Center(
                    child: CircularProgressIndicator(color: anaRenk),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
