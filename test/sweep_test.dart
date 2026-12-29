import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/dsp/curve_math.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/dsp/signal_generator.dart';
import 'package:tonebench/dsp/sweep_check.dart';
import 'package:tonebench/dsp/wav_decoder.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/storage_service.dart';

import 'fake_plugins.dart';

const rate = 48000;

Float64List noise(int n, double level, {int seed = 1}) {
  final r = math.Random(seed);
  return Float64List.fromList(List.generate(n, (_) => (r.nextDouble() * 2 - 1) * level));
}

/// A sweep as a microphone would hear it: delayed, scaled, with echoes and noise.
Float64List heard(
  GeneratedSweep sweep, {
  double level = 0.3,
  double noiseLevel = 0.001,
  double delaySec = 0.4,
  double seconds = 4.3,
}) {
  final dry = WavDecoder.decode(sweep.wavBytes)!.monoSamples;
  final out = noise((rate * seconds).round(), noiseLevel);
  for (final (d, g) in [(0.0, 1.0), (0.009, 0.35), (0.021, 0.2)]) {
    final offset = ((delaySec + d) * rate).round();
    for (int i = 0; i < dry.length && i + offset < out.length; i++) {
      out[i + offset] += dry[i] * level * g;
    }
  }
  for (int i = 0; i < out.length; i++) {
    out[i] = out[i].clamp(-1.0, 1.0);
  }
  return out;
}

MeasurementCurve curve(String id, double db, {String source = MeasurementCurve.sourceSweep}) =>
    MeasurementCurve(
      id: id,
      name: id,
      timestamp: DateTime(2026),
      colorValue: 0xFFFFFFFF,
      frequencies: Float64List.fromList([20, 200, 2000, 20000]),
      magnitudesDb: Float64List.fromList([db, db, db, db]),
      sourceLabel: source,
    );

void main() {
  setUp(installFakeAudioPlugins);
  final sweep = SignalGenerator.generateLogSweep(durationSec: 3, sampleRate: rate);

  ({SweepFailure? failure, SweepQuality? quality}) check(
    Float64List rec, {
    double noiseLevel = 0.001,
  }) => SweepCheck.checkRecording(
    recorded: rec,
    noise: noise(rate ~/ 2, noiseLevel, seed: 7),
    sampleRate: rate,
    sweepSec: 3,
  );

  Float64List ir(Float64List rec) => DspEngine.deconvolveSweep(
    recorded: rec,
    inverseFilter: sweep.inverseFilter,
    sampleRate: rate,
  );

  group('sweep check', () {
    test('accepts a clean sweep, even when playback starts late', () {
      for (final delay in [0.0, 0.4, 0.9]) {
        final rec = heard(sweep, delaySec: delay);
        expect(check(rec).quality, SweepQuality.good);
        expect(SweepCheck.hasClearArrival(ir(rec)), isTrue);
      }
    });

    test('recovers a flat response from a direct sweep', () {
      final fr = DspEngine.frequencyResponseFromIr(ir(heard(sweep)), rate);
      final mid = [
        for (int i = 0; i < fr.frequencies.length; i++)
          if (fr.frequencies[i] > 100 && fr.frequencies[i] < 10000) fr.magnitudesDb[i],
      ];
      expect(mid.reduce(math.max) - mid.reduce(math.min), lessThan(16));
    });

    test('warns about noise and clipping', () {
      expect(
        check(heard(sweep, level: 0.03, noiseLevel: 0.01), noiseLevel: 0.01).quality,
        SweepQuality.noisy,
      );
      expect(check(heard(sweep, level: 3)).quality, SweepQuality.clipped);
    });

    test('rejects short, silent and noise-only recordings', () {
      expect(check(heard(sweep, seconds: 1)).failure, SweepFailure.tooShort);
      expect(check(Float64List(rate * 4)).failure, SweepFailure.tooQuiet);
      expect(check(noise(rate * 4, 0.02), noiseLevel: 0.02).failure, SweepFailure.tooQuiet);
    });

    test('loud noise without a sweep has no clear arrival', () {
      expect(SweepCheck.hasClearArrival(ir(noise(rate * 4, 0.4))), isFalse);
      expect(SweepCheck.hasClearArrival(Float64List(100)), isFalse);
    });
  });

  group('engine', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('without a microphone a sweep fails and saves nothing', () async {
      final engine = AudioEngine();
      final result = await engine.runSineSweep();
      expect(result.failure, SweepFailure.noMicrophone);
      expect(engine.savedCurves, isEmpty);
      expect(await StorageService.loadCurves(), isEmpty);
      engine.dispose();
    });

    test('demo mode saves a sweep that is marked as a demo', () async {
      final engine = AudioEngine()
        ..updateSettings(const AppSettings(useDemoMode: true, sweepDurationSec: 1));
      final result = await engine.runSineSweep();
      expect(result.curve!.isDemo, isTrue);
      final loaded = (await StorageService.loadCurves()).single;
      expect(loaded.isDemo, isTrue);
      expect(loaded.impulseResponse!.length, result.curve!.impulseResponse!.length);
      expect(loaded.impulseResponse![240], closeTo(1.0, 0.01));
      engine.dispose();
    });

    test('a cancelled sweep saves nothing', () async {
      final engine = AudioEngine()
        ..updateSettings(const AppSettings(useDemoMode: true, sweepDurationSec: 3));
      final running = engine.runSineSweep();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      engine.cancelSweep();
      expect((await running).failure, SweepFailure.interrupted);
      expect(engine.savedCurves, isEmpty);
      engine.dispose();
    });

    test('projects group sweeps, and deleting one keeps its sweeps', () async {
      final engine = AudioEngine()
        ..updateSettings(const AppSettings(useDemoMode: true, sweepDurationSec: 1));
      await engine.runSineSweep();
      final project = await engine.createProject('Studio', notes: 'Desk');
      expect(engine.projectCurves, isEmpty);
      await engine.runSineSweep();
      expect(engine.projectCurves.single.projectId, project.id);

      final avg = await engine.saveAverage(engine.savedCurves.map((c) => c.id).toList(), 'Average');
      expect(avg!.isDemo, isTrue, reason: 'an average of demos is still a demo');

      await engine.deleteProject(project.id);
      expect(engine.activeProject, isNull);
      expect(engine.savedCurves, hasLength(3));
      engine.dispose();
    });
  });

  test('average uses energy and change is after minus before', () {
    final avg = CurveMath.average([curve('a', 0), curve('b', -10)]);
    expect(avg.magnitudesDb.first, closeTo(-2.596, 0.01));
    expect(CurveMath.change(curve('a', -10), curve('b', -4)).first, 6);
  });
}
