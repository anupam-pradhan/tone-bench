import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/dsp/fft.dart';
import 'package:tonebench/models/analyzer_models.dart';

class DspEngine {
  DspEngine._();

  static const List<String> _noteNames = [
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B',
  ];

  static final Map<String, Float64List> _windowCache = {};
  static final Map<String, double> _windowGainCache = {};
  static final Map<String, double> _windowEnbwCache = {};

  /// Returns a cached window function of length [size] and stores its coherent gain.
  static Float64List getWindow(int size, WindowType type) {
    final key = '${size}_${type.name}';
    final cached = _windowCache[key];
    if (cached != null) return cached;

    final w = Float64List(size);
    double sum = 0.0;
    final nMinus1 = size - 1;

    for (int i = 0; i < size; i++) {
      final x = (2.0 * math.pi * i) / nMinus1;
      final double v = switch (type) {
        WindowType.rectangular => 1.0,
        WindowType.hann => 0.5 * (1.0 - math.cos(x)),
        WindowType.hamming => 0.54 - 0.46 * math.cos(x),
        WindowType.blackmanHarris =>
          0.35875 -
              0.48829 * math.cos(x) +
              0.14128 * math.cos(2.0 * x) -
              0.01168 * math.cos(3.0 * x),
        WindowType.flatTop =>
          0.21557895 -
              0.41663158 * math.cos(x) +
              0.277263158 * math.cos(2.0 * x) -
              0.083578947 * math.cos(3.0 * x) +
              0.006947368 * math.cos(4.0 * x),
      };
      w[i] = v;
      sum += v;
    }

    _windowCache[key] = w;
    _windowGainCache[key] = sum / size;
    return w;
  }

  static double getWindowCoherentGain(int size, WindowType type) {
    getWindow(size, type);
    return _windowGainCache['${size}_${type.name}'] ?? 0.5;
  }

  /// How much a window widens each bin. Dividing summed bin power by this
  /// gives the same total level whichever window is chosen.
  static double getWindowNoiseBandwidth(int size, WindowType type) {
    return _windowEnbwCache.putIfAbsent('${size}_${type.name}', () {
      final w = getWindow(size, type);
      double sum = 0;
      double squares = 0;
      for (final v in w) {
        sum += v;
        squares += v * v;
      }
      return size * squares / (sum * sum);
    });
  }

  /// IEC 61672-1 A-weighting response in dB at frequency [f] Hz.
  static double aWeightingDb(double f) {
    if (f <= 0) return -160.0;
    final f2 = f * f;
    final num = 12194.0 * 12194.0 * f2 * f2;
    final d1 = f2 + 20.6 * 20.6;
    final d2 = f2 + 107.7 * 107.7;
    final d3 = f2 + 737.9 * 737.9;
    final d4 = f2 + 12194.0 * 12194.0;
    final ra = num / (d1 * math.sqrt(d2 * d3) * d4);
    if (ra <= 1e-12) return -160.0;
    return 20.0 * log10(ra) + 2.0;
  }

  /// IEC 61672-1 C-weighting response in dB at frequency [f] Hz.
  static double cWeightingDb(double f) {
    if (f <= 0) return -160.0;
    final f2 = f * f;
    final num = 12194.0 * 12194.0 * f2;
    final d1 = f2 + 20.6 * 20.6;
    final d2 = f2 + 12194.0 * 12194.0;
    final rc = num / (d1 * d2);
    if (rc <= 1e-12) return -160.0;
    return 20.0 * log10(rc) + 0.06;
  }

  static double weightingDb(double f, FrequencyWeighting weighting) {
    return switch (weighting) {
      FrequencyWeighting.z => 0.0,
      FrequencyWeighting.a => aWeightingDb(f),
      FrequencyWeighting.c => cWeightingDb(f),
    };
  }

  static double log10(double x) => math.log(x) / math.ln10;

