import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/dsp/acoustics_lab.dart';
import 'package:tonebench/dsp/peq_optimizer.dart';
import 'package:tonebench/dsp/signal_generator.dart';
import 'package:tonebench/dsp/wav_decoder.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/onboarding_screen.dart';
import 'package:tonebench/theme/app_themes.dart';

void main() {
  test('Room Mode calculator computes axial modes and Schroeder frequency', () {
    final modes = AcousticsLab.computeRoomModes(
      lengthM: 5.0,
      widthM: 4.0,
      heightM: 2.7,
      maxFreqHz: 200,
    );
    expect(modes, isNotEmpty);
    final firstAxialLength = modes.firstWhere((m) => m.nx == 1 && m.ny == 0 && m.nz == 0);
    expect(firstAxialLength.frequencyHz, closeTo(34.3, 0.2));
    final schr = AcousticsLab.schroederFrequencyHz(lengthM: 5.0, widthM: 4.0, heightM: 2.7);
    expect(schr, greaterThan(100));
    expect(schr, lessThan(300));
  });

  testWidgets('Welcome explains the microphone, then starts once', (tester) async {
    var starts = 0;
    final theme = AppThemes.byId('workbench');
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.toThemeData(),
        home: OnboardingScreen(theme: theme, onGetStarted: () => starts++),
      ),
    );
    expect(find.textContaining('never uploaded', skipOffstage: false), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.tap(find.text('Start'));
    expect(starts, 1);
  });

  test('WavDecoder decodes generated stereo 16-bit PCM WAV accurately', () {
    final sweep = SignalGenerator.generateLogSweep(durationSec: 0.5, sampleRate: 48000);
    final decoded = WavDecoder.decode(sweep.wavBytes);
    expect(decoded, isNotNull);
    expect(decoded!.sampleRate, 48000);
    expect(decoded.channels, 2);
    expect(decoded.bitsPerSample, 16);
    expect(decoded.monoSamples.length, greaterThan(20000));
  });

  test('PeqOptimizer generates Equalizer APO cuts for room peaks', () {
    final freqs = Float64List.fromList([30, 50, 68, 90, 140, 250, 500, 1000, 2000]);
    final mags = Float64List.fromList([-20, -19, -9, -18, -19, -18, -18, -18, -18]);
    final curve = MeasurementCurve(
      id: 't1',
      name: 'Test Room',
      timestamp: DateTime.now(),
      colorValue: 0xFF22D3EE,
      frequencies: freqs,
      magnitudesDb: mags,
    );
    final bands = PeqOptimizer.computeAutoPeq(curve: curve);
    expect(bands, isNotEmpty);
    final cfg = PeqOptimizer.formatEqualizerApoConfig('Test Room', bands);
    expect(cfg, contains('Filter 1: ON PK'));
  });
}
