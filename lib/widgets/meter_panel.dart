import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';
import 'package:tonebench/widgets/motion.dart';

/// Loudness, the last minute, and a tuner for the strongest note.
class MeterPanel extends StatelessWidget {
  const MeterPanel({
    super.key,
    required this.theme,
    required this.settings,
    required this.splFast,
    required this.splSlow,
    required this.splPeakHold,
    required this.splLeq,
    required this.topPeaks,
    required this.splHistory,
    required this.splMin,
    required this.onWeighting,
    required this.onReset,
    required this.onMatchTone,
    required this.onCalibrate,
    required this.logging,
    required this.onOpenNoiseLog,
    required this.onOpenTuner,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final double splFast;
  final double splSlow;
  final double splPeakHold;
  final double splLeq;
  final List<PeakInfo> topPeaks;
  final List<double> splHistory;
  final double splMin;
  final ValueChanged<FrequencyWeighting> onWeighting;
  final VoidCallback onReset;
  final ValueChanged<double> onMatchTone;
  final VoidCallback onCalibrate;
  final bool logging;
  final VoidCallback onOpenNoiseLog;
  final VoidCallback onOpenTuner;

  (String, Color) _level() {
    if (splFast >= 100) return (tr('Very loud. Protect your hearing.'), theme.danger);
    if (splFast >= 85) return (tr('Loud. Limit your time here.'), theme.warning);
    return (splFast >= 60 ? tr('Moderate') : tr('Quiet'), theme.primary);
  }

  /// Every familiar sound with its usual level, and where it is now.
  void _showEverydaySounds(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(tr('Compare with everyday sounds'), theme: theme),
            for (final db in _everydayLevels.reversed)
              _everydayRow(db, everydaySound(db) == everydaySound(splSlow)),
          ],
        ),
      ),
    ),
  );

  Widget _everydayRow(double db, bool now) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: now ? theme.primary.withValues(alpha: 0.18) : null,
      borderRadius: BorderRadius.circular(AppRadius.control),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(
            '${db.round()} dB',
            style: AppThemes.monoStyle.copyWith(color: theme.textPrimary, fontSize: 17),
          ),
        ),
        Expanded(
          child: Text(
            everydaySound(db),
            style: TextStyle(color: now ? theme.textPrimary : theme.textSecondary, fontSize: 15),
          ),
        ),
      ],
    ),
  );

  String _db(double v) => '${v.clamp(0, 140).toStringAsFixed(1)} dB';

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final (levelText, levelColor) = _level();
    final letter = settings.weighting.name.toUpperCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        AppCard(
          theme: t,
          child: Column(
            children: [
              Semantics(
                label: tr('Loudness {n} decibels. {level}', {
                  'n': splFast.clamp(0, 140).round(),
                  'level': levelText,
                }),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          text: splFast.clamp(0, 140).toStringAsFixed(1),
                          style: AppThemes.monoStyle.copyWith(
                            color: t.textPrimary,
                            fontSize: 104,
                            height: 0.95,
                          ),
                          children: [
                            TextSpan(
                              text: '  dB($letter)',
                              style: TextStyle(color: t.textSecondary, fontSize: 20),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 58,
                      width: double.infinity,
                      child: TweenAnimationBuilder<double>(
                        // Glides between readings, so the bar never jumps.
                        tween: Tween(end: splFast),
                        duration: reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        builder: (_, level, _) => CustomPaint(
                          painter: _LevelBarPainter(
                            theme: t,
                            level: level,
                            highest: splPeakHold,
                            color: levelColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      levelText,
                      style: TextStyle(
                        color: levelColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(AppRadius.control),
                onTap: () => _showEverydaySounds(context),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          everydaySound(splSlow),
                          style: TextStyle(color: t.textSecondary, fontSize: 15),
                        ),
                      ),
                      Icon(
                        Icons.format_list_bulleted_rounded,
                        color: t.textSecondary,
                        size: 22,
                        semanticLabel: tr('Compare with everyday sounds'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TileGrid(
                children: [
                  ValueTile(theme: t, label: tr('Lowest'), value: _db(splMin)),
                  ValueTile(
                    theme: t,
                    label: tr('Average'),
                    value: _db(splLeq),
                    help: tr(
                      'L{w}eq: the steady level with the same total energy since the last reset.',
                      {'w': letter},
                    ),
                  ),
                  ValueTile(theme: t, label: tr('Highest'), value: _db(splPeakHold)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ChoiceRow<FrequencyWeighting>(
                      theme: t,
                      values: const [
                        FrequencyWeighting.a,
                        FrequencyWeighting.c,
                        FrequencyWeighting.z,
                      ],
                      selected: settings.weighting,
                      label: (w) => w.name.toUpperCase(),
                      fill: true,
                      onChanged: onWeighting,
                    ),
                  ),
                  IconButton(
                    tooltip: tr('What do A, C and Z mean?'),
                    onPressed: () => showHelp(
                      context,
                      t,
                      tr('Weighting'),
                      tr(
                        'A counts sound the way people hear it, and is used in most noise rules. C keeps more bass and suits loud sound. Z changes nothing.',
                      ),
                    ),
                    icon: Icon(Icons.info_outlined, color: t.textSecondary),
                  ),
                  TextButton(onPressed: onReset, child: Text(tr('Reset'))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppCard(
          theme: t,
          onTap: onCalibrate,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  settings.splCalibrationOffset == 94.0
                      ? tr('This is an estimate. Tap to match it to a real sound level meter.')
                      : tr('Adjusted by you. Tap to change it.'),
                  style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.35),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: t.textSecondary),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppCard(
          theme: t,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Last minute'),
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    tr('{low} to {high} dB', {
                      'low': (splHistory.isEmpty ? splFast : splHistory.reduce(math.min)).round(),
                      'high': (splHistory.isEmpty ? splFast : splHistory.reduce(math.max)).round(),
                    }),
                    style: TextStyle(color: t.textSecondary, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Semantics(
                label: tr('Loudness over the last minute'),
                child: SizedBox(
                  height: 110,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _SplHistoryPainter(theme: t, samples: splHistory),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _shortcut(
                Icons.nights_stay_outlined,
                logging ? tr('Noise log is running') : tr('Noise log'),
                onOpenNoiseLog,
                active: logging,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _shortcut(Icons.music_note_rounded, tr('Tuner'), onOpenTuner)),
          ],
        ),
        if (topPeaks.isNotEmpty) ...[
          SectionTitle(tr('Strongest tones. Tap one to play it.'), theme: t),
          Wrap(
            spacing: 8,
            children: [
              for (final p in topPeaks)
                AppChip(
                  theme: t,
                  label: '${p.formattedFreq} · ${p.noteLabel}',
                  onTap: () => onMatchTone(p.frequency),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _shortcut(IconData icon, String text, VoidCallback onTap, {bool active = false}) =>
      AppCard(
        theme: theme,
        onTap: onTap,
        accent: active ? theme.danger : null,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: active ? theme.danger : theme.primary, size: 26),
            const SizedBox(height: 14),
            Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: theme.textPrimary, fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
}

/// One usual level for each sound in [everydaySound].
const _everydayLevels = [25.0, 40.0, 50.0, 60.0, 70.0, 80.0, 90.0, 105.0];

/// Something familiar that is about as loud as [db].
String everydaySound(double db) => switch (db) {
  < 30 => tr('Like a quiet bedroom at night'),
  < 45 => tr('Like a library'),
  < 58 => tr('Like light rain'),
  < 68 => tr('Like people talking'),
  < 78 => tr('Like a vacuum cleaner'),
  < 88 => tr('Like a busy street'),
  < 100 => tr('Like a lawn mower'),
  _ => tr('Like a rock concert'),
};

/// A straight scale from 20 to 120 dB with a mark at the highest level.
class _LevelBarPainter extends CustomPainter {
  _LevelBarPainter({
    required this.theme,
    required this.level,
    required this.highest,
    required this.color,
  });

  final StudioThemePreset theme;
  final double level;
  final double highest;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const barHeight = 30.0;
    double xFor(double db) => ((db - 20) / 100).clamp(0.0, 1.0) * size.width;
    // Fifty cells of 2 dB, each in the colour of its own loudness.
    const cells = 50, gap = 2.0;
    final cell = size.width / cells;
    for (int i = 0; i < cells; i++) {
      final db = 20.0 + i * 2;
      final zone = db >= 100 ? theme.danger : (db >= 85 ? theme.warning : theme.primary);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * cell, 0, cell - gap, barHeight),
          const Radius.circular(2),
        ),
        Paint()..color = level > db ? zone : zone.withValues(alpha: 0.14),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH((xFor(highest) - 1.5).clamp(0, size.width - 3), 0, 3, barHeight),
      Paint()..color = theme.textPrimary,
    );

    final tick = Paint()
      ..color = theme.textMuted
      ..strokeWidth = 1;
    for (int db = 20; db <= 120; db += 5) {
      final x = xFor(db.toDouble()).clamp(0.5, size.width - 0.5);
      final major = db % 20 == 0;
      canvas.drawLine(Offset(x, barHeight + 3), Offset(x, barHeight + (major ? 10 : 6)), tick);
      if (!major) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: '$db',
          style: AppThemes.monoStyle.copyWith(color: theme.textSecondary, fontSize: 13),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((x - tp.width / 2).clamp(0, size.width - tp.width), barHeight + 12));
    }
  }

  @override
  bool shouldRepaint(_LevelBarPainter old) => true;
}

class _SplHistoryPainter extends CustomPainter {
  _SplHistoryPainter({required this.theme, required this.samples});

  final StudioThemePreset theme;
  final List<double> samples;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(28, 4, size.width - 4, size.height - 16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(plot, const Radius.circular(8)),
      Paint()..color = theme.plotBackground,
    );

    const minDb = 20.0;
    const maxDb = 115.0;
    final labelStyle = AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 11);

    double yFor(double db) =>
        (plot.bottom - ((db - minDb) / (maxDb - minDb)) * plot.height).clamp(plot.top, plot.bottom);

    for (final db in [40.0, 65.0, 85.0, 105.0]) {
      final y = yFor(db);
      final isLimit = db == 85.0;
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        Paint()
          ..color = isLimit
              ? theme.warning.withValues(alpha: 0.55)
              : theme.gridMajor.withValues(alpha: 0.65)
          ..strokeWidth = isLimit ? 1.0 : 0.6,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${db.round()}',
          style: labelStyle.copyWith(color: isLimit ? theme.warning : theme.textMuted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plot.left - tp.width - 4, y - tp.height / 2));
    }

    if (samples.length >= 2) {
      final path = Path();
      final fill = Path();
      for (int i = 0; i < samples.length; i++) {
        final x = plot.left + (i / 239.0).clamp(0.0, 1.0) * plot.width;
        final y = yFor(samples[i]);
        if (i == 0) {
          path.moveTo(x, y);
          fill.moveTo(x, plot.bottom);
          fill.lineTo(x, y);
        } else {
          path.lineTo(x, y);
          fill.lineTo(x, y);
        }
      }
      final lastX = plot.left + ((samples.length - 1) / 239.0).clamp(0.0, 1.0) * plot.width;
      fill
        ..lineTo(lastX, plot.bottom)
        ..close();

      canvas.drawPath(fill, Paint()..color = theme.primary.withValues(alpha: 0.12));
      canvas.drawPath(
        path,
        Paint()
          ..color = theme.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    final startTp = TextPainter(
      text: TextSpan(text: '−60 s', style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    startTp.paint(canvas, Offset(plot.left, plot.bottom + 3));
    final nowTp = TextPainter(
      text: TextSpan(text: tr('Now'), style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    nowTp.paint(canvas, Offset(plot.right - nowTp.width, plot.bottom + 3));
  }

  @override
  bool shouldRepaint(covariant _SplHistoryPainter oldDelegate) => true;
}