  /// Computes single-sided magnitude spectrum in dBFS from time-domain PCM samples.
  static Float64List computeMagnitudeDb({
    required Float64List samples,
    required int fftSize,
    required int sampleRate,
    required WindowType windowType,
    required FrequencyWeighting weighting,
    CalibrationProfile? calibration,
    double floorDb = -160.0,
  }) {
    final real = Float64List(fftSize);
    final imag = Float64List(fftSize);
    final window = getWindow(fftSize, windowType);
    final coherentGain = getWindowCoherentGain(fftSize, windowType);
    final count = math.min(samples.length, fftSize);
    final startOffset = samples.length > fftSize ? samples.length - fftSize : 0;

    for (int i = 0; i < count; i++) {
      real[i] = samples[startOffset + i] * window[i];
    }

    FastFFT.forward(real, imag);

    final half = fftSize >> 1;
    final mags = Float64List(half + 1);
    final scale = 2.0 / (fftSize * coherentGain);
    final binHz = sampleRate / fftSize;

    for (int i = 0; i <= half; i++) {
      final re = real[i];
      final im = imag[i];
      final amp = math.sqrt(re * re + im * im) * (i == 0 || i == half ? scale * 0.5 : scale);
      double db = amp > 1e-8 ? 20.0 * log10(amp) : floorDb;
      final freq = i * binHz;
      if (weighting != FrequencyWeighting.z && i > 0) {
        db += weightingDb(freq, weighting);
      }
      if (calibration != null && !calibration.isEmpty && i > 0) {
        // The file lists the microphone's own response, so it is taken away.
        db -= interpolateCalibration(calibration, freq);
      }
      mags[i] = db.clamp(floorDb, 6.0);
    }

    return mags;
  }

  /// Fast O(N) power-domain fractional-octave smoothing using prefix sums.
  static Float64List applyOctaveSmoothing(
    Float64List dbSpectrum,
    OctaveSmoothing smoothing, {
    double floorDb = -160.0,
  }) {
    if (smoothing == OctaveSmoothing.off) {
      return Float64List.fromList(dbSpectrum);
    }

    final n = dbSpectrum.length;
    final out = Float64List(n);
    final prefix = Float64List(n + 1);

    for (int i = 0; i < n; i++) {
      final p = math.pow(10.0, dbSpectrum[i] / 10.0).toDouble();
      prefix[i + 1] = prefix[i] + p;
    }

    // Half-bandwidth factor: 2^(1 / (2 * fraction))
    final factor = math.pow(2.0, 1.0 / (2.0 * smoothing.fraction)).toDouble();
    final invFactor = 1.0 / factor;

    out[0] = dbSpectrum[0];
    for (int i = 1; i < n; i++) {
      final lo = (i * invFactor).floor().clamp(1, i);
      final hi = (i * factor).ceil().clamp(i, n - 1);
      final count = hi - lo + 1;
      final avgPower = (prefix[hi + 1] - prefix[lo]) / count;
      out[i] = avgPower > 1e-16 ? (10.0 * log10(avgPower)).clamp(floorDb, 6.0) : floorDb;
    }

    return out;
  }

  /// Finds dominant peak frequency using parabolic interpolation for sub-bin accuracy.
  static PeakInfo findPeak(
    Float64List dbSpectrum,
    int sampleRate,
    int fftSize, {
    double minFreq = 20.0,
    double maxFreq = 20000.0,
  }) {
    final binHz = sampleRate / fftSize;
    final minBin = (minFreq / binHz).ceil().clamp(1, dbSpectrum.length - 2);
    final maxBin = (maxFreq / binHz).floor().clamp(minBin, dbSpectrum.length - 2);

    int peakBin = minBin;
    double peakDb = dbSpectrum[minBin];
    for (int i = minBin + 1; i <= maxBin; i++) {
      if (dbSpectrum[i] > peakDb) {
        peakDb = dbSpectrum[i];
        peakBin = i;
      }
    }

    double refinedBin = peakBin.toDouble();
    double refinedDb = peakDb;
    if (peakBin > 1 && peakBin < dbSpectrum.length - 1) {
      final alpha = dbSpectrum[peakBin - 1];
      final beta = dbSpectrum[peakBin];
      final gamma = dbSpectrum[peakBin + 1];
      final denom = alpha - 2.0 * beta + gamma;
      if (denom.abs() > 1e-9) {
        final delta = 0.5 * (alpha - gamma) / denom;
        if (delta.abs() < 1.0) {
          refinedBin = peakBin + delta;
          refinedDb = beta - 0.25 * (alpha - gamma) * delta;
        }
      }
    }

    final freq = (refinedBin * binHz).clamp(0.0, sampleRate / 2.0);
    return peakInfoFromFrequency(freq, refinedDb.clamp(-160.0, 6.0));
  }

