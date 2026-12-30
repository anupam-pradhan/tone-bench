import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/dsp/dsp_engine.dart';

/// A tone that rang on its own, the way a microphone feeds back.
class RingingTone {
  const RingingTone({
    required this.hz,
    required this.aboveDb,
    required this.heldSec,
    required this.ringing,
  });

  final double hz;

  /// How far it stood above the sound around it.
  final double aboveDb;
  final double heldSec;

  /// Still ringing now.
  final bool ringing;

  /// The slider to pull down on a 31-band equalizer.
  double get band => DspEngine.thirdOctaveCenters.reduce(
    (a, b) => (math.log(a / hz)).abs() <= (math.log(b / hz)).abs() ? a : b,
  );
}

/// Finds feedback: one narrow tone that stays put and stands far above its
/// surroundings. Music and speech move or carry overtones, so they are left out.
class FeedbackFinder {
  static const double prominenceDb = 22;
  static const double neededSec = 0.6;
  static const double _sameTone = 1.03;
  static const double _gapSec = 0.25;
  static const double _overtoneWithinDb = 18;
  static const int maxTones = 6;

  /// Anything this far below the loudest tone is a by-product of it.
  static const double _byProductDb = 35;

  double _time = 0;
  final Map<int, _Track> _tracks = {};
  int _nextId = 0;

  void clear() => _tracks.clear();

  /// Feeds one spectrum that came [dt] seconds after the last one.
  void add(Float64List db, int sampleRate, double dt) {
    _time += dt;
    final fftSize = (db.length - 1) * 2;
    final peaks = DspEngine.findTopPeaks(db, sampleRate, fftSize, count: 3, minFreq: 80);
    final loudest = peaks.fold(-200.0, (top, p) => math.max(top, p.magnitudeDb));
    for (final p in peaks) {
      if (p.magnitudeDb < loudest - _byProductDb) continue;
      final above = p.magnitudeDb - _around(db, p.frequency * fftSize / sampleRate);
      if (above < prominenceDb || _hasOvertone(db, p.frequency, p.magnitudeDb, sampleRate)) {
        continue;
      }
      final known = _tracks.entries
          .where((e) => _ratio(e.value.hz, p.frequency) < _sameTone)
          .firstOrNull;
      if (known == null) {
        _tracks[_nextId++] = _Track(p.frequency, above, _time, _time);
      } else {
        final t = known.value;
        final broke = _time - t.last > _gapSec;
        _tracks[known.key] = _Track(
          p.frequency,
          math.max(t.above, above),
          broke ? _time : t.first,
          _time,
          longest: t.held,
        );
      }
    }
    _tracks.removeWhere((_, t) => t.held < neededSec && _time - t.last > _gapSec);
  }

  /// The tones that rang long enough, newest first.
  List<RingingTone> get tones {
    final found = _tracks.values.where((t) => t.held >= neededSec).toList()
      ..sort((a, b) => b.last.compareTo(a.last));
    return [
      for (final t in found.take(maxTones))
        RingingTone(
          hz: t.hz,
          aboveDb: t.above,
          heldSec: t.held,
          ringing: _time - t.last <= _gapSec,
        ),
    ];
  }

  static double _ratio(double a, double b) => a > b ? a / b : b / a;

  /// The middle level from half an octave below to half an octave above,
  /// leaving out the tone itself.
  static double _around(Float64List db, double bin) {
    final levels = <double>[
      for (
        int i = math.max(1, (bin / 1.41).floor());
        i <= math.min(db.length - 1, (bin * 1.41).ceil());
        i++
      )
        if ((i - bin).abs() > 3) db[i],
    ]..sort();
    return levels.isEmpty ? 0 : levels[levels.length ~/ 2];
  }

  /// Voices and instruments have a strong second or third overtone.
  static bool _hasOvertone(Float64List db, double hz, double level, int sampleRate) {
    final fftSize = (db.length - 1) * 2;
    for (final n in const [2, 3]) {
      final bin = (hz * n * fftSize / sampleRate).round();
      for (int i = bin - 2; i <= bin + 2; i++) {
        if (i > 0 && i < db.length && db[i] > level - _overtoneWithinDb) return true;
      }
    }
    return false;
  }
}

class _Track {
  const _Track(this.hz, this.above, this.first, this.last, {this.longest = 0});

  final double hz;
  final double above;
  final double first;
  final double last;

  /// The longest it was held before this time.
  final double longest;

  double get held => math.max(longest, last - first);
}
