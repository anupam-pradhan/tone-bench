import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/dsp/noise_stats.dart';

/// One point of a noise log. Long logs cover more than a second per point.
class SplLogEntry {
  const SplLogEntry({required this.span, required this.dominantHz});

  final LevelSpan span;
  final double dominantHz;

  double get elapsedSec => span.startSec;
  double get splDb => span.db;
  double get peakDb => span.peakDb;

  /// Stored as a short list, because a log can hold thousands of points.
  List<double> toJson() => [
    _round(span.startSec),
    _round(span.seconds),
    _round(span.db),
    _round(span.peakDb),
    _round(dominantHz),
  ];

  factory SplLogEntry.fromJson(List<dynamic> j) {
    final v = [for (final n in j) (n as num).toDouble()];
    return SplLogEntry(
      span: LevelSpan(startSec: v[0], seconds: v[1], db: v[2], peakDb: v[3]),
      dominantHz: v[4],
    );
  }

  static double _round(double v) => (v * 100).roundToDouble() / 100;

  /// One point for both, with the tone of the louder one.
  static SplLogEntry join(SplLogEntry a, SplLogEntry b) => SplLogEntry(
    span: joinPairs([a.span, b.span]).single,
    dominantHz: b.splDb > a.splDb ? b.dominantHz : a.dominantHz,
  );

  static List<SplLogEntry> halve(List<SplLogEntry> entries) => [
    for (int i = 0; i < entries.length; i += 2)
      i + 1 < entries.length ? join(entries[i], entries[i + 1]) : entries[i],
  ];
}

/// Something the user heard and noted while a log was running.
class NoiseMark {
  const NoiseMark({required this.sec, required this.what});

  final double sec;

  /// One of [choices], in English. Translated when it is shown.
  final String what;

  static const choices = [
    'Music',
    'Voices',
    'Footsteps',
    'Dog',
    'Traffic',
    'Building work',
    'Machine',
    'Other',
  ];

  Map<String, dynamic> toJson() => {'sec': sec, 'what': what};

  factory NoiseMark.fromJson(Map<String, dynamic> j) =>
      NoiseMark(sec: (j['sec'] as num).toDouble(), what: j['what'] as String);
}

class SplSessionRecord {
  const SplSessionRecord({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.durationSec,
    required this.weighting,
    required this.limitDb,
    required this.entries,
    this.note = '',
    this.marks = const [],
  });

  final String id;
  final String name;

  /// What the user wrote about the noise.
  final String note;
  final DateTime startedAt;
  final double durationSec;

  /// The letter A, C or Z.
  final String weighting;

  /// Sound above this level was counted as a loud moment.
  final double limitDb;
  final List<SplLogEntry> entries;
  final List<NoiseMark> marks;

  List<LevelSpan> get spans => [for (final e in entries) e.span];
  NoiseStats get stats => NoiseStats.of(spans);
  List<LoudEvent> get loudEvents => findLoudEvents(spans, limitDb);
  double get maxDb => entries.fold(0, (m, e) => math.max(m, e.peakDb));
  double get minDb => entries.fold(140, (m, e) => math.min(m, e.splDb));

  /// The noise share of a day is only defined for A-weighted levels.
  bool get hasDose => weighting == 'A';

  DateTime timeAt(double sec) => startedAt.add(Duration(milliseconds: (sec * 1000).round()));

  SplSessionRecord copyWith({String? name, String? note, List<NoiseMark>? marks}) =>
      SplSessionRecord(
        id: id,
        name: name ?? this.name,
        note: note ?? this.note,
        startedAt: startedAt,
        durationSec: durationSec,
        weighting: weighting,
        limitDb: limitDb,
        entries: entries,
        marks: marks ?? this.marks,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (note.isNotEmpty) 'note': note,
    'startedAt': startedAt.toIso8601String(),
    'durationSec': durationSec,
    'weighting': weighting,
    'limitDb': limitDb,
    'entries': [for (final e in entries) e.toJson()],
    if (marks.isNotEmpty) 'marks': [for (final m in marks) m.toJson()],
  };

  factory SplSessionRecord.fromJson(Map<String, dynamic> j) => SplSessionRecord(
    id: j['id'] as String,
    name: j['name'] as String,
    note: j['note'] as String? ?? '',
    startedAt: DateTime.parse(j['startedAt'] as String),
    durationSec: (j['durationSec'] as num).toDouble(),
    weighting: j['weighting'] as String,
    limitDb: (j['limitDb'] as num).toDouble(),
    entries: [for (final e in j['entries'] as List) SplLogEntry.fromJson(e as List)],
    marks: [
      for (final m in j['marks'] as List? ?? const [])
        NoiseMark.fromJson(m as Map<String, dynamic>),
    ],
  );