  /// Standard ISO 266 31-band 1/3-octave center frequencies (20 Hz to 20 kHz).
  static const List<double> thirdOctaveCenters = [
    20,
    25,
    31.5,
    40,
    50,
    63,
    80,
    100,
    125,
    160,
    200,
    250,
    315,
    400,
    500,
    630,
    800,
    1000,
    1250,
    1600,
    2000,
    2500,
    3150,
    4000,
    5000,
    6300,
    8000,
    10000,
    12500,
    16000,
    20000,
  ];

  /// Aggregates FFT magnitude spectrum into 31 ISO 1/3-octave power bands.
  static Float64List computeThirdOctaveBands(
    Float64List dbSpectrum,
    int sampleRate,
    int fftSize, {
    double floorDb = -140.0,
  }) {
    final bands = Float64List(thirdOctaveCenters.length);
    final binHz = sampleRate / fftSize;
    final edgeRatio = math.pow(2.0, 1.0 / 6.0).toDouble();
    final half = dbSpectrum.length - 1;

    for (int b = 0; b < thirdOctaveCenters.length; b++) {
      final fc = thirdOctaveCenters[b];
      final fLo = fc / edgeRatio;
      final fHi = fc * edgeRatio;
      final binLo = (fLo / binHz).ceil().clamp(1, half);
      final binHi = (fHi / binHz).floor().clamp(binLo, half);
      double powerSum = 0.0;
      int count = 0;
      for (int i = binLo; i <= binHi; i++) {
        powerSum += math.pow(10.0, dbSpectrum[i] / 10.0).toDouble();
        count++;
      }
      final avgPower = count > 0 ? powerSum / count : 0.0;
      bands[b] = avgPower > 1e-16 ? (10.0 * log10(avgPower)).clamp(floorDb, 6.0) : floorDb;
    }
    return bands;
  }

  /// Computes normalized Schroeder Energy Decay Curve (EDC) in dB starting from IR peak.
  static Float64List computeEdcCurve(Float64List ir) {
    if (ir.isEmpty) return Float64List(0);
    int peakIdx = 0;
    double peakAbs = 0.0;
    for (int i = 0; i < ir.length; i++) {
      final a = ir[i].abs();
      if (a > peakAbs) {
        peakAbs = a;
        peakIdx = i;
      }
    }
    final edc = Float64List(ir.length);
    double cum = 0.0;
    for (int i = ir.length - 1; i >= peakIdx; i--) {
      cum += ir[i] * ir[i];
      edc[i] = cum;
    }
    final maxE = math.max(1e-18, edc[peakIdx]);
    for (int i = 0; i < peakIdx; i++) {
      edc[i] = 0.0;
    }
    for (int i = peakIdx; i < ir.length; i++) {
      edc[i] = (10.0 * log10(math.max(1e-18, edc[i]) / maxE)).clamp(-70.0, 0.0);
    }
    return edc;
  }

  /// Finds the strongest early reflection between 2.5 ms and 65 ms after the direct arrival.
  static ({double timeMs, double levelDb, double distanceMeters})? findFirstReflection(
    Float64List ir,
    int sampleRate,
  ) {
    if (ir.length < sampleRate * 0.05) return null;
    int peakIdx = 0;
    double peakAbs = 0.0;
    for (int i = 0; i < ir.length; i++) {
      final a = ir[i].abs();
      if (a > peakAbs) {
        peakAbs = a;
        peakIdx = i;
      }
    }
    final startIdx = (peakIdx + (sampleRate * 0.0025).round()).clamp(0, ir.length - 1);
    final endIdx = (peakIdx + (sampleRate * 0.065).round()).clamp(startIdx, ir.length - 1);

    int reflIdx = startIdx;
    double reflAbs = 0.0;
    for (int i = startIdx; i <= endIdx; i++) {
      final a = ir[i].abs();
      if (a > reflAbs) {
        reflAbs = a;
        reflIdx = i;
      }
    }
    if (peakAbs <= 1e-8 || reflAbs < peakAbs * 0.05) return null;
    final timeMs = ((reflIdx - peakIdx) * 1000.0) / sampleRate;
    final levelDb = 20.0 * log10(reflAbs / peakAbs);
    return (timeMs: timeMs, levelDb: levelDb, distanceMeters: (timeMs / 1000.0) * 343.0);
  }

