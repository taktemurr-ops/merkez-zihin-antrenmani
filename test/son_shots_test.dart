// Ekran boyutları: merkezin ana ekranları ve her oyunun açılış ekranı (oyun
// ana sayfası + ilk bölüm) küçük telefondan yatay tablete kadar, büyük yazı
// ve sağdan sola dilde taşmadan, metin kesilmeden, düğmeler erişilebilir
// biçimde açılır. CI'da ayrı işte çalışır (etiket: boyut).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merkez_zihin_antrenmani/main.dart' as hub;
import 'package:merkez_zihin_antrenmani/approved_style.dart' as look;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/app_state.dart';
import 'package:studio_core/app/approved_hub.dart' show ApprovedHubShell, ApprovedLook;
import 'package:studio_core/app/bootstrap.dart';
import 'package:studio_core/app/hub.dart';
import 'package:studio_core/app/screens/home.dart';
import 'package:studio_core/app/screens/play.dart';
import 'package:studio_core/app/services/ads.dart';
import 'package:studio_core/app/services/audio.dart';
import 'package:studio_core/app/services/prefs_backend.dart';
import 'package:studio_core/app/services/purchases.dart';
import 'package:studio_core/app/studio_look.dart';
import 'package:studio_core/core/telemetry.dart';

import 'layout_check.dart';

import 'dart:io' as ssio;
import 'dart:typed_data' as sstd;
import 'dart:ui' as ssui;
import 'package:flutter/rendering.dart' as ssr;
import 'package:flutter/services.dart' as sssv;

import 'package:studio_core/app/approved_hub.dart' as ssah;
import 'package:studio_core/app/covers.dart' as sscv;
import 'package:studio_core/online/social_ui.dart' as sssu;
import 'package:studio_core/online/legal.dart' as sslg;
import 'package:studio_core/app/studio_look.dart' as sslk;
import 'package:studio_core/app/desktop_input.dart' as ssdi;
import 'package:flutter_localizations/flutter_localizations.dart' as ssl10n;

final issues = LayoutIssues();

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

/// Oyunlarda telefonlar dikey kilitli (Adaptive.applyOrientationPolicy):
/// yatay yalnız kısa kenarı 600 ve üstü olan ekranlarda denenir.
const _gameScreens = kScreens;
bool _skip(Size s) => s.width > s.height && s.shortestSide < 600;


final List<String> _ssLog = [];

