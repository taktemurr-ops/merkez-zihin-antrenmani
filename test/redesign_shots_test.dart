// Yeni tasarım: merkezin 10 ekranının görüntüsü (Giriş, Ana Sayfa, Keşfet,
// Detay, Seçim, Oyun, Sonuç, merkeze özel ekran, Koleksiyon, Profil)
// shots/redesign/ altına yazılır; tasarım PNG'leriyle yan yana karşılaştırılır.
// CI'da ayrı işte çalışır (redesign-shots.yml; etiket: boyut).
@Tags(['boyut'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:studio_core/core/telemetry.dart';
import 'package:studio_core/redesign/rd_design.dart';
import 'package:studio_core/redesign/rd_ui.dart';

import 'layout_check.dart';

Future<HubServices> _services() async {
  SharedPreferences.setMockInitialValues({'hub.consent': 'granted', 'hub.guide.v1': '1'});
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

final _key = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  // Büyük çizimlerin (WebP/PNG) çözülmesi gerçek zaman ister: sahte saatte
  // beklemek yetmez, görseller boş çıkar.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('shots/redesign/$name.png');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// pubspec.yaml'deki paketli yazı tiplerini (ör. RdFira, RdTitle başlık yazı
/// tipi) yükler; yüklenmezse testte başlıklar kutu olarak çizilir.
Future<void> _loadPubspecFonts() async {
  final lines = File('pubspec.yaml').readAsLinesSync();
  String? family;
  final files = <String, List<String>>{};
  for (final l in lines) {
    final f = RegExp(r'^\s*-\s*family:\s*(\S+)').firstMatch(l);
    if (f != null) {
      family = f.group(1);
      continue;
    }
    final a = RegExp(r'^\s*-\s*asset:\s*(\S+\.(?:ttf|otf))').firstMatch(l);
    if (a != null && family != null) (files[family] ??= []).add(a.group(1)!);
  }
  for (final e in files.entries) {
    final loader = FontLoader(e.key);
    var n = 0;
    for (final path in e.value) {
      final f = File(path);
      if (!f.existsSync()) continue;
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      n++;
    }
    if (n > 0) await loader.load();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    await _loadPubspecFonts();
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
  });

  testWidgets('tasarım ekranları', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = (await tester.runAsync(_services))!;
    final cfg = hub.hubConfig;
    final design = rdDesignFor(cfg.hubId)!;
    final style = rdLookStyle(design, look.approvedStyle);
    // Test ortamında tema yazıları da gerçek yazı tipiyle çizilsin.
    final base = buildStudioTheme(style.look);
    final theme = base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
      primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
    );
    final games = <GameConfig>[];
    for (final id in [...look.approvedStyle.featured, ...cfg.starters]) {
      for (final g in cfg.allGames) {
        if (g.gameId == id && !games.contains(g)) games.add(g);
      }
    }
    games.addAll(cfg.allGames.where((g) => !games.contains(g)).take(3));
    Widget app(Widget home) => RepaintBoundary(
          key: _key,
          child: StudioLookScope(
            look: style.look,
            child: MaterialApp(debugShowCheckedModeBanner: false, theme: theme, darkTheme: theme, themeMode: ThemeMode.dark, locale: const Locale('tr'), home: home),
          ),
        );
    await tester.pumpWidget(app(RdScope(
      design: design,
      lang: 'tr',
      child: RdSplashPage(
        title: cfg.localized(cfg.title, 'tr'),
        arts: [
          for (final g in games.take(3))
            (double sz) => RdArt(cover: cfg.coverFor(g.gameId), color: g.seedColor, icon: g.icon, size: sz, radius: sz * 0.18),
        ],
        onStart: () {},
      ),
    )));
    await _shot(tester, '01_Giris');
    await tester.pumpWidget(app(ApprovedHubShell(hub: cfg, style: style, services: s, lang: 'tr')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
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
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await _shot(tester, sc.$2);
      tester.takeException();
    }
    // Tasarım PDF'inde karşılığı olmayan ekranlar (aynı tasarım diliyle).
    for (final x in const ['play2','tourneys','terms','termstext','kvkk','legalinfo','moreapps','shop','settings','achievements','stats','daily','items','gamehome','missions','history','tournament','globaldaily','parents','gate','tv','feedback','consent','legal']) {
      await rdDebugOpen(ctx, 'home');
      await tester.pump();
      try {
        await tester.runAsync(() => rdDebugOpen(ctx, x));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
        await _shot(tester, 'x_$x');
      } catch (e) {
        // ignore: avoid_print
        print('ek ekran $x: $e');
      }
      tester.takeException();
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}
