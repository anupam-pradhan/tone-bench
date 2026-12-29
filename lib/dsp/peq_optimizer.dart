import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/dsp/audio_clip.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/models/analyzer_models.dart';

class PeqFilterBand {
  const PeqFilterBand({
    required this.index,
    required this.frequencyHz,
    required this.gainDb,
    required this.q,
    required this.targetDeltaDb,
  });

  final int index;
  final double frequencyHz;
  final double gainDb;
  final double q;
  final double targetDeltaDb;

  String toEqualizerApoLine() =>
      'Filter $index: ON PK Fc ${frequencyHz.toStringAsFixed(1)} Hz Gain ${gainDb >= 0 ? '+' : ''}${gainDb.toStringAsFixed(1)} dB Q ${q.toStringAsFixed(2)}';
}

/// Generates parametric EQ (PEQ) correction bands to flatten room peaks & dips
/// against the chosen target line. Parts of the sweep that the room noise makes
/// uncertain are left alone.
class PeqOptimizer {
  PeqOptimizer._();

  static List<PeqFilterBand> computeAutoPeq({
    required MeasurementCurve curve,
    TargetCurveType target = TargetCurveType.flat,
    double minFreq = 30.0,
    double maxFreq = 600.0,
    int maxBands = 6,
    double maxBoostDb = 3.0,
    double maxCutDb = 10.0,
  }) {
    final freqs = curve.frequencies;
    final mags = curve.magnitudesDb;
    if (freqs.length < 5) return const [];

    double targetAt(int i) => DspEngine.targetCurveDb(freqs[i], target);

    // Reference level: mean distance from the target across 250–2000 Hz
    double sum = 0.0;
    int cnt = 0;
    for (int i = 0; i < freqs.length; i++) {
      if (freqs[i] >= 250 && freqs[i] <= 2000) {
        sum += mags[i] - targetAt(i);
        cnt++;
      }
    }
    final targetRef = cnt > 0 ? sum / cnt : -18.0;

    // Collect candidate deviations in modal bass/low-mid band
    final candidates = <_EqCand>[];
    for (int i = 2; i < freqs.length - 2; i++) {
      final f = freqs[i];
      if (f < minFreq || f > maxFreq) continue;
      if (!curve.isReliableAt(i)) continue;
      final dev = mags[i] - targetAt(i) - targetRef;
      final isPeak = mags[i] >= mags[i - 1] && mags[i] >= mags[i + 1] && dev > 2.2;
      final isDip = mags[i] <= mags[i - 1] && mags[i] <= mags[i + 1] && dev < -2.8;
      if (isPeak || isDip) {
        candidates.add(_EqCand(f, dev));
      }
    }
    // Prioritize larger peaks first (cuts are safer than boosts acoustically)
    candidates.sort((a, b) => b.deviation.abs().compareTo(a.deviation.abs()));

    final selected = <PeqFilterBand>[];
    for (final c in candidates) {
      bool tooClose = false;
      for (final existing in selected) {
        final ratio = c.freq > existing.frequencyHz
            ? c.freq / existing.frequencyHz
            : existing.frequencyHz / c.freq;
        if (ratio < 1.28) {
          tooClose = true;
          break;
        }
      }
      if (tooClose) continue;

      final gain = c.deviation > 0
          ? (-c.deviation).clamp(-maxCutDb, -1.0)
          : (-c.deviation * 0.6).clamp(1.0, maxBoostDb);
      final q = c.deviation > 0 ? (c.freq < 120 ? 5.5 : 3.8) : 2.2;
      selected.add(
        PeqFilterBand(
          index: selected.length + 1,
          frequencyHz: c.freq,
          gainDb: gain,
          q: q,
          targetDeltaDb: c.deviation,
        ),
      );
      if (selected.length >= maxBands) break;
    }

    selected.sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));
    return [
      for (int i = 0; i < selected.length; i++)
        PeqFilterBand(
          index: i + 1,
          frequencyHz: selected[i].frequencyHz,
          gainDb: selected[i].gainDb,
          q: selected[i].q,
          targetDeltaDb: selected[i].targetDeltaDb,
        ),
    ];
  }

  /// How much to turn down first, so that the boosts cannot distort.
  static double preampDb(List<PeqFilterBand> bands) {
    double top = 0;
    for (int i = 0; i <= 240; i++) {
      top = math.max(top, responseDb(bands, 20.0 * math.pow(1000.0, i / 240)));
    }
    return top < 0.05 ? 0.0 : -top;
  }

  /// The combined effect of all bands at [freq].
  static double responseDb(List<PeqFilterBand> bands, double freq, {int sampleRate = 48000}) {
    final w = 2 * math.pi * freq / sampleRate;
    double db = 0;
    for (final band in bands) {
      final c = _Biquad.peaking(band, sampleRate);
      double power(double a0, double a1, double a2) {
        final re = a0 + a1 * math.cos(w) + a2 * math.cos(2 * w);
        final im = a1 * math.sin(w) + a2 * math.sin(2 * w);
        return re * re + im * im;
      }

      db += 10 * DspEngine.log10(power(c.b0, c.b1, c.b2) / power(1, c.a1, c.a2));
    }
    return db;
  }

  /// The same correction as an impulse response: a 32-bit float WAV file for
  /// convolution players. It must be made for the sample rate of the music.
  static Uint8List convolutionWav(List<PeqFilterBand> bands, {required int sampleRate}) {
    // About a third of a second, by which time the narrowest bass band is silent.
    final frames = sampleRate > 50000 ? 32768 : 16384;
    final x = Float64List(frames);
    x[0] = math.pow(10.0, preampDb(bands) / 20).toDouble();
    for (final band in bands) {
      final c = _Biquad.peaking(band, sampleRate);
      double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
      for (int i = 0; i < frames; i++) {
        final v = x[i];
        final y = c.b0 * v + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2;
        x2 = x1;
        x1 = v;
        y2 = y1;
        y1 = y;
        x[i] = y;
      }
    }
    final data = ByteData(44 + frames * 4);
    AudioClip.writeWavHeader(data, sampleRate: sampleRate, bits: 32, format: 3, frames: frames);
    for (int i = 0; i < frames; i++) {
      data.setFloat32(44 + i * 4, x[i], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  static String formatEqualizerApoConfig(String curveName, List<PeqFilterBand> bands) {
    final buf = StringBuffer()
      ..writeln('# ToneBench automatic EQ')
      ..writeln('# Source: $curveName')
      ..writeln('Preamp: ${preampDb(bands).toStringAsFixed(1)} dB');
    for (final b in bands) {
      buf.writeln(b.toEqualizerApoLine());
    }
    return buf.toString();
  }
}

/// A peaking filter from the RBJ audio EQ cookbook.
class _Biquad {
  _Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  factory _Biquad.peaking(PeqFilterBand band, int sampleRate) {
    final a = math.pow(10.0, band.gainDb / 40).toDouble();
    final w = 2 * math.pi * band.frequencyHz / sampleRate;
    final alpha = math.sin(w) / (2 * band.q);
    final a0 = 1 + alpha / a;
    return _Biquad(
      (1 + alpha * a) / a0,
      -2 * math.cos(w) / a0,
      (1 - alpha * a) / a0,
      -2 * math.cos(w) / a0,
      (1 - alpha / a) / a0,
    );
  }

  final double b0, b1, b2, a1, a2;
}

class _EqCand {
  _EqCand(this.freq, this.deviation);
  final double freq;
  final double deviation;
}
