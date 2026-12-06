// Oyun duman testi: merkezdeki HER oyun merkez kabuğundan gerçek akışla açılır
// ve oynanır: detay → seçim (mod/zorluk) → oyun → duraklat → devam → geri tuşu
// → rastgele dokunuş ve sürüklemeler → turu bitir → sonuç → tekrar/menü → geri.
// Her adımda istisna, taşma, sonsuz yükleme ve çevrilmemiş metin anahtarı
// aranır. Sonuçlar "DUMAN|..." satırlarıyla günlüğe yazılır.
// Ayrı iş akışında çalışır (game-smoke.yml, elle başlatılır); yerelde:
//   flutter test test_duman/oyun_duman_test.dart [--dart-define=ONLY=oyun-a,oyun-b]
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merkez_zihin_antrenmani/main.dart' as hub;
import 'package:merkez_zihin_antrenmani/approved_style.dart' as look;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_core/app/approved_hub.dart';
import 'package:studio_core/app/hub.dart';
import 'package:studio_core/app/screens/play.dart' show PlayScreen, playDebugDialog;
import 'package:studio_core/app/services/ads.dart';
import 'package:studio_core/app/services/audio.dart';
import 'package:studio_core/app/services/prefs_backend.dart';
import 'package:studio_core/app/services/purchases.dart';
import 'package:studio_core/app/studio_look.dart';
import 'package:studio_core/core/telemetry.dart';
import 'package:studio_core/redesign/rd_design.dart';

import '../test/layout_check.dart' show loadRealFonts;

const _only = String.fromEnvironment('ONLY');

/// Çevrilmemiş metin anahtarı (ör. "mode_endless", "{n}", "null").
final _rawKey = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)+$');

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

void _log(String line) {
  // ignore: avoid_print
  print(line);
}

/// Son yakalanan hatanın yığın izinden ilk birkaç uygulama/paket satırı.
String _lastStack = '';

String _frames(StackTrace? st) {
  if (st == null) return '';
  final out = <String>[];
  for (final l in '$st'.split('\n')) {
    if (!l.contains('package:') || l.contains('package:flutter/') || l.contains('package:flutter_test/') || l.contains('package:stack_trace')) continue;
    out.add(l.replaceFirst(RegExp(r'^#\d+\s+'), '').trim());
    if (out.length >= 4) break;
  }
  return out.join(' <- ');
}

final _shotKey = GlobalKey();

/// Açık sayfa yığını (tanılama için).
class _Obs extends NavigatorObserver {
  final List<Route<dynamic>> stack = [];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => stack.add(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => stack.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => stack.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : stack.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) stack[i] = newRoute;
  }
}

final _obs = _Obs();

/// Ekranda ne var (tanılama): bilinen anahtarlar ve sayfa yığını.
String _where() {
  final keys = <String>[];
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${(w.key! as ValueKey<String>).value}'.startsWith('rd-')).evaluate()) {
    final k = (e.widget.key! as ValueKey<String>).value;
    if (!keys.contains(k)) keys.add(k);
    if (keys.length > 8) break;
  }
  final play = find.byType(PlayScreen).evaluate().isNotEmpty;
  return '[ekranda: ${play ? 'oyun ' : ''}${keys.join(' ')}; yığın: ${_obs.stack.map((r) => r is PopupRoute ? 'pencere' : r.runtimeType.toString().split('<').first).join(' > ')}]';
}

class _Run {
  final WidgetTester t;
  final String id;
  final List<String> issues = [];
  _Run(this.t, this.id);

  /// Bekleyen istisnayı sorun olarak kaydeder (eklenti eksikliği sayılmaz).
  void check(String step) {
    final e = t.takeException();
    if (e == null || e is MissingPluginException) return;
    if (e is PlatformException) return;
    final msg = '$e'.replaceAll('\n', ' ');
    final at = _lastStack.isEmpty ? '' : ' @ $_lastStack';
    _lastStack = '';
    issues.add('$step: istisna: ${msg.length > 300 ? msg.substring(0, 300) : msg}$at');
  }