  String toCsv() {
    final s = stats;
    final buf = StringBuffer()
      ..writeln('# ToneBench noise log: ${name.replaceAll(RegExp(r'[\r\n]+'), ' ')}')
      ..writeln('# Started: ${startedAt.toIso8601String()}')
      ..writeln('# Duration: ${durationSec.round()} s')
      ..write(note.isEmpty ? '' : '# Note: ${note.replaceAll(RegExp(r'[\r\n]+'), ' ')}\n')
      ..writeln('# L${weighting}eq ${s.leqDb.toStringAsFixed(1)} dB')
      ..writeln('# Highest ${maxDb.toStringAsFixed(1)} dB, lowest ${minDb.toStringAsFixed(1)} dB')
      ..writeln(
        '# L10 ${s.l10Db.toStringAsFixed(1)}, L50 ${s.l50Db.toStringAsFixed(1)}, L90 ${s.l90Db.toStringAsFixed(1)} dB',
      );
    if (hasDose) {
      buf.writeln('# Daily noise (NIOSH 85 dB, 3 dB): ${s.dosePercent.toStringAsFixed(1)} %');
    }
    buf
      ..writeln('# Moments above ${limitDb.round()} dB: ${loudEvents.length}')
      ..writeAll([
        for (final m in marks) '# Heard at ${timeAt(m.sec).toIso8601String()}: ${m.what}\n',
      ])
      ..writeln('# A phone is not a certified sound level meter.')
      ..writeln('time,elapsed_sec,length_sec,average_db,highest_db,strongest_hz');
    for (final e in entries) {
      buf.writeln(
        '${timeAt(e.elapsedSec).toIso8601String()},${e.elapsedSec.toStringAsFixed(1)},'
        '${e.span.seconds.toStringAsFixed(1)},${e.splDb.toStringAsFixed(1)},'
        '${e.peakDb.toStringAsFixed(1)},${e.dominantHz.toStringAsFixed(1)}',
      );
    }
    return buf.toString();
  }
}

/// Saves loudness over time. A long log keeps its full length by storing
/// fewer, longer points, and an unfinished log survives the app being closed.
class SessionLogger extends ChangeNotifier {
  static const _storageKey = 'tonebench_noise_logs_v2';
  static const _draftKey = 'tonebench_noise_log_draft_v2';
  static const maxEntries = 3600;
  static const maxSessions = 30;
  static const _draftEvery = Duration(minutes: 1);

  bool _disposed = false;
  bool _recording = false;
  bool _storageFailed = false;
  DateTime? _startedAt;
  DateTime _lastDraft = DateTime.now();
  String _weighting = 'A';
  double _limitDb = 70;
  List<SplLogEntry> _active = const [];
  List<NoiseMark> _marks = const [];

  /// How many seconds each point covers. Doubles when a log gets long.
  double _pointSec = 1;
  List<SplSessionRecord> _sessions = const [];

  bool get isRecording => _recording;
  double get limitDb => _limitDb;

  /// The last save did not reach the phone's storage.
  bool get storageFailed => _storageFailed;
  int get activeSampleCount => _active.length;
  List<SplSessionRecord> get sessions => List.unmodifiable(_sessions);

  double get activeDurationSec =>
      _startedAt == null ? 0.0 : DateTime.now().difference(_startedAt!).inMilliseconds / 1000.0;

