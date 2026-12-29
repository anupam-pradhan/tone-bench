import 'package:flutter/services.dart';

class AudioInputDeviceInfo {
  const AudioInputDeviceInfo({
    required this.id,
    required this.name,
    required this.type,
    required this.isUsb,
    required this.maxSampleRate,
  });

  final int id;
  final String name;
  final String type;
  final bool isUsb;
  final int maxSampleRate;
}

/// Dart interface to native Android AudioManager & WindowManager controls.
class AndroidHardwareService {
  AndroidHardwareService._();

  static const _channel = MethodChannel('com.spectralscan.pro/audio_hw');

  static Future<List<AudioInputDeviceInfo>> getInputDevices() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getInputDevices');
      if (raw == null) return const [];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return AudioInputDeviceInfo(
          id: (m['id'] as num?)?.toInt() ?? 0,
          name: m['name'] as String? ?? 'Microphone',
          type: m['type'] as String? ?? 'Internal Mic',
          isUsb: m['isUsb'] as bool? ?? false,
          maxSampleRate: (m['maxSampleRate'] as num?)?.toInt() ?? 48000,
        );
      }).toList();
    } catch (_) {
      return const [
        AudioInputDeviceInfo(
          id: 0,
          name: 'Built-in Microphone',
          type: 'Internal Mic',
          isUsb: false,
          maxSampleRate: 48000,
        ),
      ];
    }
  }

  static Future<void> setKeepScreenOn(bool enable) async {
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'enable': enable});
    } catch (_) {}
  }
}
