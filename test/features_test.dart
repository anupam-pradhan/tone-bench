import 'package:tonebench/models/pro_feature.dart';
import 'package:tonebench/l10n/translations.dart';
import 'package:tonebench/l10n/tr.dart';

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/dsp/audio_clip.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/dsp/echo_bands.dart';
import 'package:tonebench/dsp/peq_optimizer.dart';
import 'package:tonebench/dsp/sweep_check.dart';
import 'package:tonebench/dsp/wav_decoder.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/report_service.dart';
import 'package:tonebench/services/storage_service.dart';
import 'package:tonebench/theme/app_themes.dart';

import 'fake_plugins.dart';

const _rate = 48000;

Float32List _tone(double hz, double seconds, {int rate = _rate, double level = 0.5}) =>
    Float32List.fromList([
      for (int i = 0; i < rate * seconds; i++) level * math.sin(2 * math.pi * hz * i / rate),
    ]);

/// Noise that fades by 60 dB in [rt60] seconds, over a steady floor.
Float64List _decayingNoise(double rt60, {double floor = 0}) {
  final random = math.Random(7);
  final ir = Float64List(32768);
  for (int i = 240; i < ir.length; i++) {
    final t = (i - 240) / _rate;
    ir[i] =
        (random.nextDouble() * 2 - 1) * math.pow(10, -3 * t / rt60) * 0.5 +
        (random.nextDouble() * 2 - 1) * floor;
  }
  ir[240] = 1;
  return ir;
}

MeasurementCurve _curve(double Function(double hz) level, {Float64List? snr}) {
  final f = Float64List.fromList([for (int i = 0; i < 320; i++) 20.0 * math.pow(1000, i / 319)]);
  return MeasurementCurve(
    id: 'c',
    name: 'Desk',
    timestamp: DateTime(2026),
    colorValue: 0xFF00FF00,
    frequencies: f,
    magnitudesDb: Float64List.fromList([for (final x in f) level(x)]),
    snrDb: snr,
  );
}

double _bump(double hz) => 8 * math.exp(-math.pow(math.log(hz / 80) / 0.2, 2).toDouble());

