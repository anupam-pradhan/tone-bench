import 'dart:math' as math;
import 'dart:typed_data';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';

enum RoomModeType { axial, tangential, oblique }

class RoomMode {
  const RoomMode({
    required this.frequencyHz,
    required this.nx,
    required this.ny,
    required this.nz,
    required this.type,
    required this.dimensionLabel,
  });

  final double frequencyHz;
  final int nx;
  final int ny;
  final int nz;
  final RoomModeType type;
  final String dimensionLabel;

  String get indexLabel => '($nx,$ny,$nz)';
}

class ThdResult {
  const ThdResult({
    required this.fundamentalHz,
    required this.fundamentalDb,
    required this.thdPercent,
    required this.thdDb,
    required this.sinadDb,
    required this.noiseFloorDb,
    required this.harmonicLevelsDb,
  });

  final double fundamentalHz;
  final double fundamentalDb;
  final double thdPercent;
  final double thdDb;
  final double sinadDb;
  final double noiseFloorDb;

  /// Relative harmonic levels in dBc for H2, H3, H4, H5, H6.
  final List<double> harmonicLevelsDb;
}

class AcousticsLab {
  AcousticsLab._();

  static const double speedOfSound = 343.0; // m/s at ~20°C

  /// Calculates room standing-wave modes (axial, tangential, oblique) up to [maxFreqHz].
  static List<RoomMode> computeRoomModes({
    required double lengthM,
    required double widthM,
    required double heightM,
    double maxFreqHz = 280.0,
  }) {
    final l = lengthM.clamp(1.2, 40.0);
    final w = widthM.clamp(1.2, 40.0);
    final h = heightM.clamp(1.5, 20.0);
    final modes = <RoomMode>[];

    const maxOrder = 5;
    for (int nx = 0; nx <= maxOrder; nx++) {
      for (int ny = 0; ny <= maxOrder; ny++) {
        for (int nz = 0; nz <= maxOrder; nz++) {
          if (nx == 0 && ny == 0 && nz == 0) continue;
          final f = (speedOfSound / 2.0) *
              math.sqrt(
                (nx / l) * (nx / l) +
                    (ny / w) * (ny / w) +
                    (nz / h) * (nz / h),
              );
          if (f > maxFreqHz) continue;
          final nonZero = (nx > 0 ? 1 : 0) + (ny > 0 ? 1 : 0) + (nz > 0 ? 1 : 0);
          final type = switch (nonZero) {
            1 => RoomModeType.axial,
            2 => RoomModeType.tangential,
            _ => RoomModeType.oblique,
          };
          final dim = nonZero == 1
              ? (nx > 0 ? 'Length' : (ny > 0 ? 'Width' : 'Height'))
              : (nonZero == 2 ? 'Tangential' : 'Oblique');
          modes.add(
            RoomMode(
              frequencyHz: f,
              nx: nx,
              ny: ny,
              nz: nz,
              type: type,
              dimensionLabel: dim,
            ),
          );
        }
      }
    }
    modes.sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));
    return modes;
  }

  /// Estimates the Schroeder transition frequency (modal -> diffuse field).
  static double schroederFrequencyHz({
    required double lengthM,
    required double widthM,
    required double heightM,
    double rt60Sec = 0.42,
  }) {
    final vol = math.max(1.0, lengthM * widthM * heightM);
    return 2000.0 * math.sqrt(rt60Sec.clamp(0.1, 4.0) / vol);
  }

  /// Computes real-time THD (%), THD (dB), SINAD, and H2–H6 harmonic distortion from FFT spectrum.
  static ThdResult analyzeThd(
    Float64List dbSpectrum,
    int sampleRate,
    int fftSize,
  ) {
    final peak = DspEngine.findPeak(
      dbSpectrum,
      sampleRate,
      fftSize,
      minFreq: 40.0,
      maxFreq: 6000.0,
    );
    final f0 = peak.frequency;
    final binHz = sampleRate / fftSize;
    final f0Power = math.pow(10.0, peak.magnitudeDb / 10.0).toDouble();

    double harmPowerSum = 0.0;
    final harmonicsDbc = <double>[];

    for (int h = 2; h <= 6; h++) {
      final fh = f0 * h;
      if (fh >= sampleRate * 0.48) {
        harmonicsDbc.add(-90.0);
        continue;
      }
      final center = (fh / binHz).round().clamp(1, dbSpectrum.length - 2);
      double localMaxDb = -160.0;
      for (int i = math.max(1, center - 2);
          i <= math.min(dbSpectrum.length - 2, center + 2);
          i++) {
        if (dbSpectrum[i] > localMaxDb) localMaxDb = dbSpectrum[i];
      }
      harmPowerSum += math.pow(10.0, localMaxDb / 10.0).toDouble();
      harmonicsDbc.add((localMaxDb - peak.magnitudeDb).clamp(-100.0, 0.0));
    }

    // Estimate broadband noise floor using median-like lower percentile of bins
    final sorted = dbSpectrum.toList()..sort();
    final noiseFloorDb = sorted[(sorted.length * 0.35).floor()];

    final totalNonFundPower =
        harmPowerSum + math.pow(10.0, (noiseFloorDb + 12.0) / 10.0).toDouble();

    final thdRatio = f0Power > 1e-16
        ? math.sqrt(harmPowerSum / f0Power).clamp(0.0, 1.0)
        : 0.0;
    final thdPercent = thdRatio * 100.0;
    final thdDb = thdRatio > 1e-6 ? 20.0 * DspEngine.log10(thdRatio) : -100.0;
    final sinadDb = f0Power > 1e-16
        ? (10.0 * DspEngine.log10(f0Power / math.max(1e-16, totalNonFundPower)))
            .clamp(0.0, 100.0)
        : 0.0;

    return ThdResult(
      fundamentalHz: f0,
      fundamentalDb: peak.magnitudeDb,
      thdPercent: thdPercent,
      thdDb: thdDb,
      sinadDb: sinadDb,
      noiseFloorDb: noiseFloorDb,
      harmonicLevelsDb: harmonicsDbc,
    );
  }

  /// Calculates wavelength, quarter-wave trap depth, and distance/time delay.
  static ({
    double wavelengthM,
    double quarterWaveCm,
    double periodMs,
  }) acousticsForFrequency(double freqHz) {
    final f = freqHz.clamp(1.0, 20000.0);
    final lambda = speedOfSound / f;
    return (
      wavelengthM: lambda,
      quarterWaveCm: lambda * 25.0,
      periodMs: 1000.0 / f,
    );
  }
}
