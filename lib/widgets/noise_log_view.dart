import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/noise_report.dart';
import 'package:tonebench/services/review_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

String logLength(double sec) {
  final s = sec.round();
  String two(int n) => n.toString().padLeft(2, '0');
  return s >= 3600
      ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}'
      : '${s ~/ 60}:${two(s % 60)}';
}

String _clock(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
}

/// Records loudness for minutes or a whole night, also with the screen off.
class NoiseLogView extends StatefulWidget {
  const NoiseLogView({super.key, required this.engine, required this.logger, required this.theme});

  final AudioEngine engine;
  final SessionLogger logger;
  final StudioThemePreset theme;

  @override
  State<NoiseLogView> createState() => _NoiseLogViewState();
}

class _NoiseLogViewState extends State<NoiseLogView> {
  double _limit = 70;
  bool _alert = false;
  bool _busy = false;

  StudioThemePreset get t => widget.theme;
  SessionLogger get logger => widget.logger;

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (logger.isRecording) {
        final saved = await widget.engine.stopNoiseLog();
        if (saved != null && mounted) _open(saved);
        return;
      }
      if (widget.engine.isDemoActive) {
        showMessage(context, tr('Turn on the microphone to record.'));
        return;
      }
      // The log works without it, but the notification shows that it runs.
      final notify = await Permission.notification.request();
      final ok = await widget.engine.startNoiseLog(limitDb: _limit, alert: _alert);
      if (!ok && mounted) {
        showMessage(context, tr('The microphone could not be started. Please try again.'));
      } else if (_alert && !notify.isGranted && mounted) {
        showMessage(context, tr('Allow notifications to be told when it gets loud.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _mark(String what) {
    HapticFeedback.selectionClick();
    logger.addMark(what);
    showMessage(
      context,
      tr('{what} noted at {time}', {'what': tr(what), 'time': _clock(DateTime.now())}),
    );
  }

  void _open(SplSessionRecord s) =>
      openPage<void>(context, NoiseLogPage(logger: logger, id: s.id, theme: t));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: logger,
    builder: (context, _) {
      final on = logger.isRecording;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            theme: t,
            accent: on ? t.danger : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (on) _running() else ..._setup(),
                const SizedBox(height: 14),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _toggle,
                    icon: Icon(on ? Icons.stop_rounded : Icons.fiber_manual_record_rounded),
                    label: Text(on ? tr('Stop and save') : tr('Start noise log')),
                  ),
                ),
              ],
            ),
          ),
          if (logger.storageFailed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: NoticeBar(
                theme: t,
                icon: Icons.error_outline_rounded,
                text: tr('The phone could not save the log. Free some storage and try again.'),
                color: t.danger,
              ),
            ),
          SectionTitle(tr('Saved logs'), theme: t),
          if (logger.sessions.isEmpty)
            Text(tr('Nothing saved here yet'), style: TextStyle(color: t.textSecondary)),
          for (final s in logger.sessions) _savedRow(s),
        ],
      );
    },
  );

  List<Widget> _setup() => [
    Text(
      tr(
        'Runs for minutes or a whole night, also with the screen off. Only loudness numbers are saved, not the sound.',
      ),
      style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
    ),
    const SizedBox(height: 14),
    Row(
      children: [
        Expanded(
          child: Text(
            tr('Mark moments louder than'),
            style: TextStyle(color: t.textPrimary, fontSize: 15),
          ),
        ),
        Text(
          '${_limit.round()} dB',
          style: AppThemes.monoStyle.copyWith(color: t.primary, fontSize: 20),
        ),
      ],
    ),
    Slider(
      value: _limit,
      min: 40,
      max: 100,
      divisions: 60,
      semanticFormatterCallback: (v) => '${v.round()} dB',
      onChanged: (v) => setState(() => _limit = v),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(tr('Tell me when it gets this loud')),
      subtitle: Text(tr('A silent notification with vibration, at most once a minute')),
      value: _alert,
      onChanged: (v) => setState(() => _alert = v),
    ),
  ];

  Widget _running() {
    final now = logger.active;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          logLength(logger.activeDurationSec),
          style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 48, height: 1),
        ),
        const SizedBox(height: 4),
        Text(
          widget.engine.noiseLogSurvivesBackground
              ? tr('You can lock the phone. The log keeps running.')
              : tr('Keep ToneBench open while the log runs.'),
          style: TextStyle(color: t.textSecondary, fontSize: 14),
        ),
        if (now != null) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 110,
            child: CustomPaint(
              painter: LogChartPainter(theme: t, log: now),
            ),
          ),
          const SizedBox(height: 10),
          TileGrid(
            children: [
              ValueTile(theme: t, label: tr('Average'), value: '${now.stats.leqDb.round()} dB'),
              ValueTile(theme: t, label: tr('Highest'), value: '${now.maxDb.round()} dB'),
              ValueTile(theme: t, label: tr('Loud moments'), value: '${now.loudEvents.length}'),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Text(
          tr('What do you hear? Tap to note the time.'),
          style: TextStyle(color: t.textPrimary, fontSize: 15),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final what in NoiseMark.choices)
              ActionChip(label: Text(tr(what)), onPressed: () => _mark(what)),
          ],
        ),
      ],
    );
  }

  Widget _savedRow(SplSessionRecord s) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: AppCard(
      theme: t,
      onTap: () => _open(s),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: TextStyle(color: t.textPrimary, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  tr('{time} long. Average {avg} dB, highest {max} dB', {
                    'time': logLength(s.durationSec),
                    'avg': s.stats.leqDb.round(),
                    'max': s.maxDb.round(),
                  }),
                  style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.35),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: t.textSecondary),
        ],
      ),
    ),
  );
}

