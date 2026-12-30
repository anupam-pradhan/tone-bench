import 'dart:math' as math;
import 'dart:typed_data';

/// Finds the pitch of a played or sung note with the YIN method. Unlike the
/// strongest line of a spectrum, it is not fooled when an overtone is louder
/// than the note itself, which is normal for low guitar and bass strings.
class PitchDetector {
  PitchDetector._();

  static const double _clear = 0.15;
  static const double _quietRms = 0.0008;

  /// Returns the pitch in Hz, or null when there is no clear single note.
  static double? detect(
    Float64List samples,
    int sampleRate, {
    double minHz = 27,
    double maxHz = 1400,
  }) {
    // Every second sample is enough up to 1.4 kHz and quarters the work.
    final x = _halve(samples);
    final rate = sampleRate / 2;
    final longest = math.min(rate ~/ minHz, x.length ~/ 2);
    final shortest = math.max(2, rate ~/ maxHz);
    if (longest <= shortest + 2) return null;
    final window = math.min(x.length - longest, 2048);

    var energy = 0.0;
    for (int i = 0; i < x.length; i++) {
      energy += x[i] * x[i];
    }
    if (math.sqrt(energy / x.length) < _quietRms) return null;

    final d = Float64List(longest + 1)..[0] = 1;
    var running = 0.0;
    for (int lag = 1; lag <= longest; lag++) {
      var sum = 0.0;
      for (int i = 0; i < window; i++) {
        final diff = x[i] - x[i + lag];
        sum += diff * diff;
      }
      running += sum;
      d[lag] = running <= 0 ? 1 : sum * lag / running;
    }

    for (int lag = shortest; lag < longest; lag++) {
      if (d[lag] >= _clear) continue;
      var best = lag;
      while (best + 1 < longest && d[best + 1] < d[best]) {
        best++;
      }
      return rate / _refine(d, best);
    }
    return null;
  }

  static Float64List _halve(Float64List s) {
    final out = Float64List(s.length ~/ 2);
    for (int i = 0; i < out.length; i++) {
      out[i] = (s[i * 2] + s[i * 2 + 1]) / 2;
    }
    return out;
  }

  /// Fits a curve through three points to land between whole samples.
  static double _refine(Float64List d, int i) {
    if (i < 1 || i + 1 >= d.length) return i.toDouble();
    final bend = d[i - 1] - 2 * d[i] + d[i + 1];
    return bend.abs() < 1e-12 ? i.toDouble() : i + (d[i - 1] - d[i + 1]) / (2 * bend);
  }
}

/// A string to tune to, as a MIDI note number.
class TuningString {
  const TuningString(this.midi);
  final int midi;

  static const _names = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];

  String get name => '${_names[midi % 12]}${midi ~/ 12 - 1}';
  double hz(double a4) => a4 * math.pow(2, (midi - 69) / 12);
}

enum Instrument {
  any('Any note', []),
  guitar('Guitar', [40, 45, 50, 55, 59, 64]),
  bass('Bass guitar', [28, 33, 38, 43]),
  ukulele('Ukulele', [67, 60, 64, 69]),
  violin('Violin', [55, 62, 69, 76]),
  cello('Cello', [36, 43, 50, 57]);

  const Instrument(this.label, this.midi);
  final String label;
  final List<int> midi;

  List<TuningString> get strings => [for (final m in midi) TuningString(m)];
}

/// How far a pitch is from the note it should be.
class TuningReading {
  const TuningReading({required this.target, required this.cents, required this.hz});

  final TuningString target;
  final double cents;
  final double hz;

  static const double inTuneCents = 5;
  bool get inTune => cents.abs() <= inTuneCents;

  /// Compares with [only] when a string is chosen, else with the nearest
  /// string of [instrument], or the nearest note of all.
  factory TuningReading.of(double hz, Instrument instrument, double a4, {TuningString? only}) {
    final midi = 69 + 12 * math.log(hz / a4) / math.ln2;
    final target =
        only ??
        (instrument.midi.isEmpty
            ? TuningString(midi.round())
            : instrument.strings.reduce(
                (a, b) => (a.midi - midi).abs() <= (b.midi - midi).abs() ? a : b,
              ));
    return TuningReading(target: target, cents: (midi - target.midi) * 100, hz: hz);
  }
}
