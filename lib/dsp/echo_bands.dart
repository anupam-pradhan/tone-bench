import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/dsp/fft.dart';

/// Echo time (RT60) for one octave band. [seconds] is null when the noise hides
/// too much of the decay to give an honest number.
class EchoBand {
  const EchoBand(this.centerHz, this.seconds);
  final int centerHz;
  final double? seconds;
}

class EchoBands {
  EchoBands._();

  static const centers = [125, 250, 500, 1000, 2000, 4000, 8000];

  /// The decay is read from -5 to -25 dB, which needs this much clear range.
  static const minRangeDb = 32.0;

  static List<EchoBand> analyze(Float64List ir, int sampleRate) {
    final n = FastFFT.nextPowerOf2(ir.length * 2);
    final re = Float64List(n);
    final im = Float64List(n);
    int peak = 0;
    for (int i = 0; i < ir.length; i++) {
      re[i] = ir[i];
      if (ir[i].abs() > ir[peak].abs()) peak = i;
    }
    FastFFT.forward(re, im);
    return [
      for (final c in centers)
        EchoBand(c, _bandDecay(re, im, c.toDouble(), ir.length, peak, sampleRate)),
    ];
  }

  static double? _bandDecay(
    Float64List re,
    Float64List im,
    double center,
    int length,
    int peak,
    int sampleRate,
  ) {
    final n = re.length;
    final bRe = Float64List(n);
    final bIm = Float64List(n);
    for (int i = 1; i < n ~/ 2; i++) {
      final octaves = (math.log(i * sampleRate / n / center) / math.ln2).abs();
      // One octave wide, with smooth edges so the filter itself does not ring.
      final g = octaves <= 0.35
          ? 1.0
          : (octaves >= 0.65 ? 0.0 : 0.5 + 0.5 * math.cos((octaves - 0.35) / 0.3 * math.pi));
      if (g == 0) continue;
      bRe[i] = re[i] * g;
      bIm[i] = im[i] * g;
      bRe[n - i] = re[n - i] * g;
      bIm[n - i] = im[n - i] * g;
    }
    FastFFT.inverse(bRe, bIm);

    // Energy in 5 ms blocks from the direct sound onward.
    final block = sampleRate ~/ 200;
    final count = (length - peak) ~/ block;
    if (count < 20) return null;
    final energy = Float64List(count);
    for (int b = 0; b < count; b++) {
      double sum = 0;
      for (int i = peak + b * block; i < peak + (b + 1) * block; i++) {
        sum += bRe[i] * bRe[i];
      }
      energy[b] = sum;
    }

    final tail = math.max(4, count ~/ 10);
    double noise = 0;
    for (int b = count - tail; b < count; b++) {
      noise += energy[b] / tail;
    }
    double top = 0;
    for (final e in energy) {
      top = math.max(top, e);
    }
    if (top <= 0 || 10 * _log10(top / math.max(noise, top * 1e-12)) < minRangeDb) {
      return null;
    }

    // Stop adding up once the decay has sunk into the noise.
    int end = count;
    for (int b = 1; b < count - 1; b++) {
      if ((energy[b - 1] + energy[b] + energy[b + 1]) / 3 < noise * 2) {
        end = b;
        break;
      }
    }
    final decay = Float64List(end);
    double sum = 0;
    for (int b = end - 1; b >= 0; b--) {
      sum += math.max(0.0, energy[b] - noise);
      decay[b] = sum;
    }

    // Fit a straight line to the decay between -5 and -25 dB.
    double sx = 0, sy = 0, sxx = 0, sxy = 0;
    int used = 0;
    bool reachedEnd = false;
    for (int b = 0; b < end; b++) {
      final db = 10 * _log10(math.max(decay[b], 1e-30) / decay[0]);
      if (db > -5) continue;
      if (db < -25) {
        reachedEnd = true;
        break;
      }
      final x = b * block / sampleRate;
      sx += x;
      sy += db;
      sxx += x * x;
      sxy += x * db;
      used++;
    }
    if (!reachedEnd || used < 3) return null;
    final slope = (used * sxy - sx * sy) / (used * sxx - sx * sx);
    return slope < 0 ? -60 / slope : null;
  }

  static double _log10(double x) => math.log(x) / math.ln10;
}
