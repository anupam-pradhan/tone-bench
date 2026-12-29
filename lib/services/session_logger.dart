import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SplLogEntry {
  const SplLogEntry({
    required this.elapsedSec,
    required this.splDb,
    required this.peakDb,
    required this.dominantHz,
  });

  final double elapsedSec;
  final double splDb;
  final double peakDb;
  final double dominantHz;

  Map<String, dynamic> toJson() => {
        't': elapsedSec,
        's': splDb,
        'p': peakDb,
        'f': dominantHz,
      };

  factory SplLogEntry.fromJson(Map<String, dynamic> j) => SplLogEntry(
        elapsedSec: (j['t'] as num).toDouble(),
        splDb: (j['s'] as num).toDouble(),
        peakDb: (j['p'] as num).toDouble(),
        dominantHz: (j['f'] as num).toDouble(),
      );
}

class SplSessionRecord {
  const SplSessionRecord({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.durationSec,
    required this.minDb,
    required this.maxDb,
    required this.laeqDb,
    required this.entries,
  });

  final String id;
  final String name;
  final DateTime startedAt;
  final double durationSec;
  final double minDb;
  final double maxDb;
  final double laeqDb;
  final List<SplLogEntry> entries;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'startedAt': startedAt.toIso8601String(),
        'durationSec': durationSec,
        'minDb': minDb,
        'maxDb': maxDb,
        'laeqDb': laeqDb,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory SplSessionRecord.fromJson(Map<String, dynamic> j) => SplSessionRecord(
        id: j['id'] as String,
        name: j['name'] as String,
        startedAt:
            DateTime.tryParse(j['startedAt'] as String? ?? '') ?? DateTime.now(),
        durationSec: (j['durationSec'] as num).toDouble(),
        minDb: (j['minDb'] as num).toDouble(),
        maxDb: (j['maxDb'] as num).toDouble(),
        laeqDb: (j['laeqDb'] as num).toDouble(),
        entries: ((j['entries'] as List?) ?? const [])
            .map((e) => SplLogEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Long-term SPL noise-exposure session logger with persistent history & CSV export.
class SessionLogger extends ChangeNotifier {
  static const _storageKey = 'spectral_scan_spl_sessions_v1';

  bool _recording = false;
  DateTime? _startedAt;
  final List<SplLogEntry> _activeEntries = [];
  List<SplSessionRecord> _sessions = [];

  bool get isRecording => _recording;
  int get activeSampleCount => _activeEntries.length;
  List<SplSessionRecord> get sessions => List.unmodifiable(_sessions);

  double get activeDurationSec => _startedAt == null
      ? 0.0
      : DateTime.now().difference(_startedAt!).inMilliseconds / 1000.0;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List<dynamic>;
      _sessions = list
          .map((e) => SplSessionRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      notifyListeners();
    } catch (_) {}
  }

  void startSession() {
    _activeEntries.clear();
    _startedAt = DateTime.now();
    _recording = true;
    notifyListeners();
  }

  void recordSample({
    required double splDb,
    required double peakDb,
    required double dominantHz,
  }) {
    if (!_recording || _startedAt == null) return;
    _activeEntries.add(
      SplLogEntry(
        elapsedSec: activeDurationSec,
        splDb: splDb.clamp(0.0, 140.0),
        peakDb: peakDb.clamp(0.0, 140.0),
        dominantHz: dominantHz,
      ),
    );
    if (_activeEntries.length > 3600) {
      _activeEntries.removeAt(0);
    }
    notifyListeners();
  }

  Future<SplSessionRecord?> stopAndSave({String? customName}) async {
    if (!_recording || _startedAt == null) return null;
    _recording = false;
    final dur = activeDurationSec;
    if (_activeEntries.isEmpty) {
      notifyListeners();
      return null;
    }
    double minV = 140.0;
    double maxV = 0.0;
    double sumPow = 0.0;
    for (final e in _activeEntries) {
      if (e.splDb < minV) minV = e.splDb;
      if (e.splDb > maxV) maxV = e.splDb;
      sumPow += math.pow(10.0, e.splDb / 10.0).toDouble();
    }
    final laeq = 10.0 * (math.log(math.max(1e-12, sumPow / _activeEntries.length)) / math.ln10);
    final rec = SplSessionRecord(
      id: 'log_${DateTime.now().millisecondsSinceEpoch}',
      name: customName ??
          'Log ${_startedAt!.month}/${_startedAt!.day} ${_startedAt!.hour.toString().padLeft(2, '0')}:${_startedAt!.minute.toString().padLeft(2, '0')}',
      startedAt: _startedAt!,
      durationSec: dur,
      minDb: minV,
      maxDb: maxV,
      laeqDb: laeq,
      entries: List<SplLogEntry>.from(_activeEntries),
    );
    _sessions = [rec, ..._sessions.take(29)];
    _activeEntries.clear();
    _startedAt = null;
    await _persist();
    notifyListeners();
    return rec;
  }

  Future<void> deleteSession(String id) async {
    _sessions.removeWhere((s) => s.id == id);
    await _persist();
    notifyListeners();
  }

  Future<bool> exportSessionCsv(SplSessionRecord s) async {
    try {
      final buf = StringBuffer()
        ..writeln('# SpectralScan Pro Noise Log: ${s.name}')
        ..writeln('# Started: ${s.startedAt.toIso8601String()}')
        ..writeln('# Duration: ${s.durationSec.toStringAsFixed(1)} s')
        ..writeln('# Min: ${s.minDb.toStringAsFixed(1)} dB, Max: ${s.maxDb.toStringAsFixed(1)} dB, LAeq: ${s.laeqDb.toStringAsFixed(1)} dB')
        ..writeln('elapsed_sec,spl_db,peak_db,dominant_hz');
      for (final e in s.entries) {
        buf.writeln(
          '${e.elapsedSec.toStringAsFixed(2)},${e.splDb.toStringAsFixed(2)},${e.peakDb.toStringAsFixed(2)},${e.dominantHz.toStringAsFixed(1)}',
        );
      }
      final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'text/csv',
              name: 'spectralscan_log_${s.id}.csv',
            ),
          ],
          text: 'SpectralScan Pro SPL Session Log: ${s.name}',
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_sessions.map((s) => s.toJson()).toList()),
      );
    } catch (_) {}
  }
}
