// Pilot (yeni tasarım, zengin görsel paketi): Zihin Antrenmanı merkezinin 10 ekranını
// gerçek yazı tipleriyle (paketli Fira Sans + sistem Noto) Linux masaüstünde
// telefon boyutunda (390×844, ×3) çizer; /tmp/pilot/NN_Ad.png. Tasarım
// karşılaştırması için; yalnız pilot-shots iş akışında çalışır.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:merkez_zihin_antrenmani/main.dart' as hub;
import 'package:merkez_zihin_antrenmani/approved_style.dart' as look;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/approved_hub.dart';
import 'package:studio_core/app/game_api.dart';
import 'package:studio_core/app/hub.dart';
import 'package:studio_core/app/services/ads.dart';
import 'package:studio_core/app/services/audio.dart';
import 'package:studio_core/app/services/prefs_backend.dart';
import 'package:studio_core/app/services/purchases.dart';
import 'package:studio_core/app/studio_look.dart';
import 'package:studio_core/core/progression.dart';
import 'package:studio_core/core/strings.dart';
import 'package:studio_core/core/telemetry.dart';
import 'package:studio_core/redesign/rd_design.dart';
import 'package:studio_core/redesign/rd_ui.dart';

const _screen = Size(390, 960);
final _key = GlobalKey();

Future<HubServices> _services() async {
  // Örnek oyuncu durumu (tasarımdaki gibi kayıtlı oyunlar, son açılanlar,
  // bu haftanın ilk üç günü oynanmış).
  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  final log = [
    for (var i = 0; i < 3; i++)
      {'g': 'oyun-hafiza-sarayi', 't': monday.add(Duration(days: i, hours: 12)).millisecondsSinceEpoch, 'w': true, 'st': 3, 'sc': 1640, 'sec': 204},
  ];
  SharedPreferences.setMockInitialValues({
    'hub.consent': 'denied',
    'hub.guide.v1': '1',
    'rd.fav': 'oyun-hafiza-sarayi,oyun-hafiza-dizisi,oyun-gorsel-arama,oyun-tepki-ve-odak,oyun-gorsel-hafiza-izgarasi,oyun-oruntu-tamamlama',
    'rd.recent': 'oyun-hafiza-sarayi,oyun-gorsel-arama,oyun-oruntu-tamamlama',
    'rd.log': jsonEncode(log),
  });
  final backend = await PrefsBackend.create();
  final s = HubServices(
    backend: backend,
    errors: ErrorJournal(backend),
    analytics: AnalyticsQueue(backend),
    emergency: EmergencyConfig(),
    perf: PerformanceMonitor(),
    ads: NoAdsService(),
    purchases: NoPurchaseService(),
    audio: AudioService(),
  );
  await s.loadShared();
  return s;
}

Future<void> _settle(WidgetTester t, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await _settle(t);
  await t.runAsync(() async {
    final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final f = File('${Directory.systemTemp.path}/pilot/$name.png');
    f.createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pilot: Zihin Antrenmanı 10 ekran', (tester) async {
    const lang = String.fromEnvironment('LANG_CODE', defaultValue: 'tr');
    final s = (await tester.runAsync(_services))!;
    final cfg = hub.hubConfig;
    final design = rdDesignFor(cfg.hubId)!;
    final style = rdLookStyle(design, look.approvedStyle);
    final theme = buildStudioTheme(style.look);
    for (final g in cfg.allGames.where((g) => ((design.kit ?? design.art)?.homeGames ?? const []).contains(g.gameId))) {
      final st = (await tester.runAsync(() => s.stateFor(g)))!;
      st.save.stats['tutorial_seen'] = 1;
      st.save.language = lang;
      // Örnek oyuncu ilerlemesi (seviye 12, seviyenin %75'i).
      st.save.totalXp = PlayerProgression.totalXpFor(12) + PlayerProgression.xpForNext(12) * 3 ~/ 4;
    }
    Widget app(Widget home) => Directionality(
          textDirection: Strings(lang).rtl ? TextDirection.rtl : TextDirection.ltr,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 0,
            minHeight: 0,
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: RepaintBoundary(
              key: _key,
              child: SizedBox(
                width: _screen.width,
                height: _screen.height,
                child: MediaQuery(
                  data: const MediaQueryData(size: _screen, devicePixelRatio: 3, padding: EdgeInsets.only(top: 44, bottom: 30)),
                  child: StudioLookScope(
                    look: style.look,
                    child: MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: theme,
                      darkTheme: theme,
                      themeMode: ThemeMode.dark,
                      locale: const Locale(lang),
                      supportedLocales: Strings.languages.map(Locale.new).toList(),
                      localizationsDelegates: const [
                        GlobalMaterialLocalizations.delegate,
                        GlobalWidgetsLocalizations.delegate,
                        GlobalCupertinoLocalizations.delegate,
                      ],
                      builder: (c, child) => MediaQuery(
                        data: MediaQuery.of(c).copyWith(size: _screen, padding: const EdgeInsets.only(top: 44, bottom: 30)),
                        child: child ?? const SizedBox(),
                      ),
                      home: home,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    final arts = [
      for (final g in cfg.allGames.take(3))
        (double sz) => RdArt(cover: cfg.coverFor(g.gameId), color: g.seedColor, icon: g.icon, size: sz, radius: sz * 0.18),
    ];
    await tester.pumpWidget(app(RdScope(
      design: design,
      lang: lang,
      child: RdSplashPage(title: Strings.pick(cfg.title, lang), arts: arts, onStart: () {}),
    )));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await _shot(tester, '01_Giris');
    await tester.pumpWidget(app(ApprovedHubShell(hub: cfg, style: style, services: s, lang: lang)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await _settle(tester);
    await _shot(tester, '02_Ana_Sayfa');
    final ctx = tester.element(find.byKey(const ValueKey('rd-shell')));
    const screens = [
      ('explore', '03_Kesfet'),
      ('detail', '04_Icerik_Detayi'),
      ('select', '05_Secim'),
      ('play', '06_Oyun_veya_Arac'),
      ('result', '07_Sonuc'),
      ('special', '08_Merkeze_Ozel_Ekran'),
      ('collection', '09_Koleksiyon'),
      ('profile', '10_Profil'),
    ];
    for (final sc in screens) {
      await rdDebugOpen(ctx, 'home');
      await tester.pump();
      await tester.runAsync(() => rdDebugOpen(ctx, sc.$1));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
      await _shot(tester, sc.$2);
      tester.takeException();
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
