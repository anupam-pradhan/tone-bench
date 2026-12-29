import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/models/analyzer_models.dart';

/// Calculations that combine saved measurements.
class CurveMath {
  CurveMath._();

  /// The level of [c] at [freq], interpolated between its points.
  static double valueAt(MeasurementCurve c, double freq) {
    final f = c.frequencies;
    final m = c.magnitudesDb;
    if (f.isEmpty) return 0;
    if (freq <= f.first) return m.first;
    if (freq >= f.last) return m.last;
    int lo = 0;
    int hi = f.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (f[mid] <= freq) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final t = (freq - f[lo]) / math.max(1e-9, f[hi] - f[lo]);
    return m[lo] + (m[hi] - m[lo]) * t;
  }

  /// Averages the energy of several responses, as is usual for several positions.
  static ({Float64List frequencies, Float64List magnitudesDb}) average(
    List<MeasurementCurve> curves,
  ) {
    final freqs = curves.first.frequencies;
    final out = Float64List(freqs.length);
    for (int i = 0; i < freqs.length; i++) {
      double sum = 0;
      for (final c in curves) {
        sum += math.pow(10.0, valueAt(c, freqs[i]) / 10.0);
      }
      out[i] = 10 * math.log(sum / curves.length) / math.ln10;
    }
    return (frequencies: Float64List.fromList(freqs), magnitudesDb: out);
  }

  /// The average is only as certain as its least certain part.
  static Float64List? averageSnr(List<MeasurementCurve> curves) {
    final out = curves.first.snrDb == null ? null : Float64List.fromList(curves.first.snrDb!);
    if (out == null) return null;
    for (final c in curves.skip(1)) {
      if (c.snrDb?.length != out.length) return null;
      for (int i = 0; i < out.length; i++) {
        out[i] = math.min(out[i], c.snrDb![i]);
      }
    }
    return out;
  }

  /// Change from [before] to [after] in dB, on the points of [before].
  static Float64List change(MeasurementCurve before, MeasurementCurve after) {
    final out = Float64List(before.frequencies.length);
    for (int i = 0; i < out.length; i++) {
      out[i] = valueAt(after, before.frequencies[i]) - before.magnitudesDb[i];
    }
    return out;
  }
}
