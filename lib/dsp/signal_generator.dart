import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/models/analyzer_models.dart';

class GeneratedSweep {
  const GeneratedSweep({
    required this.wavBytes,
    required this.inverseFilter,
    required this.sampleRate,
    required this.durationSec,
  });

  final Uint8List wavBytes;
  final Float64List inverseFilter;
  final int sampleRate;
  final double durationSec;
}

/// Generates high-precision stereo 16-bit PCM WAV buffers for noise, tones, and log sine sweeps.
class SignalGenerator {
  SignalGenerator._();

  static final math.Random _rng = math.Random(42);

  /// Generates a seamlessly loopable stereo WAV buffer for noise or tone playback.
  static Uint8List generateLoopWav({
    required GeneratorSourceType source,
    required double frequencyHz,
    required double gain,
    required OutputChannel channel,
    int sampleRate = 48000,
    double durationSec = 2.0,
  }) {
    final safeGain = gain.clamp(0.0, 0.95);
    int sampleCount = (sampleRate * durationSec).round();

    // For periodic tones, snap length to an exact integer number of cycles for click-free looping.
    if (!source.isNoise) {
      final freq = frequencyHz.clamp(20.0, 20000.0);
      final cycles = math.max(1, (freq * durationSec).round());
      sampleCount = ((cycles / freq) * sampleRate).round().clamp(512, sampleRate * 4);
    }

    final mono = Float64List(sampleCount);
    switch (source) {
      case GeneratorSourceType.whiteNoise:
        for (int i = 0; i < sampleCount; i++) {
          mono[i] = (_rng.nextDouble() * 2.0 - 1.0) * 0.45 * safeGain;
        }
      case GeneratorSourceType.pinkNoise:
        // Paul Kellet's refined pink noise filter
        double b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
        for (int i = 0; i < sampleCount; i++) {
          final white = _rng.nextDouble() * 2.0 - 1.0;
          b0 = 0.99886 * b0 + white * 0.0555179;
          b1 = 0.99332 * b1 + white * 0.0750759;
          b2 = 0.96900 * b2 + white * 0.1538520;
          b3 = 0.86650 * b3 + white * 0.3104856;
          b4 = 0.55000 * b4 + white * 0.5329522;
          b5 = -0.7616 * b5 - white * 0.0168980;
          final pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.11;
          b6 = white * 0.115926;
          mono[i] = (pink * safeGain).clamp(-0.98, 0.98);
        }
      case GeneratorSourceType.brownNoise:
        double last = 0.0;
        for (int i = 0; i < sampleCount; i++) {
          final white = _rng.nextDouble() * 2.0 - 1.0;
          last = (last + 0.025 * white) / 1.025;
          mono[i] = (last * 3.2 * safeGain).clamp(-0.98, 0.98);
        }
      case GeneratorSourceType.notchedNoise:
        // Warm pink noise passed through a 2nd-order RBJ biquad notch filter centered at frequencyHz
        final fc = frequencyHz.clamp(120.0, 14000.0);
        const q = 2.8; // ~1/2-octave clinical tinnitus notch
        final w0 = 2.0 * math.pi * fc / sampleRate;
        final cosW0 = math.cos(w0);
        final alpha = math.sin(w0) / (2.0 * q);
        final a0 = 1.0 + alpha;
        final b0c = 1.0 / a0;
        final b1c = (-2.0 * cosW0) / a0;
        final b2c = 1.0 / a0;
        final a1c = (-2.0 * cosW0) / a0;
        final a2c = (1.0 - alpha) / a0;
        double p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0, p5 = 0, p6 = 0;
        double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
        for (int i = 0; i < sampleCount; i++) {
          final white = _rng.nextDouble() * 2.0 - 1.0;
          p0 = 0.99886 * p0 + white * 0.0555179;
          p1 = 0.99332 * p1 + white * 0.0750759;
          p2 = 0.96900 * p2 + white * 0.1538520;
          p3 = 0.86650 * p3 + white * 0.3104856;
          p4 = 0.55000 * p4 + white * 0.5329522;
          p5 = -0.7616 * p5 - white * 0.0168980;
          final x0 = (p0 + p1 + p2 + p3 + p4 + p5 + p6 + white * 0.5362) * 0.12;
          p6 = white * 0.115926;
          final y0 = b0c * x0 + b1c * x1 + b2c * x2 - a1c * y1 - a2c * y2;
          x2 = x1;
          x1 = x0;
          y2 = y1;
          y1 = y0;
          mono[i] = (y0 * safeGain).clamp(-0.98, 0.98);
        }
      case GeneratorSourceType.polarityPulse:
        // Asymmetric positive-going acoustic pulse train (2 Hz) for checking speaker wiring polarity
        final periodSamples = (sampleRate * 0.5).round();
        final riseSamples = (sampleRate * 0.0012).round();
        final fallSamples = (sampleRate * 0.012).round();
        for (int i = 0; i < sampleCount; i++) {
          final pos = i % periodSamples;
          double v = 0.0;
          if (pos < riseSamples) {
            v = math.sin((pos / riseSamples) * math.pi * 0.5);
          } else if (pos < riseSamples + fallSamples) {
            final t = (pos - riseSamples) / fallSamples;
            v = math.exp(-t * 4.5) * (1.0 - t) - 0.18 * math.sin(t * math.pi);
          }
          mono[i] = (v * safeGain * 0.85).clamp(-0.98, 0.98);
        }
      case GeneratorSourceType.sineTone:
        final freq = frequencyHz.clamp(20.0, 20000.0);
        final cycles = math.max(1, (freq * sampleCount / sampleRate).round());
        for (int i = 0; i < sampleCount; i++) {
          final phase = (2.0 * math.pi * cycles * i) / sampleCount;
          mono[i] = math.sin(phase) * safeGain * 0.85;
        }
      case GeneratorSourceType.squareTone:
        final freq = frequencyHz.clamp(20.0, 20000.0);
        final cycles = math.max(1, (freq * sampleCount / sampleRate).round());
        for (int i = 0; i < sampleCount; i++) {
          final phase = (cycles * i / sampleCount) % 1.0;
          mono[i] = (phase < 0.5 ? 1.0 : -1.0) * safeGain * 0.55;
        }
      case GeneratorSourceType.triangleTone:
        final freq = frequencyHz.clamp(20.0, 20000.0);
        final cycles = math.max(1, (freq * sampleCount / sampleRate).round());
        for (int i = 0; i < sampleCount; i++) {
          final phase = (cycles * i / sampleCount) % 1.0;
          final tri = 4.0 * (phase < 0.5 ? phase : 1.0 - phase) - 1.0;
          mono[i] = tri * safeGain * 0.78;
        }
      case GeneratorSourceType.sawtoothTone:
        final freq = frequencyHz.clamp(20.0, 20000.0);
        final cycles = math.max(1, (freq * sampleCount / sampleRate).round());
        for (int i = 0; i < sampleCount; i++) {
          final phase = (cycles * i / sampleCount) % 1.0;
          mono[i] = (2.0 * phase - 1.0) * safeGain * 0.58;
        }
    }

    // Apply tiny crossfade at boundaries for noise buffers to avoid loop click
    if (source.isNoise) {
      final fadeLen = math.min(256, sampleCount ~/ 16);
      for (int i = 0; i < fadeLen; i++) {
        final t = i / fadeLen;
        mono[i] *= t;
        mono[sampleCount - 1 - i] *= t;
      }
    }

    return _encodeStereoWav(mono, sampleRate, channel);
  }

