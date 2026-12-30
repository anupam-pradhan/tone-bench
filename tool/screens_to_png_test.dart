// ignore_for_file: invalid_use_of_visible_for_testing_member
// Draws the main screens to PNG files, for checking the design and for the
// store pictures. Not part of the normal tests. Run it with:
//   SHOTS_DIR=/some/folder flutter test tool/screens_to_png_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/dsp/noise_stats.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/home_screen.dart';
import 'package:tonebench/screens/onboarding_screen.dart';
import 'package:tonebench/screens/pro_page.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/services/storage_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/noise_log_view.dart';

import '../test/fake_plugins.dart';

final _out = Directory(Platform.environment['SHOTS_DIR'] ?? 'build/shots');
final _paper = GlobalKey();

Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

SplSessionRecord _nightLog() {
  final r = math.Random(7);
  final entries = [
    for (int i = 0; i < 2400; i++)
      () {
        final bark = (i > 700 && i < 760) || (i > 1500 && i < 1530) || i % 611 < 4;
        final base = 34 + 5 * math.sin(i / 260) + r.nextDouble() * 3;
        final db = bark ? 62 + r.nextDouble() * 12 : base;
        return SplLogEntry(
          span: LevelSpan(startSec: i * 12.0, seconds: 12, db: db, peakDb: db + 3),
          dominantHz: 200,
        );
      }(),
  ];
  return SplSessionRecord(
    id: 'log_1',
    name: 'Bedroom at night',
    note: 'Bass music from upstairs. Phone on the bedside table.',
    startedAt: DateTime(2026, 12, 27, 23, 4),
    durationSec: 28800,
    weighting: 'A',
    limitDb: 60,
    entries: entries,
    marks: const [
      NoiseMark(sec: 8520, what: 'Music'),
      NoiseMark(sec: 18060, what: 'Voices'),
    ],
  );
}

/// A made-up room, so that the pictures do not show an empty chart.
Future<void> _saveSampleRoom() async {
  final maker = AudioEngine();
  await maker.initialize();
  maker.updateSettings(maker.settings.copyWith(useDemoMode: true));
  await Future<void>.delayed(const Duration(milliseconds: 300));
  await maker.runSineSweep();
  final room = maker.savedCurves.first.toJson()
    ..['name'] = 'Living room'
    ..['sourceLabel'] = MeasurementCurve.sourceSweep;
  maker.updateSettings(maker.settings.copyWith(useDemoMode: false));
  await maker.stop();
  await StorageService.saveCurves([MeasurementCurve.fromJson(room)]);
}

void main() {
  testWidgets('draw the screens', (tester) async {
    const ratio = 2.625;
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = ratio;
    tester.view.padding = const FakeViewPadding(top: 34 * ratio);
    tester.view.viewPadding = const FakeViewPadding(top: 34 * ratio);
    addTearDown(tester.view.reset);
    installFakeMicrophone();
    SharedPreferences.setMockInitialValues({});
    final themeId = Platform.environment['SHOTS_THEME'] ?? 'workbench';
    await StorageService.saveSettings(
      AppSettings(hasSeenOnboarding: true, sweepDurationSec: 1, themeId: themeId),
    );
    late final AudioEngine engine;
    final billing = BillingService(startAsPro: true);
    final logger = SessionLogger();
    await tester.runAsync(() async {
      // Made in here because it waits for real time.
      await _loadFonts();
      _out.createSync(recursive: true);
      await _saveSampleRoom();
      engine = AudioEngine()..sessionLogger = logger;
      await engine.initialize();
      engine.savedCurves.first.visible = false;
    });
    final t = AppThemes.byId(themeId);

    Future<void> show(Widget page) => tester.pumpWidget(
      RepaintBoundary(
        key: _paper,
        child: MaterialApp(
          key: ValueKey(page.runtimeType),
          debugShowCheckedModeBanner: false,
          theme: t.toThemeData(),
          home: page,
        ),
      ),
    );

    Future<void> settle([int listenMs = 0]) async {
      if (listenMs > 0) {
        await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: listenMs)));
      }
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    /// Lets sound and drawing go on together for some seconds.
    Future<void> listen(int seconds) async {
      for (int i = 0; i < seconds * 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shoot(String name) async {
      final box = _paper.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await box.toImage(pixelRatio: ratio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${_out.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await show(HomeScreen(engine: engine, billing: billing, sessionLogger: logger));
    // The waterfall draws itself in real time.
    await settle();
    await tester.tap(find.text('Sound').last);
    await listen(7);
    await shoot('sound');
    engine.savedCurves.first.visible = true;

    Future<void> tab(HomeTab tab) async {
      await tester.tap(find.text(tab.label).last);
      await settle(300);
    }

    await tab(HomeTab.room);
    await shoot('room');
    await tester.tap(find.text('Echoes').first);
    await settle();
    await shoot('echoes');
    await tab(HomeTab.meter);
    await shoot('meter');
    await tab(HomeTab.generator);
    await shoot('generator');
    await tab(HomeTab.tools);
    await shoot('tools');

    Future<void> tool(String title, String name, [int listenMs = 300]) async {
      await tester.scrollUntilVisible(
        find.text(title),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(title));
      await settle(listenMs);
      await listen(listenMs ~/ 1000);
      await shoot(name);
      await tester.tap(find.byType(BackButton));
      await settle();
    }

    await tool('Noise log', 'noise_log_start');
    microphoneHears = (s) =>
        0.05 * math.sin(2 * math.pi * 110.1 * s) + 0.09 * math.sin(4 * math.pi * 110.1 * s);
    await tester.scrollUntilVisible(
      find.text('Tuner'),
      -120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Tuner'));
    await settle(500);
    await tester.tap(find.text('Guitar'));
    await settle(900);
    await shoot('tuner');
    await tester.tap(find.byType(BackButton));
    await settle();
    microphoneHears = (s) => 0.3 * math.sin(2 * math.pi * 2520 * s);
    await tool('Feedback finder', 'feedback', 4000);
    microphoneHears = null;
    await tool('Match speakers', 'match');
    await tool('31 bands', 'bands');

    await tester.tap(find.byTooltip('Settings'));
    await settle();
    await shoot('settings');

    final saved = _nightLog();
    SharedPreferences.setMockInitialValues({
      'tonebench_noise_logs_v2': jsonEncode([saved.toJson()]),
    });
    await tester.runAsync(logger.initialize);
    await show(NoiseLogPage(logger: logger, id: saved.id, theme: t));
    await settle();
    await shoot('noise_log');
    await show(ProPage(billing: BillingService(), engine: engine));
    await settle();
    await shoot('pro');
    await show(OnboardingScreen(theme: t, onGetStarted: () {}));
    await settle();
    await shoot('onboarding');

    await tester.runAsync(engine.stop);
    await tester.pumpWidget(const SizedBox());
    engine.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
