import 'dart:math' as math;

import 'package:flutter/material.dart';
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
    required this.dominantPeak,
    required this.topPeaks,
    required this.splHistory,
    required this.splMin,
    required this.splMax,
    required this.onWeighting,
    required this.onReset,
    required this.onMatchTone,
    required this.onCalibrate,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final double splFast;
  final double splSlow;
  final double splPeakHold;
  final double splLeq;
  final PeakInfo dominantPeak;
  final List<PeakInfo> topPeaks;
  final List<double> splHistory;
  final double splMin;
  final double splMax;
  final ValueChanged<FrequencyWeighting> onWeighting;
  final VoidCallback onReset;
  final ValueChanged<double> onMatchTone;
  final VoidCallback onCalibrate;

  (String, Color) _level() {
    if (splFast >= 100) return (tr('Very loud. Protect your hearing.'), theme.danger);
    if (splFast >= 85) return (tr('Loud. Limit your time here.'), theme.warning);
    return (splFast >= 60 ? tr('Moderate') : tr('Quiet'), theme.primary);
  }

  String _db(double v) => '${v.clamp(0, 140).toStringAsFixed(1)} dB';

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final (levelText, levelColor) = _level();
    final letter = settings.weighting.name.toUpperCase();
    final hasNote = dominantPeak.frequency >= 20;
    final cents = dominantPeak.centsOffset;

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
                            fontSize: 84,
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
                      height: 46,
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
                    Text(levelText, style: TextStyle(color: t.textPrimary, fontSize: 16)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TileGrid(
                children: [
                  ValueTile(
                    theme: t,
                    label: tr('Average'),
                    value: _db(splLeq),
                    help: tr(
                      'L{w}eq: the steady level with the same total energy since the last reset.',
                      {'w': letter},
                    ),
                  ),
                  ValueTile(
                    theme: t,
                    label: tr('Slow'),
                    value: _db(splSlow),
                    help: tr('The level averaged over about one second, so it moves less.'),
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
              Icon(Icons.chevron_right_sharp, color: t.textSecondary),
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
                      'low': splMin.clamp(0, 140).round(),
                      'high': splMax.clamp(0, 140).round(),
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
        AppCard(
          theme: t,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Tuner'),
                style: TextStyle(color: t.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hasNote ? dominantPeak.noteLabel : '–',
                        style: AppThemes.monoStyle.copyWith(
                          color: hasNote && cents.abs() <= 6 ? t.success : t.textPrimary,
                          fontSize: 44,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      hasNote
                          ? '${dominantPeak.formattedFreq}\n'
                                '${cents.abs() <= 6 ? tr('In tune') : (cents > 0 ? tr('{n} cents sharp', {'n': cents.round()}) : tr('{n} cents flat', {'n': -cents.round()}))}'
                          : tr('Play one steady note'),
                      style: TextStyle(color: t.textSecondary, fontSize: 15, height: 1.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ExcludeSemantics(
                child: _CentsTuningBar(theme: t, cents: cents.clamp(-50.0, 50.0), active: hasNote),
              ),
              if (topPeaks.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  tr('Strongest tones. Tap one to play it.'),
                  style: TextStyle(color: t.textSecondary, fontSize: 14),
                ),
                Wrap(
                  spacing: 6,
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
          ),
        ),
      ],
    );
  }
}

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
    const barHeight = 18.0;
    double xFor(double db) => ((db - 20) / 100).clamp(0.0, 1.0) * size.width;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, barHeight),
      Paint()..color = theme.plotBackground,
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, xFor(level), barHeight), Paint()..color = color);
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

class _CentsTuningBar extends StatelessWidget {
  const _CentsTuningBar({required this.theme, required this.cents, required this.active});

  final StudioThemePreset theme;
  final double cents;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final norm = ((cents + 50.0) / 100.0).clamp(0.0, 1.0);
    final inTune = active && cents.abs() <= 6.0;
    final indicatorColor = inTune ? theme.success : theme.secondary;

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            return Container(
              height: 18,
              decoration: BoxDecoration(color: theme.plotBackground),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Center in-tune zone
                  Container(
                    width: 22,
                    decoration: BoxDecoration(color: theme.success.withValues(alpha: 0.16)),
                  ),
                  Container(width: 1.5, color: theme.success.withValues(alpha: 0.7)),
                  if (active)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 80),
                      curve: Curves.easeOut,
                      left: norm * math.max(0, w - 4),
                      child: Container(width: 4, height: 18, color: indicatorColor),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('-50¢', style: AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 11)),
            Text(
              inTune ? tr('In tune') : '0¢',
              style: AppThemes.monoStyle.copyWith(
                color: inTune ? theme.success : theme.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text('+50¢', style: AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 11)),
          ],
        ),
      ],
    );
  }
}

class _SplHistoryPainter extends CustomPainter {
  _SplHistoryPainter({required this.theme, required this.samples});

  final StudioThemePreset theme;
  final List<double> samples;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(28, 4, size.width - 4, size.height - 16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(plot, Radius.zero),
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
