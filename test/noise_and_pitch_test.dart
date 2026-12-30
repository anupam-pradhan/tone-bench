import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tonebench/dsp/feedback_finder.dart';
import 'package:tonebench/dsp/noise_stats.dart';
import 'package:tonebench/dsp/pitch_detector.dart';

LevelSpan _span(double start, double sec, double db, [double? peak]) =>
    LevelSpan(startSec: start, seconds: sec, db: db, peakDb: peak);

/// A note whose first overtone is louder than the note, like a low string.
Float64List _string(double hz, {double overtone = 2}) => Float64List.fromList([
  for (int i = 0; i < 8192; i++)
    0.1 * math.sin(2 * math.pi * hz * i / 48000) +
        0.1 * overtone * math.sin(4 * math.pi * hz * i / 48000),
]);

void main() {
  group('noise statistics', () {
    test('eight hours at 85 dB is one full day of noise, and 88 dB is two', () {
      expect(NoiseStats.of([_span(0, 28800, 85)]).dosePercent, closeTo(100, 0.01));
      expect(NoiseStats.of([_span(0, 28800, 88)]).dosePercent, closeTo(200, 0.01));
      expect(NoiseStats.of([_span(0, 28800, 79)]).dosePercent, 0);
    });

    test('the average follows energy and time, not a plain mean', () {
      final s = NoiseStats.of([_span(0, 50, 60), _span(50, 50, 80)]);
      expect(s.leqDb, closeTo(77.03, 0.02));
    });

    test('percentiles separate the background from the loud moments', () {
      final s = NoiseStats.of([_span(0, 85, 40), _span(85, 15, 90)]);
      expect(s.l10Db, 90);
      expect(s.l50Db, 40);
      expect(s.l90Db, 40);
    });

    test('an empty log has no numbers and does not fail', () {
      expect(NoiseStats.of(const []).leqDb, 0);
      expect(findLoudEvents(const [], 70), isEmpty);
    });

    test('nearby bursts are one event and far ones are two', () {
      final events = findLoudEvents([
        _span(0, 1, 50, 80),
        _span(1, 1, 50, 50),
        _span(3, 1, 50, 84),
        _span(60, 1, 50, 75),
      ], 70);
      expect(events.length, 2);
      expect(events.first.highestDb, 84);
      expect(events.first.endSec, 4);
      expect(events.last.startSec, 60);
    });

    test('joining points keeps length, energy and the highest peak', () {
      final spans = [for (int i = 0; i < 101; i++) _span(i * 1.0, 1, 40.0 + i % 50, 60.0 + i % 50)];
      final joined = joinPairs(spans);
      expect(joined.length, 51);
      expect(joined.fold(0.0, (a, s) => a + s.seconds), closeTo(101, 1e-9));
      expect(NoiseStats.of(joined).leqDb, closeTo(NoiseStats.of(spans).leqDb, 1e-6));
      expect(joined.map((s) => s.peakDb).reduce(math.max), 109);
    });
  });

  group('feedback finder', () {
    test('names a tone that keeps ringing and its equalizer band', () {
      final finder = FeedbackFinder();
      for (int i = 0; i < 20; i++) {
        finder.add(_spectrum({2520: -20}), 48000, 0.06);
      }
      expect(finder.tones, hasLength(1));
      expect(finder.tones.single.hz, closeTo(2520, 12));
      expect(finder.tones.single.band, 2500);
      expect(finder.tones.single.ringing, isTrue);
      for (int i = 0; i < 10; i++) {
        finder.add(_spectrum(const {}), 48000, 0.06);
      }
      expect(finder.tones.single.ringing, isFalse);
    });

    test('ignores a faint by-product far below the ringing tone', () {
      final finder = FeedbackFinder();
      for (int i = 0; i < 20; i++) {
        finder.add(_spectrum({2520: -20, 5400: -62}), 48000, 0.06);
      }
      expect(finder.tones.single.hz, closeTo(2520, 12));
    });

    test('ignores short beeps, and notes with overtones', () {
      final finder = FeedbackFinder();
      for (int i = 0; i < 5; i++) {
        finder.add(_spectrum({1000: -20}), 48000, 0.06);
      }
      for (int i = 0; i < 30; i++) {
        finder.add(_spectrum({440: -20, 880: -28, 1320: -34}), 48000, 0.06);
      }
      expect(finder.tones.where((t) => t.hz < 500), isEmpty);
      expect(finder.tones.where((t) => t.hz > 990 && t.hz < 1010), isEmpty);
    });
  });

  group('tuner', () {
    for (final hz in [41.2, 82.41, 110.0, 196.0, 440.0, 659.26]) {
      test('finds $hz Hz even when its overtone is louder', () {
        final found = PitchDetector.detect(_string(hz), 48000)!;
        expect(1200 * math.log(found / hz) / math.ln2, closeTo(0, 3));
      });
    }

    test('silence and noise are not notes', () {
      expect(PitchDetector.detect(Float64List(8192), 48000), isNull);
      final r = math.Random(4);
      final noise = Float64List.fromList([for (int i = 0; i < 8192; i++) r.nextDouble() - 0.5]);
      expect(PitchDetector.detect(noise, 48000), isNull);
    });

    test('picks the nearest string, or the one that was chosen', () {
      final near = TuningReading.of(84, Instrument.guitar, 440);
      expect(near.target.name, 'E2');
      expect(near.cents, greaterThan(20));
      final a = TuningReading.of(84, Instrument.guitar, 440, only: const TuningString(45));
      expect(a.target.name, 'A2');
      expect(a.cents, lessThan(-400));
    });

    test('follows another concert pitch', () {
      expect(TuningReading.of(432, Instrument.any, 432).inTune, isTrue);
      expect(TuningReading.of(432, Instrument.any, 440).inTune, isFalse);
    });
  });
}

/// A spectrum with a flat floor and a few narrow lines.
Float64List _spectrum(Map<double, double> lines) {
  final db = Float64List(2049)..fillRange(0, 2049, -80);
  lines.forEach((hz, level) => db[(hz * 4096 / 48000).round()] = level);
  return db;
}
