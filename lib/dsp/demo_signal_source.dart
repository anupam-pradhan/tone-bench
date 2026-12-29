import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/models/analyzer_models.dart';

/// Synthesizes realistic, live audio frames so ToneBench works smoothly
/// on devices/emulators/web browsers without microphone access or for training.
class DemoSignalSource {
  DemoSignalSource({this.sampleRate = 48000});

  final int sampleRate;
  final math.Random _rng = math.Random(1337);
  double _time = 0.0;
  double _b0 = 0, _b1 = 0, _b2 = 0, _b3 = 0, _b4 = 0, _b5 = 0, _b6 = 0;

  void nextBlock(Float64List out, DemoPreset preset) {
    final dt = 1.0 / sampleRate;
    for (int i = 0; i < out.length; i++) {
      final t = _time;
      double s = 0.0;

      switch (preset) {
        case DemoPreset.musicMix:
          // Kick/bass pulse + chordal mids + airy hi-hat/noise texture
          final beatPhase = (t * 2.0) % 1.0;
          final kickEnv = math.exp(-beatPhase * 12.0);
          final kickFreq = 52.0 + 75.0 * math.exp(-beatPhase * 22.0);
          final kick = math.sin(2.0 * math.pi * kickFreq * beatPhase) * kickEnv * 0.24;

          final bass =
              math.sin(2.0 * math.pi * 110.0 * t) * 0.08 +
              math.sin(2.0 * math.pi * 164.81 * t) * 0.045;
          final mod = 0.72 + 0.28 * math.sin(2.0 * math.pi * 0.37 * t);
          final pad =
              (math.sin(2.0 * math.pi * 329.63 * t) * 0.045 +
                  math.sin(2.0 * math.pi * 440.0 * t) * 0.065 +
                  math.sin(2.0 * math.pi * 659.25 * t) * 0.04 +
                  math.sin(2.0 * math.pi * 1318.5 * t) * 0.022 +
                  math.sin(2.0 * math.pi * 2637.0 * t) * 0.015) *
              mod;
          final hatEnv = math.exp(-(((t * 4.0) % 1.0) * 28.0));
          final white = _rng.nextDouble() * 2.0 - 1.0;
          final air = _pinkSample(white) * 0.065 + white * 0.04 * hatEnv;
          s = kick + bass + pad + air;

        case DemoPreset.pinkNoise:
          s = _pinkSample(_rng.nextDouble() * 2.0 - 1.0) * 0.26;

        case DemoPreset.vocalAcoustic:
          final vib = 1.0 + 0.008 * math.sin(2.0 * math.pi * 5.2 * t);
          final f0 = 220.0 * vib * (1.0 + 0.25 * math.sin(2.0 * math.pi * 0.22 * t).round());
          final vocal =
              math.sin(2.0 * math.pi * f0 * t) * 0.09 +
              math.sin(2.0 * math.pi * f0 * 2 * t) * 0.11 +
              math.sin(2.0 * math.pi * f0 * 3 * t) * 0.08 +
              math.sin(2.0 * math.pi * f0 * 4 * t) * 0.055 +
              math.sin(2.0 * math.pi * f0 * 5 * t) * 0.03 +
              math.sin(2.0 * math.pi * f0 * 6 * t) * 0.02 +
              math.sin(2.0 * math.pi * f0 * 8 * t) * 0.012;
          final breath = _pinkSample(_rng.nextDouble() * 2.0 - 1.0) * 0.018;
          s = vocal + breath;

        case DemoPreset.hvacHum:
          final hum =
              math.sin(2.0 * math.pi * 60.0 * t) * 0.15 +
              math.sin(2.0 * math.pi * 120.0 * t) * 0.11 +
              math.sin(2.0 * math.pi * 180.0 * t) * 0.065 +
              math.sin(2.0 * math.pi * 240.0 * t) * 0.035 +
              math.sin(2.0 * math.pi * 300.0 * t) * 0.022;
          final airflow = _pinkSample(_rng.nextDouble() * 2.0 - 1.0) * 0.032;
          s = hum + airflow;

        case DemoPreset.testTone1k:
          s =
              math.sin(2.0 * math.pi * 1000.0 * t) * 0.28 +
              math.sin(2.0 * math.pi * 2000.0 * t) * 0.008 +
              (_rng.nextDouble() * 2.0 - 1.0) * 0.0012;

        case DemoPreset.sweepDemo:
          final cycle = t % 4.0;
          final u = (cycle / 3.2).clamp(0.0, 1.0);
          final instFreq = 28.0 * math.pow(18000.0 / 28.0, u).toDouble();
          // Simulate a realistic room response with a bass bump around 68 Hz and dip around 210 Hz
          double resp = 1.0;
          resp += 0.45 * math.exp(-math.pow((instFreq - 68.0) / 20.0, 2.0));
          resp -= 0.35 * math.exp(-math.pow((instFreq - 210.0) / 45.0, 2.0));
          final phase =
              2.0 *
              math.pi *
              28.0 *
              3.2 /
              math.log(18000.0 / 28.0) *
              (math.pow(18000.0 / 28.0, u).toDouble() - 1.0);
          s =
              (cycle < 3.2 ? math.sin(phase) * 0.22 * resp : 0.0) +
              _pinkSample(_rng.nextDouble() * 2.0 - 1.0) * 0.006;
      }

      out[i] = s.clamp(-0.98, 0.98);
      _time += dt;
    }
  }

