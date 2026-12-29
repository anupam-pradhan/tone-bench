import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spectral_scan_pro/dsp/acoustics_lab.dart';
import 'package:spectral_scan_pro/dsp/peq_optimizer.dart';
import 'package:spectral_scan_pro/dsp/signal_generator.dart';
import 'package:spectral_scan_pro/dsp/wav_decoder.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/screens/home_screen.dart';
import 'package:spectral_scan_pro/screens/onboarding_screen.dart';
import 'package:spectral_scan_pro/services/ad_service.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/services/billing_service.dart';
import 'package:spectral_scan_pro/services/session_logger.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

void main() {
  test('Room Mode calculator computes axial modes and Schroeder frequency', () {
    final modes = AcousticsLab.computeRoomModes(
      lengthM: 5.0,
      widthM: 4.0,
      heightM: 2.7,
      maxFreqHz: 200,
    );
    expect(modes, isNotEmpty);
    final firstAxialLength = modes.firstWhere(
      (m) => m.nx == 1 && m.ny == 0 && m.nz == 0,
    );
    expect(firstAxialLength.frequencyHz, closeTo(34.3, 0.2));
    final schr = AcousticsLab.schroederFrequencyHz(
      lengthM: 5.0,
      widthM: 4.0,
      heightM: 2.7,
    );
    expect(schr, greaterThan(100));
    expect(schr, lessThan(300));
  });

  test('AdService unlocks same-day ad-free Pro pass after exactly 3 videos', () async {
    SharedPreferences.setMockInitialValues({});
    final ads = AdService();
    expect(ads.isDayPassActive, isFalse);
    expect(ads.videosRemaining, 3);

    await ads.recordVideoCompleted();
    expect(ads.videosWatchedToday, 1);
    expect(ads.isDayPassActive, isFalse);

    await ads.recordVideoCompleted();
    expect(ads.videosWatchedToday, 2);
    expect(ads.isDayPassActive, isFalse);

    await ads.recordVideoCompleted();
    expect(ads.videosWatchedToday, 3);
    expect(ads.isDayPassActive, isTrue);
    expect(ads.videosRemaining, 0);

    await ads.resetDayPassForQa();
    expect(ads.isDayPassActive, isFalse);
    ads.dispose();
  });

  testWidgets('OnboardingScreen displays hero value props and launches cleanly', (tester) async {
    bool launched = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.byId('obsidian_cyan').toThemeData(),
        home: OnboardingScreen(
          theme: AppThemes.byId('obsidian_cyan'),
          onGetStarted: () => launched = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Launch Audio Studio'), findsOneWidget);
    await tester.tap(find.text('Launch Audio Studio'));
    await tester.pump();
    expect(launched, isTrue);
  });

  testWidgets('HomeScreen renders all 7 studio modes, Scope, and Acoustics Lab cleanly', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final engine = AudioEngine();
    final ads = AdService();
    final billing = BillingService();
    final logger = SessionLogger();
    engine.sessionLogger = logger;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.byId('obsidian_cyan').toThemeData(),
        home: HomeScreen(
          engine: engine,
          adService: ads,
          billingService: billing,
          sessionLogger: logger,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    for (final label in ['RTA', 'Waterfall', 'Scope', 'Sweep', 'Impulse', 'Meter', 'Lab']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('Scope'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('TRIG: RISE'), findsOneWidget);

    await tester.tap(find.text('Lab'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Room Modes'), findsOneWidget);
    expect(find.text('Auto-PEQ'), findsOneWidget);
    expect(find.text('THD & SINAD'), findsOneWidget);
    expect(find.text('1/3-Oct Table'), findsOneWidget);
    expect(find.text('Noise Log'), findsOneWidget);
    expect(find.text('WAV Analyzer'), findsOneWidget);

    await tester.tap(find.text('Meter'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pitch & Hum Detector'), findsOneWidget);
    expect(find.text('60s Exposure History'), findsOneWidget);

    engine.dispose();
    ads.dispose();
    billing.dispose();
    logger.dispose();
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