/// One saved log: its chart, its numbers and every loud moment with the time.
class NoiseLogPage extends StatelessWidget {
  const NoiseLogPage({super.key, required this.logger, required this.id, required this.theme});

  final SessionLogger logger;
  final String id;
  final StudioThemePreset theme;

  static const _shownEvents = 100;

  Future<void> _rename(BuildContext context, SplSessionRecord s) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(title: tr('Rename'), text: s.name),
    );
    if (name != null) await logger.renameSession(s.id, name);
  }

  Future<void> _editNote(BuildContext context, SplSessionRecord s) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: tr('Notes'),
        text: s.note,
        lines: 4,
        hint: tr('What did you hear, and where was the phone?'),
      ),
    );
    if (note != null) await logger.setNote(s.id, note);
  }

  Future<void> _delete(BuildContext context, SplSessionRecord s) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete this log?')),
        content: Text(s.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    Navigator.pop(context);
    await logger.deleteSession(s.id);
  }

  Future<void> _share(BuildContext context, SplSessionRecord s, String kind) async {
    var ok = false;
    try {
      ok = kind == 'pdf'
          ? await logger.shareFile(s, await NoiseReport.build(s), 'application/pdf', 'pdf')
          : await logger.exportSessionCsv(s);
    } on Exception catch (e) {
      debugPrint('Noise report failed: $e');
    }
    if (ok) {
      unawaited(ReviewService.recordSuccessAction());
    } else if (context.mounted) {
      showMessage(context, tr('The file could not be shared. Please try again.'));
    }
  }

  Widget _markRow(NoiseMark m, SplSessionRecord s) => Row(
    children: [
      Expanded(
        child: Text(
          _clock(s.timeAt(m.sec)),
          style: AppThemes.monoStyle.copyWith(color: theme.textPrimary, fontSize: 17),
        ),
      ),
      Expanded(
        flex: 2,
        child: Text(tr(m.what), style: TextStyle(color: theme.textPrimary, fontSize: 16)),
      ),
      IconButton(
        tooltip: tr('Delete'),
        onPressed: () => logger.removeMark(s.id, m),
        icon: Icon(Icons.close_rounded, color: theme.textSecondary, size: 20),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: logger,
    builder: (context, _) {
      final t = theme;
      final s = logger.sessions.where((s) => s.id == id).firstOrNull;
      if (s == null) return Scaffold(backgroundColor: t.background);
      final stats = s.stats;
      final events = s.loudEvents;
      return AppPage(
        theme: t,
        title: s.name,
        actions: [
          IconButton(
            tooltip: tr('Rename'),
            onPressed: () => _rename(context, s),
            icon: const Icon(Icons.edit_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: tr('Share'),
            onSelected: (kind) => _share(context, s, kind),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'pdf', child: Text(tr('PDF report'))),
              PopupMenuItem(value: 'csv', child: Text(tr('Share values (CSV)'))),
            ],
            icon: const Icon(Icons.ios_share_rounded),
          ),
          IconButton(
            tooltip: tr('Delete'),
            onPressed: () => _delete(context, s),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppCard(
              theme: t,
              child: Column(
                children: [
                  Semantics(
                    label: tr('Loudness over the whole log'),
                    child: SizedBox(
                      height: 190,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: LogChartPainter(theme: t, log: s),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TileGrid(
                    children: [
                      ValueTile(
                        theme: t,
                        label: tr('Average'),
                        value: '${stats.leqDb.toStringAsFixed(1)} dB',
                        help: tr(
                          'L{w}eq: the steady level with the same total energy as the whole log.',
                          {'w': s.weighting},
                        ),
                      ),
                      ValueTile(
                        theme: t,
                        label: tr('Highest'),
                        value: '${s.maxDb.toStringAsFixed(1)} dB',
                      ),
                      ValueTile(theme: t, label: tr('Length'), value: logLength(s.durationSec)),
                      ValueTile(
                        theme: t,
                        label: tr('Loud parts'),
                        value: '${stats.l10Db.round()} dB',
                        help: tr('L10: the level that was passed for a tenth of the time.'),
                      ),
                      ValueTile(
                        theme: t,
                        label: tr('Background'),
                        value: '${stats.l90Db.round()} dB',
                        help: tr(
                          'L90: the level that was passed for nine tenths of the time. It shows how quiet the place is between noises.',
                        ),
                      ),
                      if (s.hasDose)
                        ValueTile(
                          theme: t,
                          label: tr('Daily noise'),
                          value:
                              '${stats.dosePercent.toStringAsFixed(stats.dosePercent < 10 ? 1 : 0)}%',
                          color: stats.dosePercent >= 100 ? t.danger : null,
                          help: tr(
                            'How much of a day of recommended noise this log used. 100% equals 85 dB for 8 hours, the NIOSH limit. This is an estimate and not a workplace measurement.',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              theme: t,
              onTap: () => _editNote(context, s),
              child: Row(
                children: [
                  Icon(Icons.edit_note_rounded, color: t.primary, size: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      s.note.isEmpty ? tr('What did you hear, and where was the phone?') : s.note,
                      style: TextStyle(
                        color: s.note.isEmpty ? t.textSecondary : t.textPrimary,
                        fontSize: 15,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (s.marks.isNotEmpty) ...[
              SectionTitle(tr('What you heard'), theme: t),
              for (final m in s.marks) _markRow(m, s),
            ],
            SectionTitle(tr('Louder than {n} dB', {'n': s.limitDb.round()}), theme: t),
            if (events.isEmpty)
              Text(tr('It never got this loud.'), style: TextStyle(color: t.textSecondary)),
            for (final e in events.take(_shownEvents))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _clock(s.timeAt(e.startSec)),
                          style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 17),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          logLength(math.max(1, e.seconds)),
                          style: AppThemes.monoStyle.copyWith(color: t.textSecondary, fontSize: 17),
                        ),
                      ),
                      Text(
                        '${e.highestDb.round()} dB',
                        style: AppThemes.monoStyle.copyWith(color: t.warning, fontSize: 17),
                      ),
                    ],
                  ),
                ),
              ),
            if (events.length > _shownEvents)
              Text(
                tr('{n} more are in the shared file.', {'n': events.length - _shownEvents}),
                style: TextStyle(color: t.textSecondary, fontSize: 14),
              ),
          ],
        ),
      );
    },
  );
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.text, this.lines = 1, this.hint});

  final String title;
  final String text;
  final int lines;
  final String? hint;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _text,
      autofocus: true,
      maxLength: widget.lines > 1 ? 500 : 60,
      minLines: widget.lines,
      maxLines: widget.lines,
      decoration: InputDecoration(hintText: widget.hint, hintMaxLines: 3),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
      TextButton(onPressed: () => Navigator.pop(context, _text.text), child: Text(tr('Save'))),
    ],
  );
}

/// Loudness over the whole log, with the limit drawn across it.
class LogChartPainter extends CustomPainter {
  LogChartPainter({required this.theme, required this.log});

  final StudioThemePreset theme;
  final SplSessionRecord log;

  @override
  void paint(Canvas canvas, Size size) {
    const low = 20.0, high = 110.0;
    final plot = Rect.fromLTRB(30, 6, size.width, size.height - 20);
    double y(double db) => plot.bottom - ((db - low) / (high - low)).clamp(0.0, 1.0) * plot.height;
    double x(double sec) =>
        plot.left + (sec / math.max(1, log.durationSec)).clamp(0.0, 1.0) * plot.width;
    void label(String text, Offset at, {Color? color, bool right = false}) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: AppThemes.monoStyle.copyWith(color: color ?? theme.textMuted, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, right ? at.translate(-tp.width, 0) : at);
    }

    for (final db in [30.0, 50.0, 70.0, 90.0]) {
      canvas.drawLine(
        Offset(plot.left, y(db)),
        Offset(plot.right, y(db)),
        Paint()..color = theme.gridMajor,
      );
      label('${db.round()}', Offset(plot.left - 8, y(db) - 8), right: true);
    }

    // Each pixel column shows its quietest and loudest moment.
    final columns = <int, (double, double)>{};
    for (final e in log.entries) {
      final from = x(e.span.startSec).floor();
      final to = math.max(from, x(e.span.startSec + e.span.seconds).ceil() - 1);
      for (int c = from; c <= to; c++) {
        final old = columns[c];
        columns[c] = old == null
            ? (e.splDb, e.peakDb)
            : (math.min(old.$1, e.splDb), math.max(old.$2, e.peakDb));
      }
    }
    final quiet = Paint()..color = theme.primary.withValues(alpha: 0.9);
    final loud = Paint()..color = theme.warning;
    for (final MapEntry(key: c, value: (lowest, highest)) in columns.entries) {
      canvas.drawRect(
        Rect.fromLTRB(c.toDouble(), y(highest) - 1, c + 1.0, y(lowest) + 1),
        highest >= log.limitDb ? loud : quiet,
      );
    }

    canvas.drawLine(
      Offset(plot.left, y(log.limitDb)),
      Offset(plot.right, y(log.limitDb)),
      Paint()
        ..color = theme.warning
        ..strokeWidth = 1.5,
    );
    // A pin at the top for everything the user noted.
    final pin = Paint()..color = theme.textPrimary;
    for (final m in log.marks) {
      canvas
        ..drawCircle(Offset(x(m.sec), plot.top + 4), 4, pin)
        ..drawLine(Offset(x(m.sec), plot.top + 4), Offset(x(m.sec), plot.top + 18), pin);
    }
    label(_clock(log.startedAt), Offset(plot.left, plot.bottom + 4));
    label(_clock(log.timeAt(log.durationSec)), Offset(plot.right, plot.bottom + 4), right: true);
  }

  @override
  bool shouldRepaint(LogChartPainter old) =>
      old.log.entries.length != log.entries.length ||
      old.log.durationSec != log.durationSec ||
      old.log.marks.length != log.marks.length ||
      old.theme.id != theme.id;
}
