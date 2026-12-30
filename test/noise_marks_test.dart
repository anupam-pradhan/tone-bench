import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/home_screen.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/noise_report.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/services/storage_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/meter_panel.dart';
import 'package:tonebench/widgets/noise_log_view.dart';

import 'fake_plugins.dart';

void _hear(SessionLogger logger) {
  for (int i = 0; i < 60; i++) {
    logger.recordSample(splDb: 50, peakDb: 55, dominantHz: 100, atSec: i.toDouble());
  }
}

/// Answers the first question about a shortcut with [name].
void _startFromShortcut(String name) {
  String? waiting = name;
  final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('com.tonebench.app/device');
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method != 'takeShortcut') return null;
    final name = waiting;
    waiting = null;
    return name;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AudioEngine> demoEngine(WidgetTester tester) async {
    installFakeAudioPlugins();
    late AudioEngine engine;
    await tester.runAsync(() async {
      await StorageService.saveSettings(AppSettings(hasSeenOnboarding: true, useDemoMode: true));
      engine = AudioEngine();
      await engine.initialize();
    });
    return engine;
  }

  test('a noted moment is saved, shared and can be removed', () async {
    final logger = SessionLogger()..addMark('Dog');
    logger.startSession();
    _hear(logger);
    logger
      ..addMark('Music', atSec: 12)
      ..addMark('Voices', atSec: 40);
    final saved = (await logger.stopAndSave())!;
    expect([for (final m in saved.marks) m.what], ['Music', 'Voices']);
    expect(saved.toCsv(), contains(': Music\n'));

    final again = SessionLogger();
    await again.initialize();
    expect(again.sessions.single.marks.first.sec, 12);
    await again.removeMark(saved.id, again.sessions.single.marks.first);
    expect(again.sessions.single.marks.single.what, 'Voices');

    logger.startSession();
    _hear(logger);
    expect(logger.active!.marks, isEmpty);
  });

  testWidgets('one tap notes a sound, and the log page and report show it', (tester) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final engine = await demoEngine(tester);
    final logger = SessionLogger()..startSession();
    _hear(logger);
    final theme = AppThemes.byId('workbench');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoiseLogView(engine: engine, logger: logger, theme: theme),
        ),
      ),
    );
    await tester.tap(find.text('Footsteps'));
    await tester.pump();
    expect(logger.active!.marks.single.what, 'Footsteps');
    expect(find.textContaining('Footsteps noted at'), findsOneWidget);

    final saved = (await logger.stopAndSave())!;
    await tester.pumpWidget(
      MaterialApp(
        home: NoiseLogPage(logger: logger, id: saved.id, theme: theme),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What you heard'), findsOneWidget);
    await tester.runAsync(() async => expect(await NoiseReport.build(saved), isNotEmpty));

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(find.text('What you heard'), findsNothing);
    await tester.runAsync(engine.stop);
  });

  testWidgets('the app starts on the meter and a shortcut opens its tool', (tester) async {
    final engine = await demoEngine(tester);
    _startFromShortcut('tuner');
    Widget app() => MaterialApp(
      theme: AppThemes.byId('workbench').toThemeData(),
      home: HomeScreen(engine: engine, billing: BillingService(), sessionLogger: SessionLogger()),
    );
    await tester.pumpWidget(app());
    expect(find.byType(MeterPanel), findsOneWidget);
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Concert pitch (A4)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(engine.stop);
  });
}
