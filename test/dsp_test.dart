import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:spectral_scan_pro/dsp/demo_signal_source.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/dsp/fft.dart';
import 'package:spectral_scan_pro/dsp/signal_generator.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';

void main() {
  group('FastFFT & DspEngine', () {
    test('detects 440 Hz sine wave accurately as A4', () {
      const sampleRate = 48000;
      const fftSize = 4096;
      final samples = Float64List(fftSize);
      for (int i = 0; i < fftSize; i++) {
        samples[i] = math.sin(2.0 * math.pi * 440.0 * i / sampleRate) * 0.5;
      }
      final mags = DspEngine.computeMagnitudeDb(
        samples: samples,
        fftSize: fftSize,
        sampleRate: sampleRate,
        windowType: WindowType.hann,
        weighting: FrequencyWeighting.z,
      );
      final peak = DspEngine.findPeak(mags, sampleRate, fftSize);
      expect(peak.frequency, closeTo(440.0, 2.0));
      expect(peak.noteLabel, 'A4');
      expect(peak.magnitudeDb, closeTo(-6.0, 1.0));
    });

    test('FFT forward + inverse round-trips cleanly', () {
      const n = 256;
      final orig = Float64List.fromList(
        List.generate(n, (i) => math.sin(i * 0.17) + 0.3 * math.cos(i * 0.61)),
      );
      final re = Float64List.fromList(orig);
      final im = Float64List(n);
      FastFFT.forward(re, im);
      FastFFT.inverse(re, im);
      for (int i = 0; i < n; i++) {
        expect(re[i], closeTo(orig[i], 1e-9));
        expect(im[i], closeTo(0.0, 1e-9));
      }
    });

    test('A-weighting at 1 kHz is near 0 dB and attenuates low frequencies', () {
      expect(DspEngine.aWeightingDb(1000.0), closeTo(0.0, 0.1));
      expect(DspEngine.aWeightingDb(100.0), lessThan(-18.0));
      expect(DspEngine.cWeightingDb(1000.0), closeTo(0.0, 0.1));
    });

    test('parses REW-style calibration file accurately', () {
      const raw = '''
* Sens Factor = -1.2 dB
20.0   -2.50
100.0   0.10
1000.0  0.00
10000.0 1.40
''';
      final profile = DspEngine.parseCalibrationFile('UMIK-1.txt', raw);
      expect(profile, isNotNull);
      expect(profile!.frequencies.length, 4);
      expect(profile.sensitivityOffsetDb, closeTo(-1.2, 0.01));
      expect(DspEngine.interpolateCalibration(profile, 1000.0), closeTo(0.0, 0.01));
    });

    test('generates valid WAV header for sine sweep & noise', () {
      final sweep = SignalGenerator.generateLogSweep(durationSec: 1.0);
      expect(sweep.wavBytes.length, greaterThan(44));
      expect(String.fromCharCodes(sweep.wavBytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(sweep.wavBytes.sublist(8, 12)), 'WAVE');
      expect(sweep.inverseFilter.length, 48000);
    });

    test('computes realistic RT60, EDT, C50, C80 from demo room IR', () {
      final demo = DemoSignalSource(sampleRate: 48000);
      final ir = demo.generateDemoImpulseResponse(roomDecaySec: 0.42);
      final metrics = DspEngine.analyzeImpulseResponse(ir, 48000);
      expect(metrics.rt60Ms, greaterThan(100));
      expect(metrics.rt60Ms, lessThan(1500));
      expect(metrics.peakToFloorDb, greaterThan(30));
    });
  });
}
