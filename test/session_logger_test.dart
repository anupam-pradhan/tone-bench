import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/services/noise_report.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/widgets/speaker_match_view.dart';

void _feed(SessionLogger logger, int seconds, double Function(int) level) {
  for (int i = 0; i < seconds; i++) {
    logger.recordSample(
      splDb: level(i),
      peakDb: level(i) + 2,
      dominantHz: 100,
      atSec: i.toDouble(),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a whole night keeps its full length, start and loud moments', () async {
    final logger = SessionLogger()..startSession(limitDb: 70);
    const night = 8 * 3600;
    _feed(logger, night, (i) => i >= 100 && i < 110 ? 90 : 40);
    final saved = (await logger.stopAndSave())!;

    expect(saved.entries.length, lessThanOrEqualTo(SessionLogger.maxEntries));
    expect(saved.durationSec, closeTo(night, 1));
    expect(saved.entries.first.elapsedSec, 0);
    expect(saved.maxDb, 92);
    expect(saved.loudEvents, hasLength(1));
    expect(saved.loudEvents.single.startSec, closeTo(100, 16));
    final longest = saved.entries.map((e) => e.span.seconds).reduce((a, b) => a > b ? a : b);
    expect(longest, lessThanOrEqualTo(20));
  });

  test('saved logs are read back after a restart', () async {
    final logger = SessionLogger()..startSession(weighting: 'C', limitDb: 65);
    _feed(logger, 20, (i) => 50.0 + i);
    final saved = (await logger.stopAndSave())!;
    await logger.setNote(saved.id, ' Drilling next door ');
    await logger.renameSession(saved.id, '  Neighbour  ');
    expect(logger.sessions.single.note, 'Drilling next door');
    expect(logger.sessions.single.toCsv(), contains('# Note: Drilling next door'));
    final again = SplSessionRecord.fromJson(logger.sessions.single.toJson());
    expect(again.note, 'Drilling next door');

    final next = SessionLogger();
    await next.initialize();
    final read = next.sessions.single;
    expect(read.name, 'Neighbour');
    expect(read.weighting, 'C');
    expect(read.hasDose, isFalse);
    expect(read.limitDb, 65);
    expect(read.stats.leqDb, closeTo(saved.stats.leqDb, 0.02));
    expect(next.storageFailed, isFalse);
  });

  test('a log that was cut off by the phone is recovered once', () async {
    final logger = SessionLogger()..startSession();
    _feed(logger, 30, (_) => 60);
    SharedPreferences.setMockInitialValues({
      'tonebench_noise_log_draft_v2': jsonEncode(logger.active!.toJson()),
    });

    final next = SessionLogger();
    await next.initialize();
    expect(next.sessions.single.entries, hasLength(30));
    final again = SessionLogger();
    await again.initialize();
    expect(again.sessions, hasLength(1));
  });

  test('damaged storage is reported and does not stop the app', () async {
    SharedPreferences.setMockInitialValues({'tonebench_noise_logs_v2': '{broken'});
    final logger = SessionLogger();
    await logger.initialize();
    expect(logger.storageFailed, isTrue);
    expect(logger.sessions, isEmpty);
  });

  test('an empty log saves nothing', () async {
    final logger = SessionLogger()..startSession();
    expect(await logger.stopAndSave(), isNull);
    expect(logger.sessions, isEmpty);
  });

  test('the shared table has a clock time for every row', () async {
    final logger = SessionLogger()..startSession();
    _feed(logger, 3, (_) => 60);
    final lines = (await logger.stopAndSave())!.toCsv().trim().split('\n');
    final header = lines.indexWhere((l) => l.startsWith('time,'));
    expect(lines.length - header - 1, 3);
    expect(DateTime.tryParse(lines.last.split(',').first), isNotNull);
  });

  testWidgets('a noise log becomes a PDF, also in Hindi', (tester) async {
    final logger = SessionLogger()..startSession(limitDb: 55);
    _feed(logger, 600, (i) => i % 60 == 0 ? 80 : 45);
    for (final language in ['en', 'hi']) {
      AppLanguage.current = language;
      final pdf = await tester.runAsync(() => NoiseReport.build(logger.active!));
      expect(String.fromCharCodes(pdf!.take(5)), '%PDF-');
      expect(pdf.length, greaterThan(5000));
    }
    AppLanguage.current = 'en';
    logger.dispose();
  });

  test('speaker comparison says which side to turn down', () {
    const m = SpeakerMatch(leftDb: 72.3, rightDb: 70);
    expect(m.leftIsLouder, isTrue);
    expect(m.difference, closeTo(2.3, 1e-9));
    expect(const SpeakerMatch(leftDb: 70.2, rightDb: 70).equal, isTrue);
    expect(SpeakerMatch.loudEnough(55, 50), isFalse);
  });
}