  /// Summarizes room/speaker frequency response quality from a saved sweep curve.
  static ({double flatnessDb, double lowExtHz, double worstModeHz, double worstModeDb})
  analyzeRoomResponse(MeasurementCurve curve) {
    final freqs = curve.frequencies;
    final mags = curve.magnitudesDb;
    if (freqs.length < 4) {
      return (flatnessDb: 0, lowExtHz: 40, worstModeHz: 0, worstModeDb: 0);
    }

    double sum = 0.0;
    int count = 0;
    double maxDb = -200.0;
    double maxHz = 100.0;
    double minMid = 200.0;
    double maxMid = -200.0;

    for (int i = 0; i < freqs.length; i++) {
      final f = freqs[i];
      final db = mags[i];
      if (f >= 200 && f <= 10000) {
        sum += db;
        count++;
        if (db < minMid) minMid = db;
        if (db > maxMid) maxMid = db;
      }
    }
    final avg = count > 0 ? sum / count : 0.0;

    for (int i = 0; i < freqs.length; i++) {
      final f = freqs[i];
      final db = mags[i];
      if (f >= 30 && f <= 300 && (db - avg) > maxDb) {
        maxDb = db - avg;
        maxHz = f;
      }
    }

    // Find lowest frequency staying within -3 dB of reference average (walking down from 250 Hz)
    double lowExt = 20.0;
    for (int i = freqs.length - 1; i >= 0; i--) {
      if (freqs[i] > 250) continue;
      if (mags[i] < avg - 3.0) {
        lowExt = freqs[i];
        break;
      }
    }

    final flatness = ((maxMid - minMid) * 0.5).clamp(0.0, 30.0);
    return (
      flatnessDb: flatness,
      lowExtHz: lowExt,
      worstModeHz: maxHz,
      worstModeDb: maxDb > -100 ? maxDb : 0.0,
    );
  }

  /// Finds top [count] distinct local peaks separated by at least [minRatio].
  static List<PeakInfo> findTopPeaks(
    Float64List dbSpectrum,
    int sampleRate,
    int fftSize, {
    int count = 4,
    double minFreq = 20.0,
    double maxFreq = 16000.0,
    double minRatio = 1.08,
  }) {
    final binHz = sampleRate / fftSize;
    final minBin = (minFreq / binHz).ceil().clamp(2, dbSpectrum.length - 3);
    final maxBin = (maxFreq / binHz).floor().clamp(minBin, dbSpectrum.length - 3);

    final candidates = <_BinPeak>[];
    for (int i = minBin; i <= maxBin; i++) {
      final v = dbSpectrum[i];
      if (v > dbSpectrum[i - 1] && v >= dbSpectrum[i + 1] && v > -130.0) {
        candidates.add(_BinPeak(i, v));
      }
    }
    candidates.sort((a, b) => b.db.compareTo(a.db));

    final selected = <PeakInfo>[];
    for (final c in candidates) {
      final f = c.bin * binHz;
      bool tooClose = false;
      for (final existing in selected) {
        final ratio = f > existing.frequency
            ? f / existing.frequency
            : existing.frequency / math.max(1e-3, f);
        if (ratio < minRatio) {
          tooClose = true;
          break;
        }
      }
      if (!tooClose) {
        selected.add(peakInfoFromFrequency(f, c.db));
        if (selected.length >= count) break;
      }
    }
    return selected;
  }

