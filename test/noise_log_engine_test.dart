import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/services/storage_service.dart';

import 'fake_plugins.dart';

double _tone(double t) => 0.3 * math.sin(2 * math.pi * 1000 * t);

/// Runs [body] with a real clock and a microphone that hears [_tone].
Future<void> _withMicrophone(
  WidgetTester tester,
  Future<void> Function(AudioEngine engine, SessionLogger logger) body,
) async {
  installFakeMicrophone();
  addTearDown(() => microphoneHears = null);
  SharedPreferences.setMockInitialValues({});
  microphoneHears = _tone;
  await tester.runAsync(() async {
    await StorageService.saveSettings(AppSettings(hasSeenOnboarding: true, fftSize: 1024));
    final logger = SessionLogger();
    final engine = AudioEngine()..sessionLogger = logger;
    await engine.initialize();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await body(engine, logger);
    await engine.stop();
    engine.dispose();
  });
}

Future<double> _logLevel(AudioEngine engine) async {
  expect(await engine.startNoiseLog(limitDb: 60), isTrue);
  await engine.handleLifecycleChange(true);
  await Future<void>.delayed(const Duration(milliseconds: 3400));
  return (await engine.stopNoiseLog())!.stats.leqDb;
}

void main() {
  testWidgets('short bangs between two steps still count in the background', (tester) async {
    await _withMicrophone(tester, (engine, logger) async {
      final steady = await _logLevel(engine);
      // On for a quarter of the time, so a quarter of the energy: 6 dB less.
      microphoneHears = (t) => t % 0.1 < 0.025 ? _tone(t) : 0;
      await Future<void>.delayed(const Duration(milliseconds: 800));
      final bangs = await _logLevel(engine);
      expect(steady - bangs, closeTo(6, 1.5));
    });
  });

  testWidgets('nothing takes the microphone away from a running log', (tester) async {
    await _withMicrophone(tester, (engine, logger) async {
      expect(await engine.startNoiseLog(limitDb: 60), isTrue);
      engine.togglePause();
      expect(engine.isPaused, isFalse);
      engine.updateSettings(engine.settings.copyWith(useDemoMode: true));
      expect(engine.isDemoActive, isFalse);
      engine.startRecording();
      expect(engine.isRecordingClip, isFalse);
      await engine.stopNoiseLog();
      engine.togglePause();
      expect(engine.isPaused, isTrue);
    });
  });
}
