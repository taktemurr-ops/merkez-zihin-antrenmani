// Mağaza görselleri (yeni tasarım): merkezin gerçek ekranları (Ana Sayfa,
// Keşfet, Detay, Oyun, Sonuç) 33 dilde, Play telefon / 7" / 10" tablet ve
// App Store iPhone 6,7" / 6,5" / iPad 13" boyutlarında, başlık bandıyla;
// öne çıkan görsel 1024×500. Yalnız redesign dalındaki store-shots iş akışında
// çalışır (Linux masaüstü, Noto yazı tipleri).
import 'dart:io';
import 'dart:math' as math;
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
import 'package:studio_core/core/strings.dart';
import 'package:studio_core/core/telemetry.dart';
import 'package:studio_core/redesign/rd_design.dart';
import 'package:studio_core/redesign/rd_ui.dart';

import 'store_texts.dart';


/// Hedefler: ad, mantıksal boyut, piksel oranı.
/// Play: telefon 1080×1920, 7" tablet 1200×1920, 10" tablet 1600×2560.
/// App Store: iPhone 6,7" 1290×2796, 6,5" 1242×2688, iPad 13" 2064×2752.
/// Hepsi çerçevesiz (Apple 2.3.3); üstte başlık bandı, altında gerçek ekran.
/// Tabletler büyütülmüş ölçekte çizilir (telefon düzenli ekranlar okunaklı kalsın).
const _targets = <(String, Size, double)>[
  ('phone', Size(360, 640), 3),
  ('tablet7', Size(480, 768), 2.5),
  ('tablet10', Size(640, 1024), 2.5),
  ('iosphone', Size(430, 932), 3),
  ('iosphone65', Size(414, 896), 3),
  ('iospad', Size(688, 2752 / 3), 3),
];

final _shotKey = GlobalKey();
final _caption = ValueNotifier<String>('');

Widget _fitCaption(String text, double maxW, double maxH, double size, Color color) {
  var fs = size;
  TextStyle st() => TextStyle(
        color: color,
        fontWeight: FontWeight.w900,
        fontSize: fs,
        height: 1.15,
        decoration: TextDecoration.none,
        shadows: const [Shadow(blurRadius: 8, color: Color(0x55000000))],
      );
  while (fs > 10) {
    final tp = TextPainter(text: TextSpan(text: text, style: st()), textDirection: TextDirection.ltr, maxLines: 2)
      ..layout(maxWidth: maxW);
    if (!tp.didExceedMaxLines && tp.height <= maxH) break;
    fs *= 0.92;
  }
  return Text(text, textAlign: TextAlign.center, maxLines: 2, style: st());
}

