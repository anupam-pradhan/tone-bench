import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class MeterPanel extends StatelessWidget {
  const MeterPanel({
    super.key,
    required this.theme,
    required this.settings,
    required this.splFast,
    required this.splSlow,
    required this.splPeak,
    required this.splPeakHold,
    required this.splLaeq,
    required this.rmsDbfs,
    required this.crestFactorDb,
    required this.dominantPeak,
    required this.topPeaks,
    required this.onResetPeak,
    required this.onResetLaeq,
    required this.onMatchTone,
    this.splHistory = const [],
    this.splMinSession = 30.0,
    this.splMaxSession = 30.0,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final double splFast;
  final double splSlow;
  final double splPeak;
  final double splPeakHold;
  final double splLaeq;
  final double rmsDbfs;
  final double crestFactorDb;
  final PeakInfo dominantPeak;
  final List<PeakInfo> topPeaks;
  final VoidCallback onResetPeak;
  final VoidCallback onResetLaeq;
  final ValueChanged<double> onMatchTone;
  final List<double> splHistory;
  final double splMinSession;
  final double splMaxSession;

  String get _safetyLabel {
    if (splFast >= 100) return 'DANGER · Hearing risk in <15m';
    if (splFast >= 85) return 'LOUD · Ear protection advised (85+ dB)';
    if (splFast >= 70) return 'MODERATE · Safe listening zone';
    if (splFast >= 45) return 'QUIET · Comfortable ambient level';
    return 'SILENT · Low noise floor';
  }

  Color _safetyColor() {
    if (splFast >= 100) return theme.danger;
    if (splFast >= 85) return theme.warning;
    if (splFast >= 70) return theme.secondary;
    return theme.success;
  }

  @override
  Widget build(BuildContext context) {
    final sColor = _safetyColor();
    final weightingUnit = switch (settings.weighting) {
      FrequencyWeighting.a => 'dBA',
      FrequencyWeighting.c => 'dBC',
      FrequencyWeighting.z => 'dBZ',
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      child: Column(
        children: [
          // Primary SPL Arc Gauge Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.border),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: sColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: sColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: sColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _safetyLabel,
                            style: TextStyle(
                              color: sColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      weightingUnit,
                      style: AppThemes.monoStyle.copyWith(
                        color: theme.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _SplArcPainter(
                      theme: theme,
                      splValue: splFast,
                      peakHoldValue: splPeakHold,
                      accent: sColor,
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 34),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              splFast.clamp(0, 140).toStringAsFixed(1),
                              style: AppThemes.monoStyle.copyWith(
                                color: theme.textPrimary,
                                fontSize: 44,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$weightingUnit SPL  •  ${rmsDbfs.toStringAsFixed(1)} dBFS',
                              style: AppThemes.monoStyle.copyWith(
                                color: theme.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // Secondary level tiles
                Row(
                  children: [
                    _statTile('SLOW', '${splSlow.clamp(0, 140).toStringAsFixed(1)} dB', theme.slowLine),
                    const SizedBox(width: 8),
                    _statTile('PEAK HOLD', '${splPeakHold.clamp(0, 140).toStringAsFixed(1)} dB', theme.peakLine, onTap: onResetPeak, tapHint: 'Reset'),
                    const SizedBox(width: 8),
                    _statTile('LAeq AVG', '${splLaeq.clamp(0, 140).toStringAsFixed(1)} dB', theme.primary, onTap: onResetLaeq, tapHint: 'Reset'),
                    const SizedBox(width: 8),
                    _statTile('CREST', '${crestFactorDb.toStringAsFixed(1)} dB', theme.textPrimary),
                  ],
                ),
                const SizedBox(height: 12),
                // Horizontal bar meter with clip indicator
                _HorizontalLevelBar(
                  theme: theme,
                  levelDb: splFast,
                  peakHoldDb: splPeakHold,
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Precision Musical Tuner & Dominant Pitch Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.music_note_rounded, size: 17, color: theme.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Pitch & Hum Detector',
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (dominantPeak.frequency >= 20)
                      TextButton.icon(
                        onPressed: () => onMatchTone(dominantPeak.frequency),
                        icon: const Icon(Icons.volume_up_rounded, size: 15),
                        label: const Text('Match Tone'),
                        style: TextButton.styleFrom(
                          foregroundColor: theme.secondary,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      dominantPeak.noteLabel,
                      style: AppThemes.monoStyle.copyWith(
                        color: dominantPeak.centsOffset.abs() <= 6
                            ? theme.success
                            : theme.textPrimary,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dominantPeak.frequency >= 20
                                ? dominantPeak.formattedFreq
                                : '-- Hz',
                            style: AppThemes.monoStyle.copyWith(
                              color: theme.primary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            dominantPeak.frequency >= 20
                                ? '${dominantPeak.centsOffset >= 0 ? '+' : ''}${dominantPeak.centsOffset.toStringAsFixed(0)} cents  •  ${dominantPeak.magnitudeDb.toStringAsFixed(1)} dBFS'
                                : 'Play a steady note or hum',
                            style: AppThemes.monoStyle.copyWith(
                              color: theme.textSecondary,
                              fontSize: 11.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Cents tuning bar (-50 to +50)
                _CentsTuningBar(
                  theme: theme,
                  cents: dominantPeak.centsOffset.clamp(-50.0, 50.0),
                  active: dominantPeak.frequency >= 20,
                ),
                if (topPeaks.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'TOP HARMONICS / PEAKS',
                    style: TextStyle(
                      color: theme.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (int i = 0; i < topPeaks.length; i++)
                        InkWell(
                          onTap: () => onMatchTone(topPeaks[i].frequency),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: theme.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: i == 0
                                    ? theme.primary.withValues(alpha: 0.6)
                                    : theme.border,
                              ),
                            ),
                            child: Text(
                              '#${i + 1}  ${topPeaks[i].formattedFreq}  (${topPeaks[i].noteLabel})  ${topPeaks[i].magnitudeDb.toStringAsFixed(0)} dB',
                              style: AppThemes.monoStyle.copyWith(
                                color: i == 0
                                    ? theme.primary
                                    : theme.textSecondary,
                                fontSize: 10.8,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Live 60s SPL Exposure History Chart
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.show_chart_rounded, size: 16, color: theme.primary),
                    const SizedBox(width: 6),
                    Text(
                      '60s Exposure History',
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'MIN ${splMinSession.round()}  •  MAX ${splMaxSession.round()} dB',
                      style: AppThemes.monoStyle.copyWith(
                        color: theme.textSecondary,
                        fontSize: 10.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 82,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _SplHistoryPainter(
                      theme: theme,
                      samples: splHistory,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Hearing safety reference card (WHO / OSHA quick guide)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: theme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.border),
            ),
            child: Row(
              children: [
                Icon(Icons.health_and_safety_rounded, size: 18, color: theme.success),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'NIOSH/WHO guide: 85 dBA safe for 8h • 94 dBA 1h • 100 dBA 15m. Calibrate offset in Settings for reference-grade SPL.',
                    style: TextStyle(color: theme.textSecondary, fontSize: 11.2, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statTile(
    String label,
    String value,
    Color color, {
    VoidCallback? onTap,
    String? tapHint,
  }) {
    final child = Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.border),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: theme.textMuted,
                  fontSize: 8.8,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              if (tapHint != null) ...[
                const SizedBox(width: 2),
                Icon(Icons.refresh_rounded, size: 9.5, color: color),
              ],
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: AppThemes.monoStyle.copyWith(
              color: color,
              fontSize: 11.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    return Expanded(
      child: onTap == null
          ? child
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: child,
            ),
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

    // Active value arc
    final valFrac = ((splValue - 20.0) / 100.0).clamp(0.0, 1.0);
    if (valFrac > 0.005) {
      final grad = SweepGradient(
        startAngle: startAngle,
        endAngle: startAngle + sweepTotal,
        colors: [
          theme.success,
          theme.primary,
          theme.warning,
          theme.danger,
        ],
      ).createShader(rect);
      canvas.drawArc(
        rect,
        startAngle,
        sweepTotal * valFrac,
        false,
        Paint()
          ..shader = grad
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

class _HorizontalLevelBar extends StatelessWidget {
  const _HorizontalLevelBar({
    required this.theme,
    required this.levelDb,
    required this.peakHoldDb,
  });

  final StudioThemePreset theme;
  final double levelDb;
  final double peakHoldDb;

  @override
  Widget build(BuildContext context) {
    final norm = ((levelDb - 20.0) / 100.0).clamp(0.0, 1.0);
    final peakNorm = ((peakHoldDb - 20.0) / 100.0).clamp(0.0, 1.0);

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            return Stack(
              children: [
                Container(
                  height: 9,
                  decoration: BoxDecoration(
                    color: theme.surfaceElevated,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: norm,
                  child: Container(
                    height: 9,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      gradient: LinearGradient(
                        colors: [
                          theme.success,
                          theme.primary,
                          theme.warning,
                          theme.danger,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: (peakNorm * w - 2).clamp(0, math.max(0, w - 3)),
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 2.5,
                    decoration: BoxDecoration(
                      color: theme.textPrimary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final v in ['20', '40', '60', '80', '100', '120 dB'])
              Text(
                v,
                style: AppThemes.monoStyle.copyWith(
                  color: theme.textMuted,
                  fontSize: 9.2,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CentsTuningBar extends StatelessWidget {
  const _CentsTuningBar({
    required this.theme,
    required this.cents,
    required this.active,
  });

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
                            BoxShadow(
                              color: indicatorColor.withValues(alpha: 0.5),
                              blurRadius: 8,
                            ),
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
            Text('-50¢', style: AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 9.5)),
            Text(inTune ? 'IN TUNE' : '0¢', style: AppThemes.monoStyle.copyWith(color: inTune ? theme.success : theme.textMuted, fontSize: 9.5, fontWeight: FontWeight.w700)),
            Text('+50¢', style: AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 9.5)),
          ],
        ),
      ],
    );
  }
}

class _SplHistoryPainter extends CustomPainter {
  _SplHistoryPainter({
    required this.theme,
    required this.samples,
  });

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
    final labelStyle = AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 8.8);

    double yFor(double db) =>
        (plot.bottom - ((db - minDb) / (maxDb - minDb)) * plot.height)
            .clamp(plot.top, plot.bottom);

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
        colors: [
          theme.primary.withValues(alpha: 0.30),
          theme.primary.withValues(alpha: 0.02),
        ],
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
      text: TextSpan(text: '-60s', style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    startTp.paint(canvas, Offset(plot.left, plot.bottom + 3));
    final nowTp = TextPainter(
      text: TextSpan(text: 'Now', style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    nowTp.paint(canvas, Offset(plot.right - nowTp.width, plot.bottom + 3));
  }

  @override
  bool shouldRepaint(covariant _SplHistoryPainter oldDelegate) => true;
}