  static PeakInfo peakInfoFromFrequency(double freq, double db) {
    if (freq < 16.0) {
      return PeakInfo(frequency: freq, magnitudeDb: db, noteName: '--', octave: 0, centsOffset: 0);
    }
    final midiFloat = 69.0 + 12.0 * (math.log(freq / 440.0) / math.ln2);
    final midi = midiFloat.round();
    final cents = (midiFloat - midi) * 100.0;
    final noteIdx = ((midi % 12) + 12) % 12;
    final octave = (midi ~/ 12) - 1;
    return PeakInfo(
      frequency: freq,
      magnitudeDb: db,
      noteName: _noteNames[noteIdx],
      octave: octave,
      centsOffset: cents,
    );
  }

  /// The user's own target line. The audio engine loads it from storage.
  static CalibrationProfile? customTarget;

  /// Evaluates target curves in dB relative to 1 kHz.
  static double targetCurveDb(double freq, TargetCurveType type) {
    switch (type) {
      case TargetCurveType.none:
      case TargetCurveType.flat:
        return 0.0;
      case TargetCurveType.harman:
        // Classic gentle downward tilt + modest bass shelf (+4 dB @ 30 Hz, -1 dB @ 10 kHz)
        final logF = log10(freq.clamp(20.0, 20000.0));
        final slope = -1.6 * (logF - 3.0);
        final bassShelf = freq < 140.0 ? 3.2 * (1.0 / (1.0 + math.pow(freq / 70.0, 3.0))) : 0.0;
        return bassShelf + slope;
      case TargetCurveType.xCurve:
        if (freq <= 2000.0) return 0.0;
        final octaves = math.log(freq / 2000.0) / math.ln2;
        return -3.0 * octaves;
      case TargetCurveType.custom:
        final own = customTarget;
        if (own == null) return 0.0;
        return interpolateCalibration(own, freq) - interpolateCalibration(own, 1000);
    }
  }

  /// Linearly interpolates calibration dB correction on a log-frequency axis.
  static double interpolateCalibration(CalibrationProfile profile, double freq) {
    final freqs = profile.frequencies;
    final offsets = profile.offsetsDb;
    if (freqs.isEmpty) return 0.0;
    if (freq <= freqs.first) return offsets.first;
    if (freq >= freqs.last) return offsets.last;

    int lo = 0;
    int hi = freqs.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (freqs[mid] <= freq) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final logLo = math.log(freqs[lo]);
    final logHi = math.log(freqs[hi]);
    final t = (math.log(freq) - logLo) / math.max(1e-9, logHi - logLo);
    return offsets[lo] + (offsets[hi] - offsets[lo]) * t;
  }

  /// Parses REW-style calibration files (.txt, .cal, .csv): "freq_hz  offset_db  [phase]"
  static CalibrationProfile? parseCalibrationFile(String name, String content) {
    final freqs = <double>[];
    final offsets = <double>[];
    double sensitivity = 0.0;

    for (final rawLine in content.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('*') || line.startsWith('#') || line.startsWith(';')) {
        final sensMatch = RegExp(
          r'Sens Factor\s*=\s*([+-]?\d+\.?\d*)',
          caseSensitive: false,
        ).firstMatch(line);
        if (sensMatch != null) {
          sensitivity = double.tryParse(sensMatch.group(1)!) ?? 0.0;
        }
        continue;
      }
      final parts = line.split(RegExp(r'[\s,;]+'));
      if (parts.length < 2) continue;
      final f = double.tryParse(parts[0]);
      final db = double.tryParse(parts[1]);
      if (f != null && db != null && f > 0 && f <= 96000) {
        freqs.add(f);
        offsets.add(db);
      }
    }

    if (freqs.length < 2) return null;

    // Sort ascending by frequency
    final indices = List<int>.generate(freqs.length, (i) => i)
      ..sort((a, b) => freqs[a].compareTo(freqs[b]));

