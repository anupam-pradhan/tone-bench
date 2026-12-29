import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/dsp/fft.dart';
import 'package:tonebench/models/analyzer_models.dart';

/// Why a sweep was not saved.
enum SweepFailure { noMicrophone, playback, interrupted, tooShort, tooQuiet, notDetected }

/// Decides whether a sweep recording is good enough to become a measurement.
class SweepCheck {
  SweepCheck._();

  /// Below this the sweep is too close to the room noise to be useful.
  static const minSignalToNoiseDb = 6.0;

  /// Below this the result is saved with a warning.
  static const goodSignalToNoiseDb = 18.0;

  /// A real arrival stands this far above the average of the response.
  static const minArrivalDb = 22.0;

  static ({SweepFailure? failure, SweepQuality? quality}) checkRecording({
    required Float64List recorded,
    required Float64List noise,
    required int sampleRate,
    required double sweepSec,
  }) {
    if (recorded.length < sampleRate * sweepSec * 0.9) {
      return (failure: SweepFailure.tooShort, quality: null);
    }

    int clipped = 0;
    for (final s in recorded) {
      if (s.abs() >= 0.985) clipped++;
    }

    // Compare the typical level while the sweep plays with the room before it.
    // The median block ignores short knocks and the silence around the sweep.
    final signalDb = _medianBlockDb(recorded, sampleRate ~/ 20);
    final noiseDb = noise.isEmpty ? -120.0 : _medianBlockDb(noise, sampleRate ~/ 20);
    if (signalDb < -75.0 || signalDb - noiseDb < minSignalToNoiseDb) {
      return (failure: SweepFailure.tooQuiet, quality: null);
    }
    if (clipped > recorded.length * 0.001) {
      return (failure: null, quality: SweepQuality.clipped);
    }
    return (
      failure: null,
      quality: signalDb - noiseDb < goodSignalToNoiseDb ? SweepQuality.noisy : SweepQuality.good,
    );
  }

  /// True when the response has one clear peak, as a detected sweep does.
  static bool hasClearArrival(Float64List ir) {
    double peak = 0;
    double sum = 0;
    for (final v in ir) {
      final e = v * v;
      if (e > peak) peak = e;
      sum += e;
    }
    if (peak <= 0) return false;
    final mean = sum / ir.length;
    return 10 * math.log(peak / mean) / math.ln10 >= minArrivalDb;
  }

  /// How far the sweep stands above the room noise at each of [frequencies].
  ///
  /// The sweep's energy is gathered into the impulse response, which keeps only
  /// [irLength] samples of noise. A sound that starts during the sweep is not in
  /// [noise], so it cannot be seen here.
  static Float64List signalToNoise({
    required Float64List recorded,
    required Float64List noise,
    required Float64List frequencies,
    required int sampleRate,
    required int irLength,
  }) {
    final total = _BandEnergy(recorded, sampleRate);
    final quiet = _BandEnergy(noise, sampleRate);
    final out = Float64List(frequencies.length);
    for (int i = 0; i < out.length; i++) {
      final perSample = math.max(quiet.around(frequencies[i]) / noise.length, 1e-20);
      final signal = math.max(total.around(frequencies[i]) - perSample * recorded.length, 1e-20);
      out[i] = (10 * math.log(signal / (perSample * irLength)) / math.ln10).clamp(-40.0, 120.0);
    }
    return out;
  }

  static double _medianBlockDb(Float64List x, int block) {
    final levels = <double>[];
    for (int start = 0; start + block <= x.length; start += block) {
      double sum = 0;
      for (int i = start; i < start + block; i++) {
        sum += x[i] * x[i];
      }
      levels.add(sum / block);
    }
    if (levels.isEmpty) return -120.0;
    levels.sort();
    final median = levels[levels.length ~/ 2];
    return median > 1e-12 ? 10 * math.log(median) / math.ln10 : -120.0;
  }
}

/// Energy of a recording in third-octave bands.
class _BandEnergy {
  _BandEnergy(Float64List x, this._sampleRate)
    : _size = FastFFT.nextPowerOf2(math.max(2, x.length)) {
    final re = Float64List(_size)..setRange(0, x.length, x);
    final im = Float64List(_size);
    FastFFT.forward(re, im);
    _sum = Float64List(_size ~/ 2 + 2);
    for (int i = 0; i <= _size ~/ 2; i++) {
      _sum[i + 1] = _sum[i] + (re[i] * re[i] + im[i] * im[i]) / _size;
    }
  }

  static final double _halfBand = math.pow(2.0, 1 / 6).toDouble();

  final int _sampleRate;
  final int _size;
  late final Float64List _sum;

  double around(double freq) {
    final bin = freq * _size / _sampleRate;
    final lo = (bin / _halfBand).floor().clamp(1, _size ~/ 2);
    final hi = (bin * _halfBand).ceil().clamp(lo, _size ~/ 2);
    return _sum[hi + 1] - _sum[lo];
  }
}
