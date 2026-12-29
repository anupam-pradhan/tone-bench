import 'dart:math' as math;
import 'dart:typed_data';

/// High-performance in-place Radix-2 Cooley-Tukey FFT & IFFT.
/// Caches bit-reversal indices and twiddle tables per transform size.
class FastFFT {
  FastFFT._();

  static final Map<int, _FftPlan> _plans = {};

  static _FftPlan _getPlan(int n) {
    final existing = _plans[n];
    if (existing != null) return existing;
    assert(n > 0 && (n & (n - 1)) == 0, 'FFT size must be a power of 2');
    final plan = _FftPlan(n);
    _plans[n] = plan;
    return plan;
  }

  /// Computes forward FFT in place on [real] and [imag] of length N (power of 2).
  static void forward(Float64List real, Float64List imag) {
    _transform(real, imag, inverse: false);
  }

  /// Computes inverse FFT in place (normalized by 1/N).
  static void inverse(Float64List real, Float64List imag) {
    _transform(real, imag, inverse: true);
    final invN = 1.0 / real.length;
    for (int i = 0; i < real.length; i++) {
      real[i] *= invN;
      imag[i] *= invN;
    }
  }

  static void _transform(
    Float64List real,
    Float64List imag, {
    required bool inverse,
  }) {
    final n = real.length;
    final plan = _getPlan(n);
    final bitRev = plan.bitRev;

    // Bit-reversal permutation
    for (int i = 0; i < n; i++) {
      final j = bitRev[i];
      if (i < j) {
        final tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        final ti = imag[i];
        imag[i] = imag[j];
        imag[j] = ti;
      }
    }

    final cosTable = plan.cosTable;
    final sinTable = plan.sinTable;
    final sign = inverse ? -1.0 : 1.0;

    for (int size = 2; size <= n; size <<= 1) {
      final half = size >> 1;
      final step = n ~/ size;
      for (int i = 0; i < n; i += size) {
        int k = 0;
        for (int j = i; j < i + half; j++) {
          final wr = cosTable[k];
          final wi = sign * sinTable[k];
          final idx2 = j + half;
          final tr = real[idx2] * wr - imag[idx2] * wi;
          final ti = real[idx2] * wi + imag[idx2] * wr;
          real[idx2] = real[j] - tr;
          imag[idx2] = imag[j] - ti;
          real[j] += tr;
          imag[j] += ti;
          k += step;
        }
      }
    }
  }

  static int nextPowerOf2(int value) {
    int p = 1;
    while (p < value) {
      p <<= 1;
    }
    return p;
  }
}

class _FftPlan {
  _FftPlan(this.n)
      : bitRev = Int32List(n),
        cosTable = Float64List(n >> 1),
        sinTable = Float64List(n >> 1) {
    int bits = 0;
    while ((1 << bits) < n) {
      bits++;
    }
    for (int i = 0; i < n; i++) {
      int x = i;
      int r = 0;
      for (int b = 0; b < bits; b++) {
        r = (r << 1) | (x & 1);
        x >>= 1;
      }
      bitRev[i] = r;
    }
    final half = n >> 1;
    final twoPiOverN = -2.0 * math.pi / n;
    for (int i = 0; i < half; i++) {
      final angle = twoPiOverN * i;
      cosTable[i] = math.cos(angle);
      sinTable[i] = math.sin(angle);
    }
  }

  final int n;
  final Int32List bitRev;
  final Float64List cosTable;
  final Float64List sinTable;
}