    return CalibrationProfile(
      name: name,
      frequencies: Float64List.fromList(indices.map((i) => freqs[i]).toList()),
      offsetsDb: Float64List.fromList(indices.map((i) => offsets[i]).toList()),
      sensitivityOffsetDb: sensitivity,
    );
  }

  /// Deconvolves a recorded sweep response against the inverse sweep filter using FFT.
  /// Returns the Impulse Response aligned so its main peak sits near 5 ms.
  static Float64List deconvolveSweep({
    required Float64List recorded,
    required Float64List inverseFilter,
    required int sampleRate,
    int irOutputLength = 32768,
  }) {
    final convLen = FastFFT.nextPowerOf2(recorded.length + inverseFilter.length);
    final recRe = Float64List(convLen);
    final recIm = Float64List(convLen);
    final invRe = Float64List(convLen);
    final invIm = Float64List(convLen);

    for (int i = 0; i < recorded.length; i++) {
      recRe[i] = recorded[i];
    }
    for (int i = 0; i < inverseFilter.length; i++) {
      invRe[i] = inverseFilter[i];
    }

    FastFFT.forward(recRe, recIm);
    FastFFT.forward(invRe, invIm);

    for (int i = 0; i < convLen; i++) {
      final r = recRe[i] * invRe[i] - recIm[i] * invIm[i];
      final im = recRe[i] * invIm[i] + recIm[i] * invRe[i];
      recRe[i] = r;
      recIm[i] = im;
    }

    FastFFT.inverse(recRe, recIm);

    // Find peak in full deconvolved IR
    int peakIdx = 0;
    double peakVal = 0.0;
    for (int i = 0; i < convLen; i++) {
      final a = recRe[i].abs();
      if (a > peakVal) {
        peakVal = a;
        peakIdx = i;
      }
    }

    final preSamples = (sampleRate * 0.005).round(); // 5 ms pre-delay
    final ir = Float64List(irOutputLength);
    final norm = peakVal > 1e-12 ? 1.0 / peakVal : 1.0;

    for (int i = 0; i < irOutputLength; i++) {
      final src = (peakIdx - preSamples + i) % convLen;
      final wrapped = src < 0 ? src + convLen : src;
      ir[i] = recRe[wrapped] * norm;
    }
    return ir;
  }

  static final double _halfBand = math.pow(2.0, -1.0 / 24.0).toDouble();

  /// Extracts a clean log-spaced frequency response curve from an impulse response.
  static ({Float64List frequencies, Float64List magnitudesDb}) frequencyResponseFromIr(
    Float64List ir,
    int sampleRate, {
    int numPoints = 320,
    double minFreq = 20.0,
    double maxFreq = 20000.0,
    CalibrationProfile? calibration,
  }) {
    final fftSize = FastFFT.nextPowerOf2(math.max(4096, ir.length));
    final re = Float64List(fftSize);
    final im = Float64List(fftSize);
    for (int i = 0; i < ir.length; i++) {
      re[i] = ir[i];
    }
    FastFFT.forward(re, im);

    final half = fftSize >> 1;
    final binHz = sampleRate / fftSize;
    final power = Float64List(half + 2); // Running total for band averages.
    double refDb = -160.0;
    int refCount = 0;
    double refSum = 0.0;

    for (int i = 0; i <= half; i++) {
      final mag = math.sqrt(re[i] * re[i] + im[i] * im[i]);
      final db = mag > 1e-9 ? 20.0 * log10(mag) : -140.0;
      power[i + 1] = power[i] + mag * mag;
      final f = i * binHz;
      if (f >= 500 && f <= 2000) {
        refSum += db;
        refCount++;
      }
    }
    if (refCount > 0) refDb = refSum / refCount;

    final outFreqs = Float64List(numPoints);
    final outDb = Float64List(numPoints);
    final logMin = log10(minFreq);
    final logMax = log10(maxFreq);

    for (int i = 0; i < numPoints; i++) {
      final t = i / (numPoints - 1);
      final f = math.pow(10.0, logMin + t * (logMax - logMin)).toDouble();
      // Average the energy in a 1/12-octave band around each point.
      final lo = (f / binHz * _halfBand).round().clamp(1, half);
      final hi = (f / binHz / _halfBand).round().clamp(lo, half);
      final mean = (power[hi + 1] - power[lo]) / (hi - lo + 1);
      double db = (mean > 1e-18 ? 10.0 * log10(mean) : -140.0) - refDb - 18.0;
      if (calibration != null && !calibration.isEmpty) {
        db -= interpolateCalibration(calibration, f);
      }
      outFreqs[i] = f;
      outDb[i] = db.clamp(-100.0, 20.0);
    }

    return (frequencies: outFreqs, magnitudesDb: outDb);
  }

  /// Calculates RT60, EDT, C50, and C80 acoustic metrics via Schroeder backward integration.
  static AcousticMetrics analyzeImpulseResponse(Float64List ir, int sampleRate) {
    if (ir.isEmpty) {
      return const AcousticMetrics(
        rt60Ms: 0,
        edtMs: 0,
        c50Db: 0,
        c80Db: 0,
        peakTimeMs: 0,
        peakToFloorDb: 0,
      );
    }

    int peakIdx = 0;
    double peakAbs = 0.0;
    double totalEnergy = 0.0;
    final energy = Float64List(ir.length);

    for (int i = 0; i < ir.length; i++) {
      final a = ir[i].abs();
      if (a > peakAbs) {
        peakAbs = a;
        peakIdx = i;
      }
      final e = ir[i] * ir[i];
      energy[i] = e;
      totalEnergy += e;
    }

    // Tail noise floor estimate (last 10% of samples)
    final tailStart = (ir.length * 0.9).floor();
    double tailSum = 0.0;
    for (int i = tailStart; i < ir.length; i++) {
      tailSum += energy[i];
    }
    final tailMean = tailSum / math.max(1, ir.length - tailStart);
    final peakToFloorDb = tailMean > 1e-16
        ? (10.0 * log10((peakAbs * peakAbs) / tailMean)).clamp(0.0, 140.0)
        : 90.0;

    // Schroeder backward integration from peakIdx onward
    final remLen = ir.length - peakIdx;
    final edcDb = Float64List(remLen);
    double cum = 0.0;
    for (int i = remLen - 1; i >= 0; i--) {
      cum += energy[peakIdx + i];
      edcDb[i] = cum;
    }
    final edcMax = math.max(1e-18, edcDb[0]);
    for (int i = 0; i < remLen; i++) {
      edcDb[i] = 10.0 * log10(math.max(1e-18, edcDb[i]) / edcMax);
    }

    // Helper: time in ms where Schroeder curve first drops below [targetDb]
    double timeAtDb(double targetDb) {
      for (int i = 0; i < remLen; i++) {
        if (edcDb[i] <= targetDb) {
          return (i * 1000.0) / sampleRate;
        }
      }
      return (remLen * 1000.0) / sampleRate;
    }

    final t0 = timeAtDb(-0.1);
    final t5 = timeAtDb(-5.0);
    final t10 = timeAtDb(-10.0);
    final t25 = timeAtDb(-25.0);
    final t35 = timeAtDb(-35.0);

    final edtMs = ((t10 - t0) * 6.0).clamp(10.0, 10000.0);
    final rt60Ms = peakToFloorDb >= 40 && t35 > t5
        ? ((t35 - t5) * 2.0).clamp(20.0, 10000.0)
        : ((t25 - t5) * 3.0).clamp(20.0, 10000.0);

    // Clarity C50 (speech) and C80 (music)
    final s50 = (peakIdx + (sampleRate * 0.050).round()).clamp(0, ir.length);
    final s80 = (peakIdx + (sampleRate * 0.080).round()).clamp(0, ir.length);
    double e50 = 0.0;
    double e80 = 0.0;
    for (int i = peakIdx; i < s50; i++) {
      e50 += energy[i];
    }
    for (int i = peakIdx; i < s80; i++) {
      e80 += energy[i];
    }
    final late50 = math.max(1e-16, totalEnergy - e50);
    final late80 = math.max(1e-16, totalEnergy - e80);

    final c50Db = (10.0 * log10(math.max(1e-16, e50) / late50)).clamp(-30.0, 40.0);
    final c80Db = (10.0 * log10(math.max(1e-16, e80) / late80)).clamp(-30.0, 40.0);

    return AcousticMetrics(
      rt60Ms: rt60Ms,
      edtMs: edtMs,
      c50Db: c50Db,
      c80Db: c80Db,
      peakTimeMs: (peakIdx * 1000.0) / sampleRate,
      peakToFloorDb: peakToFloorDb,
    );
  }
}

class _BinPeak {
  _BinPeak(this.bin, this.db);
  final int bin;
  final double db;
}
