import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/models/analyzer_models.dart';

/// A piece of sound to replay on the charts: a recording or an opened file.
class AudioClip {
  AudioClip({required this.name, required this.samples, this.sampleRate = 48000});

  final String name;
  final Float32List samples;
  final int sampleRate;

  double get durationSec => samples.length / sampleRate;

  /// Changes the sample rate with a windowed-sinc filter, which keeps the high
  /// frequencies clean instead of folding them down.
  static Float32List resample(Float32List input, int from, int to) {
    if (from == to || input.isEmpty) return input;
    const half = 16;
    const steps = 256;
    final cutoff = math.min(1.0, to / from);
    final reach = (half / cutoff).ceil();
    final table = Float64List((reach * steps) + 2);
    for (int i = 0; i < table.length; i++) {
      final x = i / steps;
      final w = x >= reach ? 0.0 : 0.5 + 0.5 * math.cos(math.pi * x / reach);
      final a = math.pi * x * cutoff;
      table[i] = (a == 0 ? 1.0 : math.sin(a) / a) * w * cutoff;
    }
    final out = Float32List((input.length * to / from).floor());
    final step = from / to;
    for (int i = 0; i < out.length; i++) {
      final pos = i * step;
      final base = pos.floor();
      double sum = 0;
      for (int k = base - reach + 1; k <= base + reach; k++) {
        if (k < 0 || k >= input.length) continue;
        final d = (pos - k).abs() * steps;
        final j = d.floor();
        if (j + 1 >= table.length) continue;
        sum += input[k] * (table[j] + (table[j + 1] - table[j]) * (d - j));
      }
      out[i] = sum;
    }
    return out;
  }

  /// A mono 16-bit WAV file of the whole clip.
  Uint8List toWav() {
    final data = ByteData(44 + samples.length * 2);
    writeWavHeader(data, sampleRate: sampleRate, bits: 16, format: 1, frames: samples.length);
    for (int i = 0; i < samples.length; i++) {
      data.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }

  static void writeWavHeader(
    ByteData d, {
    required int sampleRate,
    required int bits,
    required int format,
    required int frames,
  }) {
    void ascii(int at, String s) {
      for (int i = 0; i < s.length; i++) {
        d.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    final bytes = bits ~/ 8;
    ascii(0, 'RIFF');
    d.setUint32(4, 36 + frames * bytes, Endian.little);
    ascii(8, 'WAVEfmt ');
    d.setUint32(16, 16, Endian.little);
    d.setUint16(20, format, Endian.little);
    d.setUint16(22, 1, Endian.little);
    d.setUint32(24, sampleRate, Endian.little);
    d.setUint32(28, sampleRate * bytes, Endian.little);
    d.setUint16(32, bytes, Endian.little);
    d.setUint16(34, bits, Endian.little);
    ascii(36, 'data');
    d.setUint32(40, frames * bytes, Endian.little);
  }

  /// Level, highest point, strongest tone and average spectrum of the clip.
  ClipSummary summarize() {
    double sum = 0;
    double top = 0;
    for (final s in samples) {
      sum += s * s;
      top = math.max(top, s.abs().toDouble());
    }
    const fft = 8192;
    final power = Float64List(fft ~/ 2 + 1);
    final room = math.max(0, samples.length - fft);
    final blocks = math.min(120, room ~/ (fft ~/ 2) + 1);
    final frame = Float64List(fft);
    for (int b = 0; b < blocks; b++) {
      final start = blocks == 1 ? 0 : (room * b / (blocks - 1)).floor();
      for (int i = 0; i < fft; i++) {
        frame[i] = start + i < samples.length ? samples[start + i] : 0;
      }
      final db = DspEngine.computeMagnitudeDb(
        samples: frame,
        fftSize: fft,
        sampleRate: sampleRate,
        windowType: WindowType.hann,
        weighting: FrequencyWeighting.z,
      );
      for (int i = 0; i < power.length; i++) {
        power[i] += math.pow(10.0, db[i] / 10) / blocks;
      }
    }
    final db = Float64List(power.length);
    for (int i = 0; i < db.length; i++) {
      db[i] = 10 * DspEngine.log10(math.max(power[i], 1e-16));
    }
    final smooth = DspEngine.applyOctaveSmoothing(db, OctaveSmoothing.oct12);
    const points = 240;
    final freqs = Float64List(points);
    final levels = Float64List(points);
    for (int i = 0; i < points; i++) {
      final f = 20.0 * math.pow(1000.0, i / (points - 1));
      final bin = (f * fft / sampleRate).clamp(1.0, db.length - 2.0);
      final lo = bin.floor();
      freqs[i] = f;
      levels[i] = smooth[lo] + (smooth[lo + 1] - smooth[lo]) * (bin - lo);
    }
    final rms = samples.isEmpty ? 0.0 : math.sqrt(sum / samples.length);
    return ClipSummary(
      levelDb: 20 * DspEngine.log10(math.max(rms, 1e-6)),
      peakDb: 20 * DspEngine.log10(math.max(top, 1e-6)),
      strongest: DspEngine.findPeak(db, sampleRate, fft),
      frequencies: freqs,
      spectrumDb: levels,
    );
  }
}

class ClipSummary {
  const ClipSummary({
    required this.levelDb,
    required this.peakDb,
    required this.strongest,
    required this.frequencies,
    required this.spectrumDb,
  });

  final double levelDb;
  final double peakDb;
  final PeakInfo strongest;
  final Float64List frequencies;
  final Float64List spectrumDb;
}