/// Başlık bandı (merkez renginde) + altında uygulamanın kendisi. Uygulama
/// kendi MaterialApp'i içinde çizilir; açılan sayfalar bandın altında kalır.
Widget _store({required RdDesign d, required Size box, required bool rtl, required Widget Function(Size screen) app}) {
  final p = d.p;
  final band = (box.height * 0.13).roundToDouble();
  final screen = Size(box.width, box.height - band);
  return Directionality(
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    child: OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      minHeight: 0,
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      child: RepaintBoundary(
        key: _shotKey,
        child: SizedBox(
          width: box.width,
          height: box.height,
          child: Column(children: [
            Container(
              width: box.width,
              height: band,
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(horizontal: box.width * 0.06),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.button.first, p.button.last],
                ),
              ),
              child: ValueListenableBuilder<String>(
                valueListenable: _caption,
                builder: (c, t, _) =>
                    _fitCaption(t, box.width * 0.88, band * 0.84, math.min(box.width, box.height) * 0.066, p.onButton),
              ),
            ),
            SizedBox(
              width: screen.width,
              height: screen.height,
              child: ClipRect(
                child: MediaQuery(
                  data: MediaQueryData(size: screen, devicePixelRatio: 3, padding: EdgeInsets.zero),
                  child: app(screen),
                ),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

/// Öne çıkan görsel (512×250 mantıksal = 1024×500): merkez adı, kısa tanıtım
/// ve giriş ekranındaki çizim; yazı yok başka marka yok.
Widget _feature({required RdDesign d, required String lang, required String title, required String tagline, required List<Widget Function(double)> arts}) {
  final p = d.p;
  return Directionality(
    textDirection: Strings(lang).rtl ? TextDirection.rtl : TextDirection.ltr,
    child: OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      minHeight: 0,
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      child: RepaintBoundary(
        key: _shotKey,
        child: RdScope(
          design: d,
          lang: lang,
          child: Container(
            width: 512,
            height: 250,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: p.splash ?? p.bg),
            ),
            child: Row(children: [
              SizedBox(width: 220, height: 250, child: ClipRect(child: Center(child: RdSplashArt(arts: arts, size: 210)))),
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 22),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(title,
                          maxLines: 1,
                          style: TextStyle(
                              color: p.text,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              fontStyle: d.italic ? FontStyle.italic : FontStyle.normal,
                              decoration: TextDecoration.none)),
                    ),
                    const SizedBox(height: 8),
                    Text(tagline,
                        maxLines: 3,
                        style: TextStyle(color: p.sub, fontSize: 17, fontWeight: FontWeight.w600, height: 1.2, decoration: TextDecoration.none)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    ),
  );
}

Future<void> _capture(WidgetTester tester, double ratio, String name) async {
  final b = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await b.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final f = File('${Directory.systemTemp.path}/shots/$name.png');
    f.createSync(recursive: true);
    f.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// MaterialApp kendi MediaQuery'sini pencereden kurabilir; ekran boyutunu
/// zorla (telefon görselinde tablet düzeni çıkmasın).
Widget Function(BuildContext, Widget?) _sized(Size screen, [Widget Function(BuildContext, Widget)? inner]) => (c, child) {
      final w = MediaQuery(
        data: MediaQuery.of(c).copyWith(size: screen, padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero, viewInsets: EdgeInsets.zero),
        child: child ?? const SizedBox(),
      );
      return inner == null ? w : inner(c, w);
    };

const _delegates = <LocalizationsDelegate<dynamic>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

Future<HubServices> _services() async {
  SharedPreferences.setMockInitialValues({'hub.consent': 'denied', 'hub.guide.v1': '1'});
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

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mağaza görselleri (yeni tasarım)', (tester) async {
    final s = (await tester.runAsync(_services))!;
    final cfg = hub.hubConfig;
    final design = rdDesignFor(cfg.hubId)!;
    final style = rdLookStyle(design, look.approvedStyle);
    final theme = buildStudioTheme(style.look);
    final games = <GameConfig>[];
    for (final id in [...look.approvedStyle.featured, ...cfg.starters]) {
      for (final g in cfg.allGames) {
        if (g.gameId == id && !games.contains(g)) games.add(g);
      }
    }
    games.addAll(cfg.allGames.where((g) => !games.contains(g)).take(3));
    final arts = [
      for (final g in games.take(3))
        (double sz) => RdArt(cover: cfg.coverFor(g.gameId), color: g.seedColor, icon: g.icon, size: sz, radius: sz * 0.18),
    ];
    // Oyun ekranı öğretici penceresiz ve görselin dilinde açılsın.
    final states = [for (final g in games.take(8)) (await tester.runAsync(() => s.stateFor(g)))!];
    for (final st in states) {
      st.save.stats['tutorial_seen'] = 1;
    }
    const screens = ['home', 'explore', 'detail', 'play', 'result'];
    const only = String.fromEnvironment('LANGS');
    final langs = only.isEmpty ? Strings.languages : only.split(',');
    var count = 0;
    for (final lang in langs) {
      final li = Strings.languages.indexOf(lang);
      final rtl = Strings(lang).rtl;
      for (final st in states) {
        st.save.language = lang;
      }
      for (final (kind, box, ratio) in _targets) {
        _caption.value = storeCaptions[0][li];
        await tester.pumpWidget(_store(
          d: design,
          box: box,
          rtl: rtl,
          app: (screen) => StudioLookScope(
            look: style.look,
            child: MaterialApp(
              key: ValueKey('$lang-$kind'),
              debugShowCheckedModeBanner: false,
              theme: theme,
              darkTheme: theme,
              themeMode: ThemeMode.dark,
              locale: Locale(lang),
              supportedLocales: Strings.languages.map(Locale.new).toList(),
              localizationsDelegates: _delegates,
              builder: _sized(screen),
              home: ApprovedHubShell(hub: cfg, style: style, services: s, lang: lang),
            ),
          ),
        ));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await _settle(tester);
        final ctx = tester.element(find.byKey(const ValueKey('rd-shell')));
        for (var k = 0; k < screens.length; k++) {
          await rdDebugOpen(ctx, 'home');
          await tester.pump();
          _caption.value = storeCaptions[k % storeCaptions.length][li];
          if (screens[k] != 'home') {
            await tester.runAsync(() => rdDebugOpen(ctx, screens[k]));
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
          }
          await _settle(tester);
          tester.takeException();
          await _capture(tester, ratio, '${kind}_${lang}_${k + 1}');
          count++;
        }
        await rdDebugOpen(ctx, 'home');
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
      await tester.pumpWidget(_feature(
        d: design,
        lang: lang,
        title: Strings.pick(cfg.title, lang),
        tagline: Strings.pick(cfg.tagline, lang),
        arts: arts,
      ));
      await _settle(tester, 3);
      await _capture(tester, 2, 'feature_$lang');
      count++;
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
    binding.reportData = {'count': count};
  }, timeout: const Timeout(Duration(minutes: 110)));
}
