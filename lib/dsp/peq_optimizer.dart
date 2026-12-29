import 'dart:math' as math;
import 'package:spectral_scan_pro/models/analyzer_models.dart';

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
/// against a selected target curve (Flat / Harman / X-Curve). Exportable to Equalizer APO / WiiM / MiniDSP.
class PeqOptimizer {
  PeqOptimizer._();

  static List<PeqFilterBand> computeAutoPeq({
    required MeasurementCurve curve,
    double minFreq = 30.0,
    double maxFreq = 600.0,
    int maxBands = 6,
    double maxBoostDb = 3.0,
    double maxCutDb = 10.0,
  }) {
    final freqs = curve.frequencies;
    final mags = curve.magnitudesDb;
    if (freqs.length < 5) return const [];

    // Reference level: mean level across 250–2000 Hz
    double sum = 0.0;
    int cnt = 0;
    for (int i = 0; i < freqs.length; i++) {
      if (freqs[i] >= 250 && freqs[i] <= 2000) {
        sum += mags[i];
        cnt++;
      }
    }
    final targetRef = cnt > 0 ? sum / cnt : -18.0;

    // Collect candidate deviations in modal bass/low-mid band
    final candidates = <_EqCand>[];
    for (int i = 2; i < freqs.length - 2; i++) {
      final f = freqs[i];
      if (f < minFreq || f > maxFreq) continue;
      final dev = mags[i] - targetRef;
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

  static String formatEqualizerApoConfig(
    String curveName,
    List<PeqFilterBand> bands,
  ) {
    final buf = StringBuffer()
      ..writeln('# SpectralScan Pro Auto-PEQ (Equalizer APO / MiniDSP / WiiM)')
      ..writeln('# Source: $curveName')
      ..writeln('Preamp: -${bands.isEmpty ? 0.0 : bands.map((b) => math.max(0.0, b.gainDb)).reduce(math.max).toStringAsFixed(1)} dB');
    for (final b in bands) {
      buf.writeln(b.toEqualizerApoLine());
    }
    return buf.toString();
  }
}

class _EqCand {
  _EqCand(this.freq, this.deviation);
  final double freq;
  final double deviation;
}
