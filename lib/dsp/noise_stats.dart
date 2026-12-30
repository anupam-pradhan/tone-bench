import 'dart:math' as math;

/// One stretch of time at one loudness.
class LevelSpan {
  const LevelSpan({required this.startSec, required this.seconds, required this.db, double? peakDb})
    : peakDb = peakDb ?? db;

  final double startSec;
  final double seconds;

  /// The steady level with the same energy as this stretch.
  final double db;
  final double peakDb;
}

/// A time when the sound stayed above the chosen limit.
class LoudEvent {
  const LoudEvent({required this.startSec, required this.endSec, required this.highestDb});

  final double startSec;
  final double endSec;
  final double highestDb;

  double get seconds => endSec - startSec;
}

/// What a noise log says as a whole.
class NoiseStats {
  const NoiseStats({
    required this.leqDb,
    required this.l10Db,
    required this.l50Db,
    required this.l90Db,
    required this.dosePercent,
  });

  static const empty = NoiseStats(leqDb: 0, l10Db: 0, l50Db: 0, l90Db: 0, dosePercent: 0);

  /// NIOSH recommended limit: 85 dB(A) for 8 hours, halving the time every
  /// 3 dB. Sound under 80 dB(A) is not counted.
  static const double doseCriterionDb = 85;
  static const double doseExchangeDb = 3;
  static const double doseThresholdDb = 80;
  static const double doseCriterionSec = 8 * 3600;

  final double leqDb;

  /// Levels passed for 10, 50 and 90 percent of the time.
  final double l10Db;
  final double l50Db;
  final double l90Db;

  /// Share of a day's recommended noise, where 100 is the full amount.
  final double dosePercent;

  factory NoiseStats.of(List<LevelSpan> spans) {
    final timed = [
      for (final s in spans)
        if (s.seconds > 0) s,
    ];
    if (timed.isEmpty) return empty;
    var total = 0.0;
    var energy = 0.0;
    var dose = 0.0;
    for (final s in timed) {
      total += s.seconds;
      energy += s.seconds * dbToPower(s.db);
      dose += doseOf(s.db, s.seconds);
    }
    final loudestFirst = [...timed]..sort((a, b) => b.db.compareTo(a.db));
    double exceededFor(double share) {
      var seen = 0.0;
      for (final s in loudestFirst) {
        seen += s.seconds;
        if (seen >= total * share) return s.db;
      }
      return loudestFirst.last.db;
    }

    return NoiseStats(
      leqDb: powerToDb(energy / total),
      l10Db: exceededFor(0.1),
      l50Db: exceededFor(0.5),
      l90Db: exceededFor(0.9),
      dosePercent: dose,
    );
  }

  static double doseOf(double db, double seconds) => db < doseThresholdDb
      ? 0
      : 100 * seconds / doseCriterionSec * math.pow(2, (db - doseCriterionDb) / doseExchangeDb);
}

double dbToPower(double db) => math.pow(10, db / 10).toDouble();
double powerToDb(double power) => 10 * math.log(math.max(1e-16, power)) / math.ln10;

/// Finds when the peaks passed [limitDb]. Bursts closer than [joinSec] count
/// as one event, so a barking dog is one line and not fifty.
List<LoudEvent> findLoudEvents(List<LevelSpan> spans, double limitDb, {double joinSec = 5}) {
  final events = <LoudEvent>[];
  for (final s in spans) {
    if (s.peakDb < limitDb) continue;
    final end = s.startSec + s.seconds;
    final last = events.isEmpty ? null : events.last;
    if (last != null && s.startSec - last.endSec <= joinSec) {
      events[events.length - 1] = LoudEvent(
        startSec: last.startSec,
        endSec: math.max(last.endSec, end),
        highestDb: math.max(last.highestDb, s.peakDb),
      );
    } else {
      events.add(LoudEvent(startSec: s.startSec, endSec: end, highestDb: s.peakDb));
    }
  }
  return events;
}

/// Halves the number of points by joining neighbours. Energy and peaks are
/// kept, so a whole night fits without losing how loud it was.
List<LevelSpan> joinPairs(List<LevelSpan> spans) => [
  for (int i = 0; i < spans.length; i += 2)
    if (i + 1 == spans.length) spans[i] else _join(spans[i], spans[i + 1]),
];

LevelSpan _join(LevelSpan a, LevelSpan b) {
  final seconds = a.seconds + b.seconds;
  return LevelSpan(
    startSec: a.startSec,
    seconds: seconds,
    db: seconds <= 0
        ? math.max(a.db, b.db)
        : powerToDb((a.seconds * dbToPower(a.db) + b.seconds * dbToPower(b.db)) / seconds),
    peakDb: math.max(a.peakDb, b.peakDb),
  );
}
