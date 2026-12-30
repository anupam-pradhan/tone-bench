import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/models/pro_feature.dart';
import 'package:tonebench/screens/home_screen.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/services/storage_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/tool_view.dart';

import 'fake_plugins.dart';

/// Opens the app in demo mode at a given window size.
class _App {
  _App(this.tester);
  final WidgetTester tester;
  late final AudioEngine engine;
  late final BillingService billing;
  late final SessionLogger logger;

  Future<void> open({
    Size size = const Size(360, 640),
    double textScale = 1,
    bool pro = false,
    String language = 'en',
    bool sweep = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => AppLanguage.current = 'en');
    installFakeAudioPlugins();
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current = language;
    await StorageService.saveSettings(
      AppSettings(
        hasSeenOnboarding: true,
        useDemoMode: true,
        languageCode: language,
        sweepDurationSec: 1,
      ),
    );
    await tester.runAsync(() async {
      engine = AudioEngine();
      billing = BillingService(startAsPro: pro);
      logger = SessionLogger();
      await engine.initialize();
      if (sweep) {
        await engine.runSineSweep();
        await engine.runSineSweep();
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.byId('workbench').toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: HomeScreen(engine: engine, billing: billing, sessionLogger: logger),
      ),
    );
    await settle();
  }

  Future<void> settle() async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 900));
  }

  Future<void> tab(HomeTab tab) async {
    await tester.tap(find.text(tr(tab.label)).last);
    await settle();
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await settle();
    await tester.tap(finder);
    await settle();
  }

  Future<void> back() async {
    await tester.tap(find.byType(BackButton));
    await settle();
  }

  Future<void> close() async {
    await tester.runAsync(engine.stop);
    await tester.pumpWidget(const SizedBox());
    engine.dispose();
    billing.dispose();
    logger.dispose();
  }
}

/// Visits every tab and page. A widget that does not fit fails the test.
Future<void> _visitEverything(_App app) async {
  final tester = app.tester;
  await app.tab(HomeTab.sound);
  for (final view in SoundView.values) {
    await app.tap(find.text(tr(view.label)).first);
  }
  await app.tap(find.text(tr(SoundView.spectrum.label)).first);
  await app.tap(find.text(tr('Measurements')).last);
  await app.back();
  await app.tab(HomeTab.room);
  if (app.engine.activeImpulseCurve != null) {
    await app.tap(find.text(tr('Echoes')).first);
    await app.tap(find.text(tr('Echo time by pitch')));
    await app.back();
  }
  await app.tab(HomeTab.meter);
  await app.tab(HomeTab.generator);
  await app.tab(HomeTab.tools);
  for (final tool in LabTool.values) {
    final title = find.text(tr(tool.title));
    await tester.scrollUntilVisible(title, 120, scrollable: find.byType(Scrollable).last);
    await app.tap(title);
    await app.back();
  }
  await tester.tap(find.byTooltip(tr('Settings')));
  await app.settle();
  await app.back();
}

void main() {
  for (final (name, size, scale) in [
    ('a small phone', const Size(320, 568), 1.0),
    ('a small phone with large text', const Size(360, 640), 1.3),
    ('a phone on its side', const Size(780, 360), 1.0),
    ('a tablet', const Size(1000, 1300), 1.0),
  ]) {
    testWidgets('every screen fits on $name', (tester) async {
      final app = _App(tester);
      await app.open(size: size, textScale: scale, pro: true, sweep: true);
      await _visitEverything(app);
      await app.close();
    });
  }

  for (final language in AppLanguage.supported.skip(1)) {
    testWidgets('every screen fits in ${language.nativeName}', (tester) async {
      final app = _App(tester);
      await app.open(language: language.code, pro: true, sweep: true);
      await _visitEverything(app);
      await app.close();
    });
  }

  testWidgets('locked features open the Pro page, which lists all of them', (tester) async {
    final app = _App(tester);
    await app.open(sweep: true);
    expect(find.text('Get Pro'), findsOneWidget);
    await app.tab(HomeTab.sound);

    await app.tap(find.text('Record'));
    expect(find.text('ToneBench Pro'), findsOneWidget);
    for (final feature in ProFeature.values) {
      await tester.scrollUntilVisible(
        find.text(feature.title),
        80,
        scrollable: find.byType(Scrollable).last,
      );
    }
    expect(app.engine.isRecordingClip, isFalse);
    await app.back();

    await app.tab(HomeTab.tools);
    await tester.scrollUntilVisible(
      find.text('Automatic EQ'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await app.tap(find.text('Automatic EQ'));
    expect(find.text('ToneBench Pro'), findsOneWidget);
    await app.close();
  });

  testWidgets('demo sound is always labelled', (tester) async {
    final app = _App(tester);
    await app.open();
    for (final tab in HomeTab.values) {
      await app.tab(tab);
      expect(find.textContaining('Not real'), findsWidgets, reason: tab.name);
    }
    await app.close();
  });

  testWidgets('full screen hides the controls and Back brings them back', (tester) async {
    final app = _App(tester);
    await app.open();
    await app.tab(HomeTab.sound);
    await app.tap(find.text('Full screen'));
    expect(find.text('Generator'), findsNothing);
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(find.text('Generator'), findsOneWidget);
    await app.close();
  });

  testWidgets('chart labels can be dragged and stay there', (tester) async {
    final app = _App(tester);
    await app.open(sweep: true);
    await app.tab(HomeTab.room);
    final label = find.text(app.engine.savedCurves.first.name).last;
    final before = tester.getTopLeft(label);
    await tester.drag(label, const Offset(-60, 50));
    await app.settle();
    expect(tester.getTopLeft(label).dx, lessThan(before.dx - 30));
    expect(app.engine.settings.legendX, isNotNull);
    await app.close();
  });
}