  /// Synthesizes a realistic acoustic impulse response with early reflections and room decay.
  Float64List generateDemoImpulseResponse({int length = 16384, double roomDecaySec = 0.42}) {
    final ir = Float64List(length);
    final peakIdx = (sampleRate * 0.005).round();
    final rng = math.Random(99);

    // Direct sound pulse (slightly low-passed)
    ir[peakIdx] = 1.0;
    ir[peakIdx + 1] = 0.52;
    ir[peakIdx - 1] = 0.38;
    ir[peakIdx + 2] = -0.18;
    ir[peakIdx + 3] = 0.08;

    // Early reflections (floor bounce, side walls, ceiling, rear wall)
    final reflections = <(double, double)>[
      (8.2, 0.44),
      (12.6, -0.31),
      (19.4, 0.26),
      (27.8, -0.19),
      (36.5, 0.14),
      (48.0, -0.11),
      (63.2, 0.08),
    ];
    for (final (ms, amp) in reflections) {
      final idx = peakIdx + (sampleRate * ms / 1000.0).round();
      if (idx < length - 2) {
        ir[idx] += amp;
        ir[idx + 1] += amp * 0.42;
      }
    }

    // Diffuse reverberant tail decaying exponentially
    for (int i = peakIdx + 6; i < length; i++) {
      final t = (i - peakIdx) / sampleRate;
      final env = math.exp(-6.907755 * t / roomDecaySec);
      final noise = rng.nextDouble() * 2.0 - 1.0;
      // Add subtle low-mid room mode ringing (68 Hz & 135 Hz)
      final mode =
          math.sin(2.0 * math.pi * 68.0 * t) * 0.06 + math.sin(2.0 * math.pi * 135.0 * t) * 0.04;
      ir[i] += (noise * 0.20 + mode) * env;
    }

    // Tiny measurement noise floor
    for (int i = 0; i < length; i++) {
      ir[i] += (rng.nextDouble() * 2.0 - 1.0) * 0.0005;
    }

    return ir;
  }

  double _pinkSample(double white) {
    _b0 = 0.99886 * _b0 + white * 0.0555179;
    _b1 = 0.99332 * _b1 + white * 0.0750759;
    _b2 = 0.96900 * _b2 + white * 0.1538520;
    _b3 = 0.86650 * _b3 + white * 0.3104856;
    _b4 = 0.55000 * _b4 + white * 0.5329522;
    _b5 = -0.7616 * _b5 - white * 0.0168980;
    final pink = (_b0 + _b1 + _b2 + _b3 + _b4 + _b5 + _b6 + white * 0.5362) * 0.11;
    _b6 = white * 0.115926;
    return pink;
  }
}