void main() {
  _translationTests();
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => DspEngine.customTarget = null);

  group('Echo time by pitch', () {
    for (final rt60 in [0.25, 0.5, 0.9]) {
      test('finds an echo of $rt60 s', () {
        final bands = EchoBands.analyze(_decayingNoise(rt60), _rate);
        for (final b in bands.where((b) => b.centerHz >= 500)) {
          expect(b.seconds, isNotNull, reason: '${b.centerHz} Hz');
          expect(b.seconds!, closeTo(rt60, rt60 * 0.2), reason: '${b.centerHz} Hz');
        }
      });
    }

    test('gives no number when noise hides the echo', () {
      final bands = EchoBands.analyze(_decayingNoise(0.5, floor: 0.05), _rate);
      expect(bands.map((b) => b.seconds), everyElement(isNull));
    });
  });

  test('sweep certainty drops only where the room is noisy', () {
    final random = math.Random(3);
    // Loud 100 Hz hum and a faint hiss in the room.
    double room(int i) =>
        0.05 * math.sin(2 * math.pi * 100 * i / _rate) + (random.nextDouble() - 0.5) * 1e-4;
    final noise = Float64List.fromList([for (int i = 0; i < 24000; i++) room(i)]);
    final recorded = Float64List.fromList([
      for (int i = 0; i < _rate * 3; i++)
        room(i) +
            0.02 *
                math.sin(
                  2 * math.pi * 20 * 3 / math.log(1000) * (math.pow(1000, i / _rate / 3) - 1),
                ),
    ]);
    final snr = SweepCheck.signalToNoise(
      recorded: recorded,
      noise: noise,
      frequencies: Float64List.fromList([100, 1000, 5000]),
      sampleRate: _rate,
      irLength: 32768,
    );
    expect(snr[0], lessThan(MeasurementCurve.reliableSnrDb));
    expect(snr[1], greaterThan(30));
    expect(snr[2], greaterThan(30));
  });

  group('Automatic EQ', () {
    test('cuts a bass peak', () {
      final bands = PeqOptimizer.computeAutoPeq(curve: _curve(_bump));
      expect(bands.first.frequencyHz, closeTo(80, 4));
      expect(bands.first.gainDb, lessThan(-5));
    });

    test('leaves uncertain parts alone', () {
      final noisy = Float64List(320); // 0 dB above the noise everywhere
      expect(PeqOptimizer.computeAutoPeq(curve: _curve(_bump, snr: noisy)), isEmpty);
    });

    test('follows the target line the user loaded', () {
      DspEngine.customTarget = CalibrationProfile(
        name: 'own',
        frequencies: _curve(_bump).frequencies,
        offsetsDb: _curve(_bump).magnitudesDb,
      );
      // The room already matches this target, so nothing needs to change.
      expect(
        PeqOptimizer.computeAutoPeq(curve: _curve(_bump), target: TargetCurveType.custom),
        isEmpty,
      );
    });

    test('the convolution file does the same as the bands', () {
      const bands = [
        PeqFilterBand(index: 1, frequencyHz: 80, gainDb: -8, q: 5.5, targetDeltaDb: 8),
        PeqFilterBand(index: 2, frequencyHz: 300, gainDb: 3, q: 2.2, targetDeltaDb: -5),
      ];
      final wav = WavDecoder.decode(PeqOptimizer.convolutionWav(bands, sampleRate: 44100))!;
      expect(wav.sampleRate, 44100);
      expect(wav.bitsPerSample, 32);
      for (final hz in [80.0, 300.0, 5000.0]) {
        double re = 0, im = 0;
        for (int i = 0; i < wav.monoSamples.length; i++) {
          re += wav.monoSamples[i] * math.cos(2 * math.pi * hz * i / 44100);
          im += wav.monoSamples[i] * math.sin(2 * math.pi * hz * i / 44100);
        }
        final db = 10 * math.log(re * re + im * im) / math.ln10;
        final expected =
            PeqOptimizer.responseDb(bands, hz, sampleRate: 44100) + PeqOptimizer.preampDb(bands);
        expect(db, closeTo(expected, 0.1), reason: '$hz Hz');
      }
      expect(PeqOptimizer.preampDb(bands), closeTo(-3, 0.3));
    });
  });

  group('Clips', () {
    test('changing the sample rate keeps the tone and its level', () {
      final out = AudioClip.resample(_tone(1000, 1, rate: 44100), 44100, _rate);
      final s = AudioClip(name: 't', samples: out).summarize();
      expect(s.strongest.frequency, closeTo(1000, 2));
      expect(s.levelDb, closeTo(-9.03, 0.1));
    });

    test('tones above the new range are removed, not folded down', () {
      final out = AudioClip.resample(_tone(30000, 0.5, rate: 96000), 96000, _rate);
      expect(AudioClip(name: 't', samples: out).summarize().levelDb, lessThan(-50));
    });

    test('a saved clip opens again unchanged', () {
      final clip = AudioClip(name: 't', samples: _tone(440, 0.5));
      final back = WavDecoder.decode(clip.toWav())!;
      expect(back.monoSamples.length, clip.samples.length);
      expect(back.monoSamples[1234], closeTo(clip.samples[1234], 1e-4));
    });

    test('replay shows the clip, is not called a demo, and returns to live sound', () async {
      installFakeAudioPlugins();
      SharedPreferences.setMockInitialValues({});
      await StorageService.saveSettings(
        const AppSettings(hasSeenOnboarding: true, useDemoMode: true),
      );
      final engine = AudioEngine();
      await engine.initialize();
      expect(engine.isDemoActive, isTrue);
      await engine.openClip(AudioClip(name: 'tone', samples: _tone(2000, 0.8)));
      expect(engine.isReplaying, isTrue);
      expect(engine.isDemoActive, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(engine.dominantPeak.frequency, closeTo(2000, 5));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(engine.isPaused, isTrue, reason: 'it stops at the end');
      await engine.closeReplay();
      expect(engine.isDemoActive, isTrue);
      expect(engine.clip, isNull);
      engine.dispose();
    });
  });

  test('a microphone correction file is subtracted', () {
    // The file says that this microphone reads 6 dB too loud.
    final cal = CalibrationProfile(
      name: 'mic',
      frequencies: Float64List.fromList([20, 20000]),
      offsetsDb: Float64List.fromList([6, 6]),
    );
    final frame = Float64List.fromList(_tone(1000, 0.1).sublist(0, 4096));
    double top(CalibrationProfile? c) => DspEngine.computeMagnitudeDb(
      samples: frame,
      fftSize: 4096,
      sampleRate: _rate,
      windowType: WindowType.hann,
      weighting: FrequencyWeighting.z,
      calibration: c,
    ).reduce(math.max);
    expect(top(null) - top(cal), closeTo(6, 0.01));
  });

  testWidgets('the PDF report builds, also with names in Hindi', (tester) async {
    await tester.runAsync(() async {
      final bytes = await ReportService.build(
        curves: [_curve(_bump)..name = 'बैठक कक्ष', _curve((_) => 0)],
        project: MeasurementProject(id: 'p', name: 'Living room', createdAt: DateTime(2026)),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(10000));
    });
  });

  test('settings and certainty survive saving', () {
    const s = AppSettings(rawMicrophone: false, legendX: 0.2, legendY: 0.4, shadeUnreliable: false);
    final back = AppSettings.fromJson(s.toJson());
    expect(back.rawMicrophone, isFalse);
    expect(back.legendX, 0.2);
    expect(back.shadeUnreliable, isFalse);
    expect(back.withLegendCorner(LegendPosition.topLeft).legendX, isNull);
    final curve = MeasurementCurve.fromJson(
      _curve(_bump, snr: Float64List(320)..fillRange(0, 320, 25)).toJson(),
    );
    expect(curve.snrDb!.first, 25);
  });

  test('text stands out from its background in every theme', () {
    double contrast(a, b) {
      final l = [a.computeLuminance() as double, b.computeLuminance() as double]..sort();
      return (l[1] + 0.05) / (l[0] + 0.05);
    }

    for (final t in AppThemes.presets) {
      for (final (name, colour) in [
        ('main', t.textPrimary),
        ('second', t.textSecondary),
        ('muted', t.textMuted),
        ('accent', t.primary),
        ('warning', t.warning),
        ('danger', t.danger),
      ]) {
        expect(
          contrast(colour, t.surfaceElevated),
          greaterThanOrEqualTo(4.5),
          reason: '${t.name}, $name',
        );
      }
    }
  });
}

