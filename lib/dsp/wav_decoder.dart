import 'dart:typed_data';

class DecodedWav {
  const DecodedWav({
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.monoSamples,
    required this.durationSec,
  });

  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final Float64List monoSamples;
  final double durationSec;
}

/// Reads 8, 16, 24 and 32-bit PCM and 32-bit float WAV files.
class WavDecoder {
  WavDecoder._();

  static DecodedWav? decode(Uint8List bytes) {
    if (bytes.lengthInBytes < 44) return null;
    final view = ByteData.sublistView(bytes);

    String ascii(int offset, int len) => String.fromCharCodes(bytes.sublist(offset, offset + len));

    if (ascii(0, 4) != 'RIFF' || ascii(8, 4) != 'WAVE') return null;

    int offset = 12;
    int audioFormat = 1;
    int channels = 1;
    int sampleRate = 48000;
    int bitsPerSample = 16;
    int? dataOffset;
    int dataSize = 0;

    while (offset + 8 <= bytes.lengthInBytes) {
      final chunkId = ascii(offset, 4);
      final chunkSize = view.getUint32(offset + 4, Endian.little);
      final payloadStart = offset + 8;
      if (chunkId == 'fmt ' && chunkSize >= 16 && payloadStart + 16 <= bytes.lengthInBytes) {
        audioFormat = view.getUint16(payloadStart, Endian.little);
        channels = view.getUint16(payloadStart + 2, Endian.little);
        sampleRate = view.getUint32(payloadStart + 4, Endian.little);
        bitsPerSample = view.getUint16(payloadStart + 14, Endian.little);
        // "Extensible" files keep the real format further on.
        if (audioFormat == 0xFFFE && chunkSize >= 26 && payloadStart + 26 <= bytes.lengthInBytes) {
          audioFormat = view.getUint16(payloadStart + 24, Endian.little);
        }
      } else if (chunkId == 'data') {
        dataOffset = payloadStart;
        dataSize = chunkSize.clamp(0, bytes.lengthInBytes - payloadStart);
        break;
      }
      offset = payloadStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataOffset == null || channels < 1 || sampleRate <= 0) return null;
    // Compressed sound can also sit inside a WAV file. Let the phone decode that.
    if (audioFormat != 1 && audioFormat != 3) return null;
    final bytesPerSample = bitsPerSample ~/ 8;
    final frameBytes = bytesPerSample * channels;
    if (frameBytes <= 0) return null;

    final frameCount = dataSize ~/ frameBytes;
    if (frameCount == 0) return null;

    final mono = Float64List(frameCount);
    final invCh = 1.0 / channels;

    for (int f = 0; f < frameCount; f++) {
      double sum = 0.0;
      final base = dataOffset + f * frameBytes;
      for (int c = 0; c < channels; c++) {
        final pos = base + c * bytesPerSample;
        if (pos + bytesPerSample > bytes.lengthInBytes) break;
        if (audioFormat == 3 && bitsPerSample == 32) {
          sum += view.getFloat32(pos, Endian.little);
        } else if (bitsPerSample == 16) {
          sum += view.getInt16(pos, Endian.little) / 32768.0;
        } else if (bitsPerSample == 24) {
          int v = bytes[pos] | (bytes[pos + 1] << 8) | (bytes[pos + 2] << 16);
          if ((v & 0x800000) != 0) v |= ~0xFFFFFF;
          sum += v / 8388608.0;
        } else if (bitsPerSample == 32 && audioFormat == 1) {
          sum += view.getInt32(pos, Endian.little) / 2147483648.0;
        } else if (bitsPerSample == 8) {
          sum += (bytes[pos] - 128) / 128.0;
        } else {
          return null;
        }
      }
      mono[f] = (sum * invCh).clamp(-1.0, 1.0);
    }

    return DecodedWav(
      sampleRate: sampleRate,
      channels: channels,
      bitsPerSample: bitsPerSample,
      monoSamples: mono,
      durationSec: frameCount / sampleRate,
    );
  }
}