  /// Generates Farina's Exponential (Logarithmic) Sine Sweep + matched inverse filter.
  static GeneratedSweep generateLogSweep({
    double startFreq = 20.0,
    double endFreq = 20000.0,
    double durationSec = 3.0,
    double gain = 0.75,
    OutputChannel channel = OutputChannel.both,
    int sampleRate = 48000,
  }) {
    final n = (sampleRate * durationSec).round();
    final sweep = Float64List(n);
    final inverse = Float64List(n);
    final f1 = startFreq.clamp(10.0, sampleRate * 0.45);
    final f2 = endFreq.clamp(f1 + 10.0, sampleRate * 0.45);
    final lnRatio = math.log(f2 / f1);
    final k = (durationSec * 2.0 * math.pi * f1) / lnRatio;
    final fadeSamples = (sampleRate * 0.015).round(); // 15 ms cosine fade

    for (int i = 0; i < n; i++) {
      final t = i / sampleRate;
      final phase = k * (math.exp((t / durationSec) * lnRatio) - 1.0);
      double env = 1.0;
      if (i < fadeSamples) {
        env = 0.5 * (1.0 - math.cos(math.pi * i / fadeSamples));
      } else if (i > n - fadeSamples) {
        env = 0.5 * (1.0 - math.cos(math.pi * (n - i) / fadeSamples));
      }
      final s = math.sin(phase) * env * gain.clamp(0.0, 0.9);
      sweep[i] = s;

      // A log sweep spends less time on each higher octave, so the inverse has to
      // rise by 6 dB per octave for the two to combine into a flat response.
      final invEnv = math.exp((t / durationSec - 1.0) * lnRatio);
      inverse[n - 1 - i] = math.sin(phase) * env * invEnv;
    }

    // Pad with 0.35s silence so tail decay is captured cleanly
    final paddedLen = n + (sampleRate * 0.35).round();
    final padded = Float64List(paddedLen);
    padded.setRange(0, n, sweep);

    return GeneratedSweep(
      wavBytes: _encodeStereoWav(padded, sampleRate, channel),
      inverseFilter: inverse,
      sampleRate: sampleRate,
      durationSec: durationSec,
    );
  }

  static Uint8List _encodeStereoWav(Float64List mono, int sampleRate, OutputChannel channel) {
    final frames = mono.length;
    final dataBytes = frames * 4; // 2 channels * 2 bytes/sample
    final buffer = ByteData(44 + dataBytes);

    void writeAscii(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, 2, Endian.little); // stereo
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 4, Endian.little); // byte rate
    buffer.setUint16(32, 4, Endian.little); // block align
    buffer.setUint16(34, 16, Endian.little); // bits per sample
    writeAscii(36, 'data');
    buffer.setUint32(40, dataBytes, Endian.little);

    final playL = channel == OutputChannel.both || channel == OutputChannel.left;
    final playR = channel == OutputChannel.both || channel == OutputChannel.right;

    int offset = 44;
    for (int i = 0; i < frames; i++) {
      final pcm = (mono[i].clamp(-1.0, 1.0) * 32767.0).round();
      buffer.setInt16(offset, playL ? pcm : 0, Endian.little);
      buffer.setInt16(offset + 2, playR ? pcm : 0, Endian.little);
      offset += 4;
    }

    return buffer.buffer.asUint8List();
  }
}