  /// The running log as it would be saved now, or null when nothing is running.
  SplSessionRecord? get active => !_recording || _active.isEmpty ? null : _snapshot();

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        _sessions = [
          for (final e in jsonDecode(raw) as List)
            SplSessionRecord.fromJson(e as Map<String, dynamic>),
        ];
      }
      final draft = prefs.getString(_draftKey);
      if (draft != null) {
        final saved = SplSessionRecord.fromJson(jsonDecode(draft) as Map<String, dynamic>);
        if (_sessions.every((s) => s.id != saved.id)) {
          _sessions = [saved, ..._sessions.take(maxSessions - 1)];
        }
        if (await _persist()) await prefs.remove(_draftKey);
      }
    } catch (e) {
      debugPrint('Noise logs could not be read: $e');
      _storageFailed = true;
    }
    notifyListeners();
  }

  void startSession({String weighting = 'A', double limitDb = 70}) {
    _active = const [];
    _marks = const [];
    _pointSec = 1;
    _weighting = weighting;
    _limitDb = limitDb;
    _startedAt = DateTime.now();
    _lastDraft = _startedAt!;
    _recording = true;
    notifyListeners();
  }

  /// Adds the last [seconds] of sound, which ended now.
  void recordSample({
    required double splDb,
    required double peakDb,
    required double dominantHz,
    double seconds = 1,
    double? atSec,
  }) {
    if (!_recording) return;
    final entry = SplLogEntry(
      span: LevelSpan(
        startSec: atSec ?? math.max(0, activeDurationSec - seconds),
        seconds: seconds,
        db: splDb.clamp(0.0, 140.0),
        peakDb: peakDb.clamp(0.0, 140.0),
      ),
      dominantHz: dominantHz,
    );
    final last = _active.lastOrNull;
    final fits = last != null && last.span.seconds + seconds <= _pointSec * 1.25;
    final next = fits
        ? [..._active.take(_active.length - 1), SplLogEntry.join(last, entry)]
        : [..._active, entry];
    // All points get longer together, so the first hour stays as exact as the last.
    if (next.length > maxEntries) {
      _active = SplLogEntry.halve(next);
      _pointSec *= 2;
    } else {
      _active = next;
    }
    if (DateTime.now().difference(_lastDraft) >= _draftEvery) {
      _lastDraft = DateTime.now();
      _saveDraft();
    }
    notifyListeners();
  }

  /// Notes what is heard right now in the running log.
  void addMark(String what, {double? atSec}) {
    if (!_recording) return;
    _marks = [..._marks, NoiseMark(sec: atSec ?? activeDurationSec, what: what)];
    notifyListeners();
  }

  SplSessionRecord _snapshot() {
    final at = _startedAt!;
    String two(int n) => n.toString().padLeft(2, '0');
    return SplSessionRecord(
      id: 'log_${at.millisecondsSinceEpoch}',
      name: '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}',
      startedAt: at,
      durationSec: _active.last.span.startSec + _active.last.span.seconds,
      weighting: _weighting,
      limitDb: _limitDb,
      entries: _active,
      marks: _marks,
    );
  }

  Future<SplSessionRecord?> stopAndSave() async {
    final record = active;
    _recording = false;
    _startedAt = null;
    _active = const [];
    _marks = const [];
    if (record != null) {
      _sessions = [record, ..._sessions.take(maxSessions - 1)];
      if (await _persist()) await _clearDraft();
    }
    notifyListeners();
    return record;
  }

  Future<void> renameSession(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    await _replace(id, (s) => s.copyWith(name: clean));
  }

  Future<void> setNote(String id, String note) =>
      _replace(id, (s) => s.copyWith(note: note.trim()));

  Future<void> removeMark(String id, NoiseMark mark) => _replace(
    id,
    (s) => s.copyWith(
      marks: [
        for (final m in s.marks)
          if (!identical(m, mark)) m,
      ],
    ),
  );

  Future<void> _replace(String id, SplSessionRecord Function(SplSessionRecord) change) async {
    _sessions = [for (final s in _sessions) s.id == id ? change(s) : s];
    await _persist();
    notifyListeners();
  }

  Future<void> deleteSession(String id) async {
    _sessions = [
      for (final s in _sessions)
        if (s.id != id) s,
    ];
    await _persist();
    notifyListeners();
  }

  Future<bool> exportSessionCsv(SplSessionRecord s) =>
      shareFile(s, Uint8List.fromList(utf8.encode(s.toCsv())), 'text/csv', 'csv');

  Future<bool> shareFile(SplSessionRecord s, Uint8List bytes, String type, String ending) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: type, name: 'tonebench_${s.id}.$ending')],
          text: 'ToneBench: ${s.name}',
        ),
      );
      return true;
    } catch (e) {
      debugPrint('Noise log could not be shared: $e');
      return false;
    }
  }

  Future<void> _saveDraft() async {
    final record = active;
    if (record == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Saving may finish after the log was stopped, which removes the draft.
      if (_recording) await prefs.setString(_draftKey, jsonEncode(record.toJson()));
    } catch (e) {
      debugPrint('Noise log draft could not be saved: $e');
      _storageFailed = true;
    }
  }

  Future<void> _clearDraft() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_draftKey);
    } catch (e) {
      debugPrint('Noise log draft could not be removed: $e');
    }
  }

  Future<bool> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(
        _storageKey,
        jsonEncode([for (final s in _sessions) s.toJson()]),
      );
      _storageFailed = !ok;
      return ok;
    } catch (e) {
      debugPrint('Noise logs could not be saved: $e');
      _storageFailed = true;
      return false;
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
