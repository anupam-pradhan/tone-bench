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
    if (splFast >= 60) return (tr('Moderate'), theme.primary);
    return (tr('Quiet'), theme.success);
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
                  children: [
                    SizedBox(
                      height: 176,
                      width: double.infinity,
                      child: TweenAnimationBuilder<double>(
                        // Glides between readings, so the arc never jumps.
                        tween: Tween(end: splFast),
                        duration: reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        builder: (_, arc, child) => CustomPaint(
                          painter: _SplArcPainter(
                            theme: t,
                            splValue: arc,
                            peakHoldValue: splPeakHold,
                            accent: levelColor,
                          ),
                          child: child,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 40),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${splFast.clamp(0, 140).round()}',
                                  style: AppThemes.monoStyle.copyWith(
                                    color: t.textPrimary,
                                    fontSize: 60,
                                    fontWeight: FontWeight.w800,
                                    height: 1,
                                  ),
                                ),
                                Text(
                                  'dB($letter)',
                                  style: TextStyle(color: t.textSecondary, fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Text(
                      levelText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: levelColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
                    icon: Icon(Icons.info_outline_rounded, color: t.textSecondary),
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
              Icon(Icons.info_outline_rounded, color: t.textSecondary, size: 22),
              const SizedBox(width: 12),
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
                          fontWeight: FontWeight.w800,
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

class _SplArcPainter extends CustomPainter {
  _SplArcPainter({
    required this.theme,
    required this.splValue,
    required this.peakHoldValue,
    required this.accent,
  });

  final StudioThemePreset theme;
  final double splValue;
  final double peakHoldValue;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.78);
    final radius = math.min(size.width * 0.36, size.height * 0.68);
    const startAngle = math.pi * 0.85;
    const sweepTotal = math.pi * 1.30;

    final trackPaint = Paint()
      ..color = theme.surfaceElevated
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);

    // Subtle ticks every 20 dB (20..120)
    final tickPaint = Paint()
      ..color = theme.border
      ..strokeWidth = 1.6;
    for (int db = 20; db <= 120; db += 20) {
      final frac = ((db - 20.0) / 100.0).clamp(0.0, 1.0);
      final angle = startAngle + frac * sweepTotal;
      final p1 = Offset(
        center.dx + (radius - 16) * math.cos(angle),
        center.dy + (radius - 16) * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + (radius - 10) * math.cos(angle),
        center.dy + (radius - 10) * math.sin(angle),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Active value arc, in the colour of the current level
    final valFrac = ((splValue - 20.0) / 100.0).clamp(0.0, 1.0);
    if (valFrac > 0.005) {
      canvas.drawArc(
        rect,
        startAngle,
        sweepTotal * valFrac,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round,
      );
    }

    // Peak hold needle dot
    final peakFrac = ((peakHoldValue - 20.0) / 100.0).clamp(0.0, 1.0);
    final peakAngle = startAngle + peakFrac * sweepTotal;
    final pDot = Offset(
      center.dx + radius * math.cos(peakAngle),
      center.dy + radius * math.sin(peakAngle),
    );
    canvas.drawCircle(pDot, 5.5, Paint()..color = theme.peakLine);
    canvas.drawCircle(pDot, 2.5, Paint()..color = theme.surface);
  }

  @override
  bool shouldRepaint(covariant _SplArcPainter oldDelegate) => true;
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
              decoration: BoxDecoration(
                color: theme.surfaceElevated,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: theme.border),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Center in-tune zone
                  Container(
                    width: 22,
                    decoration: BoxDecoration(
                      color: theme.success.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Container(width: 1.5, color: theme.success.withValues(alpha: 0.7)),
                  if (active)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 80),
                      curve: Curves.easeOut,
                      left: (norm * (w - 14)).clamp(2.0, math.max(2.0, w - 16)),
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: indicatorColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: indicatorColor.withValues(alpha: 0.5), blurRadius: 8),
                          ],
                        ),
                      ),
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

      final grad = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [theme.primary.withValues(alpha: 0.30), theme.primary.withValues(alpha: 0.02)],
      ).createShader(plot);
      canvas.drawPath(fill, Paint()..shader = grad);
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
