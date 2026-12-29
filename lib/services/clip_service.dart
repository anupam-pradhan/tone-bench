import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tonebench/dsp/audio_clip.dart';
import 'package:tonebench/dsp/wav_decoder.dart';
import 'package:tonebench/services/device_service.dart';

/// The chosen file could not be read as sound.
class ClipFormatException implements Exception {}

class ClipService {
  ClipService._();

  static const extensions = ['wav', 'mp3', 'm4a', 'aac', 'flac', 'ogg', 'opus'];

  /// Longer files are cut here, so that they fit in memory.
  static const maxSeconds = 180;

  static const _rate = 48000;

  /// Lets the user choose a file. Returns null when they cancel.
  static Future<AudioClip?> pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    if (files.isEmpty) return null;
    return open(files.first.name, await files.first.readAsBytes());
  }

  static Future<AudioClip> open(String name, Uint8List bytes) async {
    final wav = await compute(_decodeWav, bytes);
    if (wav != null) return AudioClip(name: name, samples: wav);

    final samples = await _decodeOnDevice(bytes);
    if (samples == null || samples.isEmpty) throw ClipFormatException();
    return AudioClip(name: name, samples: samples);
  }

  static Float32List? _decodeWav(Uint8List bytes) {
    final wav = WavDecoder.decode(bytes);
    if (wav == null) return null;
    final keep = wav.monoSamples.length.clamp(0, wav.sampleRate * maxSeconds);
    return AudioClip.resample(
      Float32List.fromList(wav.monoSamples.sublist(0, keep)),
      wav.sampleRate,
      _rate,
    );
  }

  /// Compressed formats are decoded by Android itself.
  static Future<Float32List?> _decodeOnDevice(Uint8List bytes) async {
    if (kIsWeb) return null;
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final source = File('${dir.path}/clip_$stamp');
    final output = File('${dir.path}/clip_$stamp.pcm');
    try {
      await source.writeAsBytes(bytes);
      final rate = await DeviceService.decodeAudio(source.path, output.path, maxSeconds);
      if (rate == null) return null;
      return await compute(_readPcm, (await output.readAsBytes(), rate));
    } finally {
      for (final f in [source, output]) {
        if (await f.exists()) await f.delete();
      }
    }
  }

  static Float32List _readPcm((Uint8List, int) input) {
    final (bytes, rate) = input;
    final view = ByteData.sublistView(bytes);
    final samples = Float32List(bytes.length ~/ 2);
    for (int i = 0; i < samples.length; i++) {
      samples[i] = view.getInt16(i * 2, Endian.little) / 32768;
    }
    return AudioClip.resample(samples, rate, _rate);
  }
}
