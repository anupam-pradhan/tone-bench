import 'package:flutter/services.dart';

/// Small bridge to Android features that have no Flutter plugin here. Every
/// call is safe to make on other systems, where it reports "unknown".
class DeviceService {
  DeviceService._();

  static const _channel = MethodChannel('com.tonebench.analyzer/device');

  static Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> setKeepScreenOn(bool enable) =>
      _call<bool>('setKeepScreenOn', {'enable': enable});

  /// Whether the phone promises sound without its own processing. Null if unknown.
  static Future<bool?> supportsRawMicrophone() => _call<bool>('supportsRawMicrophone');

  /// The name of the microphone Android is recording from right now.
  static Future<String?> activeMicrophone() => _call<String>('activeMicrophone');

  /// Decodes [source] into mono 16-bit samples in [output]. Returns the sample
  /// rate, or null when the format is not supported.
  static Future<int?> decodeAudio(String source, String output, int maxSeconds) =>
      _call<int>('decodeAudio', {'source': source, 'output': output, 'maxSeconds': maxSeconds});
}
