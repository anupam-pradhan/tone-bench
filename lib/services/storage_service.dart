import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';

class StorageService {
  StorageService._();

  static const _settingsKey = 'spectral_scan_pro_settings_v1';
  static const _curvesKey = 'spectral_scan_pro_curves_v1';
  static const _calKey = 'spectral_scan_pro_calibration_v1';

  static Future<AppSettings> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_settingsKey);
      if (raw == null) return const AppSettings();
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  static Future<void> saveSettings(AppSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
    } catch (_) {}
  }

  static Future<List<MeasurementCurve>> loadCurves() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_curvesKey);
      if (raw == null || raw.isEmpty) return [];
      return MeasurementCurve.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveCurves(List<MeasurementCurve> curves) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_curvesKey, MeasurementCurve.encodeList(curves));
    } catch (_) {}
  }

  static Future<CalibrationProfile?> loadCalibration() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_calKey);
      if (raw == null || raw.isEmpty) return null;
      return CalibrationProfile.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveCalibration(CalibrationProfile? profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (profile == null) {
        await prefs.remove(_calKey);
      } else {
        await prefs.setString(_calKey, jsonEncode(profile.toJson()));
      }
    } catch (_) {}
  }
}