Future<void> _ssSettle(WidgetTester tester) async {
  for (var r = 0; r < 3; r++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

Future<void> _ssShoot(WidgetTester tester, String name) async {
  await _ssSettle(tester);
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  final ex = tester.takeException();
  if (ex != null) _ssLog.add('HATA $name: ${ex.toString().split('\n').first}');
  await tester.runAsync(() async {
    final rv = tester.binding.renderViews.first;
    final layer = rv.debugLayer! as ssr.OffsetLayer;
    final size = rv.flutterView.physicalSize;
    final img = await layer.toImage(Offset.zero & size);
    final data = await img.toByteData(format: ssui.ImageByteFormat.png);
    img.dispose();
    final f = ssio.File('/tmp/sonshots/$name.png')..createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
  });
  _ssLog.add('OK $name');
}

Future<void> _ssScrolls(WidgetTester tester, {String prefix = 'kaydir'}) async {
  for (var k = 1; k <= 3; k++) {
    final sc = find.byType(Scrollable);
    if (sc.evaluate().isEmpty) break;
    try {
      await tester.drag(sc.first, const Offset(0, -650), warnIfMissed: false);
    } catch (e) {
      _ssLog.add('KAYDIRMA $k: $e');
    }
    await tester.pump(const Duration(milliseconds: 600));
    await _ssShoot(tester, '$prefix$k');
  }
}

Future<void> _ssFonts() async {
  // Yazı tipi belirtilmeyen metinler (ör. seçim çipleri) testte kutu çizilmesin.
  try {
    final artifacts = ssio.File(ssio.Platform.resolvedExecutable).parent.parent.parent;
    final mf = ssio.Directory('${artifacts.path}/material_fonts');
    if (!mf.existsSync()) return;
    final files = mf.listSync().whereType<ssio.File>().where((f) => f.path.contains('Roboto-') && f.path.endsWith('.ttf'));
    for (final fam in ['FlutterTest', 'Ahem']) {
      final l = sssv.FontLoader(fam);
      for (final f in files) {
        l.addFont(Future.value(sstd.ByteData.sublistView(f.readAsBytesSync())));
      }
      await l.load();
    }
  } catch (e) {
    _ssLog.add('yazı tipi: $e');
  }
}

void _ssMocks() {
  for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sssv.MethodChannel(ch), (call) async => null);
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    await _ssFonts();
    _ssMocks();
  });
  tearDownAll(() {
    for (final l in _ssLog) {
      // ignore: avoid_print
      print('SONSHOT|$l');
    }
  });

  testWidgets('son: ana ekran (tr, telefon)', (tester) async {
    final s = (await tester.runAsync(_services))!;
    await tester.runAsync(() async {
      sssu.SocialPrefs.backend = s.backend;
      await sslg.LegalConsent.accept();
    });
    setScreen(tester, const Size(393, 852), dpr: 2.75);
    tester.platformDispatcher.localeTestValue = const Locale('tr');
    final lk = look.approvedStyle.look;
    final theme = sslk.buildStudioTheme(lk);
    await tester.pumpWidget(sslk.StudioLookScope(
      look: lk,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        scrollBehavior: const ssdi.StudioScrollBehavior(),
        theme: theme,
        darkTheme: theme,
        themeMode: ThemeMode.dark,
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          ssl10n.GlobalMaterialLocalizations.delegate,
          ssl10n.GlobalWidgetsLocalizations.delegate,
          ssl10n.GlobalCupertinoLocalizations.delegate,
        ],
        home: ApprovedHubShell(hub: hub.hubConfig, style: look.approvedStyle, services: s, lang: 'tr'),
      ),
    ));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _ssShoot(tester, 'ana');
    await _ssScrolls(tester);
    // Oyun galerisi sekmesi.
    final tab = find.text('Oyunlar');
    if (tab.evaluate().isNotEmpty) {
      await tester.tap(tab.last, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 600));
      await _ssShoot(tester, 'galeri');
      await _ssScrolls(tester, prefix: 'galeri');
    } else {
      _ssLog.add('Oyunlar sekmesi yok');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }, timeout: const Timeout(Duration(minutes: 8)));

  testWidgets('son: kapak tablosu', (tester) async {
    final games = hub.hubConfig.allGames;
    const cols = 6;
    final rows = (games.length + cols - 1) ~/ cols;
    setScreen(tester, Size(cols * 150.0, rows * 178.0 + 20), dpr: 1.5);
    final keys = <GlobalKey>[];
    final probe = <Widget>[];
    var noCover = 0;
    final tiles = <Widget>[];
    for (final g in games) {
      final c = hub.hubConfig.coverFor(g.gameId);
      if (c == null) noCover++;
      final title = hub.hubConfig.localized(g.title, 'tr');
      tiles.add(SizedBox(
        width: 150,
        height: 178,
        child: Column(children: [
          const SizedBox(height: 6),
          c == null
              ? Container(width: 120, height: 120, color: Colors.red, child: const Center(child: Text('KAPAK YOK')))
              : sscv.CoverArt(cover: c, color: g.seedColor, size: 120, radius: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Text(title, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Colors.white, height: 1.1)),
          ),
        ]),
      ));
      if (c != null) {
        final k1 = GlobalKey(), k2 = GlobalKey();
        keys..add(k1)..add(k2);
        probe
          ..add(RepaintBoundary(key: k1, child: sscv.CoverArt(cover: sscv.GameCover(c.kind, v: c.v), color: g.seedColor, size: 48)))
          ..add(RepaintBoundary(key: k2, child: sscv.CoverArt(cover: const sscv.GameCover('__yok_tur__'), color: g.seedColor, size: 48)));
      }
    }
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF1B1F2A),
        body: Stack(children: [
          // Karşılaştırma örnekleri ekran dışında (görüntüye girmez).
          Positioned(left: 5000, top: 0, child: SizedBox(width: 60, child: Column(children: probe))),
          Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(children: tiles)),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    final bad = <String>[];
    await tester.runAsync(() async {
      var gi = 0;
      for (var i = 0; i + 1 < keys.length; i += 2) {
        while (hub.hubConfig.coverFor(games[gi].gameId) == null) {
          gi++;
        }
        Future<List<int>> px(GlobalKey k) async {
          final ro = k.currentContext!.findRenderObject()! as ssr.RenderRepaintBoundary;
          final im = await ro.toImage(pixelRatio: 1);
          final d = await im.toByteData(format: ssui.ImageByteFormat.rawRgba);
          im.dispose();
          return d!.buffer.asUint8List();
        }
        final a = await px(keys[i]), b = await px(keys[i + 1]);
        var same = a.length == b.length;
        for (var j = 0; same && j < a.length; j++) {
          if (a[j] != b[j]) same = false;
        }
        if (same) bad.add('${games[gi].gameId}=${hub.hubConfig.coverFor(games[gi].gameId)!.kind}');
        gi++;
      }
    });
    _ssLog.add('KAPAK oyun=${games.length} kapaksız=$noCover tanınmayan=${bad.length} ${bad.join(' ')}');
    await _ssShoot(tester, 'kapaklar');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