/// Every translation keeps the English markers and is complete.
void _translationTests() {
  test('all languages translate every text', () {
    final keys = translations['hi']!.keys.toSet();
    for (final language in AppLanguage.supported.skip(1)) {
      final texts = translations[language.code]!;
      expect(texts.keys.toSet(), keys, reason: language.code);
      for (final MapEntry(key: english, value: text) in texts.entries) {
        Set<String> markers(String s) => RegExp(r'\{\w+\}').allMatches(s).map((m) => m[0]!).toSet();
        expect(text.trim(), isNotEmpty, reason: english);
        expect(markers(text), markers(english), reason: '${language.code}: $english');
      }
    }
  });

  test('every text in the code has a translation', () {
    final known = translations['hi']!;
    final call = RegExp(
      r"\btr\(\s*((?:(?:'(?:[^'\\]|\\.)*'|"
      r'"(?:[^"\\]|\\.)*")\s*)+)',
    );
    final piece = RegExp(
      r"'((?:[^'\\]|\\.)*)'|"
      r'"((?:[^"\\]|\\.)*)"',
    );
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('l10n')) continue;
      for (final m in call.allMatches(f.readAsStringSync())) {
        final text = piece
            .allMatches(m[1]!)
            .map((p) => p[1] ?? p[2]!)
            .join()
            .replaceAll(r"\'", "'");
        if (!known.containsKey(text)) missing.add('${f.path}: $text');
      }
    }
    for (final f in ProFeature.values) {
      if (!known.containsKey(f.title)) missing.add(f.title);
      if (!known.containsKey(f.description)) missing.add(f.description);
    }
    expect(missing, isEmpty);
  });
}
