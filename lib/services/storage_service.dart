import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/models/analyzer_models.dart';

class StorageService {
  StorageService._();

  static const _settingsKey = 'tonebench_settings_v1';
  static const _curvesKey = 'tonebench_curves_v1';
  static const _projectsKey = 'tonebench_projects_v1';
  static const _calKey = 'tonebench_calibration_v1';
  static const _targetKey = 'tonebench_target_v1';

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

  static Future<List<MeasurementProject>> loadProjects() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_projectsKey);
      if (raw == null || raw.isEmpty) return [];
      return (jsonDecode(raw) as List)
          .map((e) => MeasurementProject.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveProjects(List<MeasurementProject> projects) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_projectsKey, jsonEncode(projects.map((p) => p.toJson()).toList()));
    } catch (_) {}
  }

  static Future<CalibrationProfile?> loadCalibration() => _loadProfile(_calKey);

  static Future<void> saveCalibration(CalibrationProfile? p) => _saveProfile(_calKey, p);

  /// The target line that the user loaded from a file.
  static Future<CalibrationProfile?> loadTarget() => _loadProfile(_targetKey);

  static Future<void> saveTarget(CalibrationProfile? p) => _saveProfile(_targetKey, p);

  static Future<CalibrationProfile?> _loadProfile(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      return CalibrationProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveProfile(String key, CalibrationProfile? profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (profile == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(profile.toJson()));
      }
    } catch (_) {}
  }
}
