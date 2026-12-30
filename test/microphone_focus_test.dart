import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/storage_service.dart';

import 'fake_plugins.dart';

void main() {
  testWidgets('the microphone keeps listening while a sweep or another app plays', (tester) async {
    installFakeMicrophone();
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await StorageService.saveSettings(AppSettings(hasSeenOnboarding: true));
      final engine = AudioEngine();
      await engine.initialize();
      await engine.stop();
      engine.dispose();
    });

    expect(lastMicrophoneConfig?['audioInterruption'], AudioInterruptionMode.none.index);
  });
}