  void issue(String step, String what) => issues.add('$step: $what ${_where()}');

  /// Gerçek zamanlı kısa bekleme (arka plan işleri) + birkaç kare.
  Future<void> settle({int ms = 120, int pumps = 5}) async {
    await t.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    for (var i = 0; i < pumps; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// [f] görünene dek bekler (gerçek zaman sınırı).
  Future<bool> until(Finder f, {int maxMs = 8000}) async {
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < maxMs) {
      if (f.evaluate().isNotEmpty) return true;
      await settle(ms: 80, pumps: 2);
    }
    return f.evaluate().isNotEmpty;
  }

  /// [f] kaybolana dek bekler (geçiş animasyonları).
  Future<bool> gone(Finder f, {int maxMs = 4000}) async {
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < maxMs) {
      if (f.evaluate().isEmpty) return true;
      await settle(ms: 60, pumps: 2);
    }
    return f.evaluate().isEmpty;
  }

  /// Sayfayı kaydırarak [f]'yi görünür yapar.
  Future<bool> reveal(Finder f) async {
    // Dikey kaydırılan alan (yatay şeritler değil).
    final sc = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 12 && f.hitTestable().evaluate().isEmpty; i++) {
      if (sc.evaluate().isEmpty) break;
      await t.drag(sc.last, const Offset(0, -300), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 200));
    }
    if (f.evaluate().isEmpty) return false;
    await t.ensureVisible(f.first);
    await t.pump(const Duration(milliseconds: 200));
    return true;
  }

  void closePopups() {
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.popUntil((r) => r is! PopupRoute);
  }

  /// Ekrandaki metinlerde çevrilmemiş anahtar arar.
  void texts(String step) {
    for (final e in find.byType(Text).evaluate()) {
      final w = e.widget as Text;
      final s = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
      if (s.isEmpty) continue;
      if (_rawKey.hasMatch(s) || s == 'null' || s.contains('{n}') || RegExp(r'\{[a-z]+\}').hasMatch(s)) {
        issue(step, 'çevrilmemiş metin: "$s"');
      }
    }
  }

  Finder get play => find.byType(PlayScreen);
  Finder get spinner => find.descendant(of: play, matching: find.byType(CircularProgressIndicator));
  Finder get pauseDialog => find.byKey(const ValueKey('rd-pause-dialog'));
  Finder get result => find.byKey(const ValueKey('rd-result'));

  /// Oyun ekranı açıldı; yükleme göstergesi kalkana dek bekler (ms; -1: kalkmadı).
  Future<int> load(String step, Stopwatch sw) async {
    if (!await until(play)) {
      issue(step, 'oyun ekranı açılmadı');
      return -1;
    }
    while (sw.elapsedMilliseconds < 20000 && spinner.evaluate().isNotEmpty) {
      await settle(ms: 100, pumps: 2);
    }
    check('$step (yükleme)');
    if (spinner.evaluate().isNotEmpty) {
      issue(step, 'yükleme göstergesinde kaldı (20 sn)');
      return -1;
    }
    final ms = sw.elapsedMilliseconds;
    if (ms > 8000) issue(step, 'yükleme yavaş: $ms ms');
    await settle(ms: 60, pumps: 4);
    check('$step (ilk kare)');
    // İlk açılışta "Nasıl oynanır" penceresi gelebilir: hatasız açılmalı, kapanır.
    closePopups();
    await settle(ms: 40, pumps: 3);
    return ms;
  }

  /// Oyun alanı çizildi mi: küçük bir görüntüde renk çeşitliliği ve parlaklık.
  Future<void> drawn(String step) async {
    final b = _shotKey.currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return;
    final stats = await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 0.12);
      final data = await img.toByteData();
      if (data == null) return null;
      final px = data.lengthInBytes ~/ 4;
      // Üst çubuk (ilk %15) dışındaki alan.
      final w = img.width;
      final start = (img.height * 0.15).floor() * w;
      double sum = 0, sq = 0;
      var n = 0;
      for (var i = start; i < px; i++) {
        final r = data.getUint8(i * 4), g = data.getUint8(i * 4 + 1), bl = data.getUint8(i * 4 + 2);
        final y = 0.2126 * r + 0.7152 * g + 0.0722 * bl;
        sum += y;
        sq += y * y;
        n++;
      }
      if (n == 0) return null;
      final mean = sum / n;
      return (mean, math.sqrt(math.max(0, sq / n - mean * mean)));
    });
    if (stats == null) return;
    final (mean, sd) = stats;
    lum = '${mean.toStringAsFixed(0)}/${sd.toStringAsFixed(1)}';
    if (sd < 3) issue(step, 'oyun alanı tek renk (çizilmemiş olabilir) parlaklık=$lum');
  }

  String lum = '-';

  /// Duraklat düğmesi → duraklatma penceresi → Devam et.
  Future<void> pauseResume(String step, {bool backKey = false}) async {
    if (play.evaluate().isEmpty) return;
    if (backKey) {
      await t.binding.handlePopRoute();
    } else {
      final bar = find.descendant(of: play, matching: find.byType(AppBar));
      final btn = find.descendant(of: bar, matching: find.byType(IconButton));
      if (btn.evaluate().isEmpty) {
        issue(step, 'duraklat düğmesi yok');
        return;
      }
      await t.tap(btn.first, warnIfMissed: false);
    }
    await settle(ms: 60);
    check(step);
    if (!await until(pauseDialog, maxMs: 3000)) {
      issue(step, backKey ? 'geri tuşu duraklatma penceresini açmadı' : 'duraklatma penceresi açılmadı');
      closePopups();
      return;
    }
    texts(step);
    final resume = find.descendant(of: pauseDialog, matching: find.byIcon(Icons.play_arrow_rounded));
    if (resume.evaluate().isEmpty) {
      issue(step, '"Devam et" düğmesi yok');
      closePopups();
    } else {
      await t.tap(resume.first, warnIfMissed: false);
    }
    await settle(ms: 60);
    check('$step (devam)');
    if (!await gone(pauseDialog)) issue(step, 'devam sonrası pencere kapanmadı');
    if (play.evaluate().isEmpty) issue(step, 'devam sonrası oyun ekranı yok');
  }

  /// Oyun alanına rastgele dokunuş ve sürüklemeler.
  Future<void> poke(String step, int n) async {
    final r = math.Random(id.hashCode);
    for (var i = 0; i < n; i++) {
      // Tur bittiyse (oyun sayfası kapanıyor/sonuç geliyor) dokunuş durur:
      // sonuç sayfasındaki düğmelere rastgele basılmasın.
      final pe = play.evaluate();
      if (pe.isEmpty || result.evaluate().isNotEmpty) return;
      final route = ModalRoute.of(pe.first);
      if (route == null || !route.isActive) return;
      final rect = t.getRect(play.first);
      final p = Offset(rect.left + rect.width * (0.06 + 0.88 * r.nextDouble()), rect.top + rect.height * (0.16 + 0.80 * r.nextDouble()));
      if (i % 4 == 3) {
        await t.dragFrom(p, Offset((r.nextDouble() - 0.5) * 160, (r.nextDouble() - 0.5) * 160));
      } else {
        await t.tapAt(p);
      }
      await t.pump(const Duration(milliseconds: 90));
      check('$step #$i');
      // Oyunun açtığı pencere (ör. kendi duraklat düğmesi) hemen kapatılır:
      // rastgele dokunuş "Çık"a basıp oyundan çıkmasın.
      if (play.evaluate().isNotEmpty && find.byType(ModalBarrier).evaluate().length > 1) {
        closePopups();
        await t.pump(const Duration(milliseconds: 50));
      }
      if (i % 5 == 4) {
        // Oyun zamanı da ilerlesin (çarpışma, düşme, süre, rakip hamlesi).
        await settle(ms: 40, pumps: 8);
        check('$step #$i');
        if (play.evaluate().isNotEmpty) closePopups();
      }
    }
    await settle(ms: 80, pumps: 4);
    check(step);
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
  });

  final cfg = hub.hubConfig;
  final only = _only.isEmpty ? null : _only.split(',').toSet();
  final games = [for (final g in cfg.allGames) if (only == null || only.contains(g.gameId)) g];
  for (var gi = 0; gi < games.length; gi++) {
    final g = games[gi];
    testWidgets('oyun duman testi: ${g.gameId}', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // Cihaz dili Türkçe: oyunlar da Türkçe açılır.
      tester.platformDispatcher.localeTestValue = const Locale('tr', 'TR');
      tester.platformDispatcher.localesTestValue = const [Locale('tr', 'TR')];
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      _log('DUMAN_BASLA|${g.gameId}');
      final run = _Run(tester, g.gameId);
      _obs.stack.clear();
      final s = (await tester.runAsync(_services))!;
      final design = rdDesignFor(cfg.hubId)!;
      final style = rdLookStyle(design, look.approvedStyle);
      final theme = buildStudioTheme(style.look);
      final origOnError = FlutterError.onError;
      FlutterError.onError = (d) {
        _lastStack = _frames(d.stack);
        origOnError?.call(d);
      };
      await tester.pumpWidget(RepaintBoundary(
        key: _shotKey,
        child: StudioLookScope(
        look: style.look,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: theme,
          themeMode: ThemeMode.dark,
          locale: const Locale('tr'),
          navigatorObservers: [_obs],
          home: ApprovedHubShell(hub: cfg, style: style, services: s, lang: 'tr'),
        ),
      )));
      await run.settle(ms: 300);
      tester.takeException();
      final ctx = tester.element(find.byKey(const ValueKey('rd-shell')));
      var loadMs = -1;

      // 1. Detay
      await tester.runAsync(() => rdDebugOpen(ctx, 'detail', gameId: g.gameId));
      await run.settle(ms: 200);
      run.check('detay');
      final detail = find.byKey(ValueKey('rd-detail-${g.gameId}'));
      if (!await run.until(detail, maxMs: 3000)) {
        run.issue('detay', 'detay sayfası açılmadı');
      } else {
        run.texts('detay');
        final playBtn = find.byKey(const ValueKey('rd-detail-play'));
        if (!await run.reveal(playBtn)) {
          run.issue('detay', '"Oyna" düğmesi yok');
        } else {
          await tester.tap(playBtn.first, warnIfMissed: false);
          await run.settle(ms: 200);
          run.check('seçim');
          // 2. Seçim (mod/zorluk)
          final go = find.byKey(const ValueKey('rd-select-go'));
          if (!await run.until(go, maxMs: 5000)) {
            run.issue('seçim', 'seçim sayfası/başlat düğmesi yok');
          } else {
            run.texts('seçim');
            final sw = Stopwatch()..start();
            await tester.tap(go.first, warnIfMissed: false);
            await run.settle(ms: 100);
            run.check('başlat');
            // 3. Oyun
            loadMs = await run.load('oyun', sw);
            if (loadMs >= 0) {
              run.texts('oyun');
              await run.drawn('ilk kare');
              await run.pauseResume('duraklat');
              await run.pauseResume('geri tuşu', backKey: true);
              await run.poke('dokunuş', 40);
              // 4. Turu bitir (oyun dokunuşlarla bitmediyse)
              if (run.play.evaluate().isNotEmpty) {
                run.closePopups();
                await run.settle(ms: 40, pumps: 2);
                unawaited(playDebugDialog(gi.isEven ? 'finish_win' : 'finish_lose'));
                await run.settle(ms: 200);
                run.check('bitir');
              }
              // 5. Sonuç
              if (!await run.until(run.result, maxMs: 6000)) {
                if (run.play.evaluate().isNotEmpty) {
                  run.issue('sonuç', 'tur bitince sonuç ekranı gelmedi (oyun ekranında kaldı)');
                } else if (find.byKey(const ValueKey('rd-select-go')).evaluate().isNotEmpty) {
                  run.issue('sonuç', 'oyun ekranı sonuçsuz kapandı (seçim sayfasına dönüldü)');
                } else {
                  run.issue('sonuç', 'tur bitince sonuç ekranı gelmedi');
                }
              } else {
                await run.settle(ms: 100);
                run.check('sonuç');
                run.texts('sonuç');
                if (gi.isEven) {
                  // 6a. Yeni oyun / sonraki bölüm → oyun → geri tuşu → Çık → seçim → detay → ana sayfa
                  final next = find.byKey(const ValueKey('rd-result-next'));
                  if (!await run.reveal(next)) {
                    run.issue('sonuç', '"Sonraki/Yeni oyun" düğmesi yok');
                  } else {
                    final sw2 = Stopwatch()..start();
                    await tester.tap(next.first, warnIfMissed: false);
                    await run.settle(ms: 150);
                    run.check('tekrar');
                    if (await run.load('tekrar', sw2) >= 0) {
                      await tester.binding.handlePopRoute();
                      await run.settle(ms: 60);
                      if (await run.until(run.pauseDialog, maxMs: 3000)) {
                        final quit = find.descendant(of: run.pauseDialog, matching: find.byIcon(Icons.exit_to_app_rounded));
                        if (quit.evaluate().isEmpty) {
                          run.issue('çık', '"Çık" düğmesi yok');
                        } else {
                          await tester.tap(quit.first, warnIfMissed: false);
                          await run.settle(ms: 200);
                          run.check('çık');
                          if (!await run.gone(run.play)) run.issue('çık', 'oyundan çıkılamadı');
                          if (find.byKey(const ValueKey('rd-select-go')).evaluate().isEmpty) {
                            run.issue('çık', 'oyundan çıkınca seçim sayfasına dönülmedi');
                          }
                        }
                      } else {
                        run.issue('tekrar', 'geri tuşu duraklatma penceresini açmadı');
                      }
                    }
                  }
                } else {
                  // 6b. Ana menü
                  final home = find.descendant(of: run.result, matching: find.byIcon(Icons.home_rounded));
                  final home2 = find.descendant(of: run.result, matching: find.byIcon(Icons.home_outlined));
                  final h = home.evaluate().isNotEmpty ? home : home2;
                  if (!await run.reveal(h)) {
                    run.issue('sonuç', '"Ana sayfa/Menü" düğmesi yok');
                  } else {
                    await tester.tap(h.first, warnIfMissed: false);
                    await run.settle(ms: 200);
                    run.check('menü');
                    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
                    if (nav.canPop()) run.issue('menü', 'menüye dönünce ana sayfa en üstte değil');
                  }
                }
              }
            }
          }
        }
      }
      // 7. Geri tuşuyla ana sayfaya kadar dönülür; ana sayfada takılma yok.
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      for (var i = 0; i < 6 && nav.canPop(); i++) {
        if (run.play.evaluate().isNotEmpty) {
          // Oyun ekranında geri tuşu çıkmaz, duraklatır.
          await tester.binding.handlePopRoute();
          await run.settle(ms: 60);
          final quit = find.descendant(of: run.pauseDialog, matching: find.byIcon(Icons.exit_to_app_rounded));
          if (quit.evaluate().isNotEmpty) await tester.tap(quit.first, warnIfMissed: false);
        } else {
          await tester.binding.handlePopRoute();
        }
        await run.settle(ms: 120);
        run.check('geri ($i)');
      }
      if (nav.canPop()) run.issue('geri', 'geri tuşuyla ana sayfaya dönülemedi');
      run.check('son');
      await tester.pumpWidget(const SizedBox());
      await run.settle(ms: 50, pumps: 2);
      tester.takeException();
      FlutterError.onError = origOnError;
      if (run.issues.isEmpty) {
        _log('DUMAN|${g.gameId}|TAMAM|yukleme=$loadMs|parlaklik=${run.lum}');
      } else {
        for (final i in run.issues) {
          _log('DUMAN|${g.gameId}|SORUN|$i');
        }
      }
      expect(run.issues, isEmpty, reason: run.issues.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 4)));
  }
}
