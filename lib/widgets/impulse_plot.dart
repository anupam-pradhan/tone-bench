import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

class ImpulsePlot extends StatefulWidget {
  const ImpulsePlot({
    super.key,
    required this.theme,
    required this.curve,
    required this.displayMode,
    required this.cursorMode,
  });

  final StudioThemePreset theme;
  final MeasurementCurve curve;

  final ImpulseDisplayMode displayMode;
  final bool cursorMode;

  @override
  State<ImpulsePlot> createState() => _ImpulsePlotState();
}

class _ImpulsePlotState extends State<ImpulsePlot> {
  double _windowMs = 160.0;
  double _startWindowMs = 160.0;
  double? _cursorNormX;

  @override
  Widget build(BuildContext context) {
    final curve = widget.curve;
    final ir = curve.impulseResponse!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        const leftPad = 38.0;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: () => setState(() => _windowMs = 160.0),
          onTapDown: widget.cursorMode
              ? (d) => setState(
                  () => _cursorNormX =
                      ((d.localPosition.dx - leftPad) / math.max(1, size.width - leftPad - 10))
                          .clamp(0.0, 1.0),
                )
              : null,
          onPanUpdate: widget.cursorMode
              ? (d) => setState(
                  () => _cursorNormX =
                      ((d.localPosition.dx - leftPad) / math.max(1, size.width - leftPad - 10))
                          .clamp(0.0, 1.0),
                )
              : null,
          onScaleStart: widget.cursorMode ? null : (_) => _startWindowMs = _windowMs,
          onScaleUpdate: widget.cursorMode
              ? null
              : (d) {
                  if (d.scale == 1.0) return;
                  setState(() {
                    _windowMs = (_startWindowMs / d.horizontalScale).clamp(15.0, 650.0);
                  });
                },
          child: CustomPaint(
            size: size,
            painter: _ImpulsePainter(
              theme: widget.theme,
              ir: ir,
              sampleRate: curve.sampleRate,
              windowMs: _windowMs,
              mode: widget.displayMode,
              cursorNormX: widget.cursorMode ? _cursorNormX : null,
            ),
          ),
        );
      },
    );
  }
}

/// The echo numbers of a measurement, each with an explanation.
class ImpulseNumbers extends StatelessWidget {
  const ImpulseNumbers({super.key, required this.theme, required this.curve});

  final StudioThemePreset theme;
  final MeasurementCurve curve;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final ir = curve.impulseResponse!;
    final metrics = curve.metrics ?? DspEngine.analyzeImpulseResponse(ir, curve.sampleRate);
    final reflection = DspEngine.findFirstReflection(ir, curve.sampleRate);
    return TileGrid(
      children: [
        ValueTile(
          theme: t,
          label: tr('Echo time'),
          value: '${(metrics.rt60Ms / 1000).toStringAsFixed(2)} s',
          help: tr(
            'RT60: how long sound takes to fade by 60 dB. Living rooms are often 0.3 to 0.6 seconds. Large bare rooms take longer.',
          ),
        ),
        ValueTile(
          theme: t,
          label: tr('Early fade'),
          value: '${(metrics.edtMs / 1000).toStringAsFixed(2)} s',
          help: tr(
            'EDT: how quickly the first part of the echo fades. This is close to how echoey a room feels.',
          ),
        ),
        ValueTile(
          theme: t,
          label: tr('Clear range'),
          value: '${metrics.peakToFloorDb.round()} dB',
          help: tr(
            'How far the direct sound stands above the noise. Above 40 dB gives reliable echo times.',
          ),
        ),
        ValueTile(
          theme: t,
          label: tr('Speech'),
          value: '${metrics.c50Db.toStringAsFixed(1)} dB',
          help: tr(
            'C50: early sound compared with late echoes. Speech is usually easy to follow above 0 dB.',
          ),
        ),
        ValueTile(
          theme: t,
          label: tr('Music'),
          value: '${metrics.c80Db.toStringAsFixed(1)} dB',
          help: tr(
            'C80: like the speech value, but for music. Higher sounds clearer, lower sounds more spacious.',
          ),
        ),
        ValueTile(
          theme: t,
          label: tr('First echo'),
          value: reflection == null ? '–' : '${reflection.timeMs.toStringAsFixed(1)} ms',
          help: tr(
            'When the first strong reflection arrives after the direct sound. Each millisecond is about 34 cm of extra travel.',
          ),
        ),
      ],
    );
  }
}

class _ImpulsePainter extends CustomPainter {
  _ImpulsePainter({
    required this.theme,
    required this.ir,
    required this.sampleRate,
    required this.windowMs,
    required this.mode,
    required this.cursorNormX,
  });

  final StudioThemePreset theme;
  final Float64List ir;
  final int sampleRate;
  final double windowMs;
  final ImpulseDisplayMode mode;
  final double? cursorNormX;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      38,
      10,
      math.max(80, size.width - 10),
      math.max(36, size.height - 24),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = theme.plotBackground);

    final gridPaint = Paint()
      ..color = theme.gridMajor
      ..strokeWidth = 0.8;
    final labelStyle = AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 11);

    // Vertical time grid
    const ticks = 4;
    for (int i = 0; i <= ticks; i++) {
      final frac = i / ticks;
      final x = plot.left + frac * plot.width;
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), gridPaint);
      final ms = frac * windowMs;
      final tp = TextPainter(
        text: TextSpan(text: '${ms.round()}ms', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (x - tp.width / 2).clamp(plot.left, plot.right - tp.width);
      tp.paint(canvas, Offset(tx, plot.bottom + 5));
    }

    final samplesShown = math.min(ir.length, ((windowMs / 1000.0) * sampleRate).round());
    final step = math.max(1, samplesShown ~/ math.max(180, plot.width.round()));
    final path = Path();

    if (mode == ImpulseDisplayMode.etcDb) {
      const minDb = -65.0;
      const maxDb = 3.0;
      for (double db = -60; db <= 0; db += 15) {
        final y = plot.bottom - ((db - minDb) / (maxDb - minDb)) * plot.height;
        canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
        final tp = TextPainter(
          text: TextSpan(text: '${db.round()}', style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(plot.left - tp.width - 5, y - tp.height / 2));
      }

      canvas.save();
      canvas.clipRect(plot);
      final fillPath = Path()..moveTo(plot.left, plot.bottom);
      int idx = 0;
      for (int i = 0; i < samplesShown; i += step) {
        double maxAmp = 0.0;
        final end = math.min(samplesShown, i + step);
        for (int j = i; j < end; j++) {
          final a = ir[j].abs();
          if (a > maxAmp) maxAmp = a;
        }
        final db = maxAmp > 1e-6 ? 20.0 * DspEngine.log10(maxAmp) : -80.0;
        final x = plot.left + (i / math.max(1, samplesShown - 1)) * plot.width;
        final y = (plot.bottom - ((db - minDb) / (maxDb - minDb)) * plot.height).clamp(
          plot.top,
          plot.bottom,
        );
        if (idx == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        fillPath.lineTo(x, y);
        idx++;
      }
      fillPath
        ..lineTo(plot.right, plot.bottom)
        ..close();

      final grad = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [theme.secondary.withValues(alpha: 0.30), theme.secondary.withValues(alpha: 0.02)],
      ).createShader(plot);
      canvas.drawPath(fillPath, Paint()..shader = grad);
      canvas.drawPath(
        path,
        Paint()
          ..color = theme.secondary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7,
      );

      // Schroeder Energy Decay Curve (EDC) overlay
      final edc = DspEngine.computeEdcCurve(ir);
      if (edc.length == ir.length) {
        final edcPath = Path();
        int eIdx = 0;
        for (int i = 0; i < samplesShown; i += step) {
          final x = plot.left + (i / math.max(1, samplesShown - 1)) * plot.width;
          final y = (plot.bottom - ((edc[i] - minDb) / (maxDb - minDb)) * plot.height).clamp(
            plot.top,
            plot.bottom,
          );
          if (eIdx == 0) {
            edcPath.moveTo(x, y);
          } else {
            edcPath.lineTo(x, y);
          }
          eIdx++;
        }
        canvas.drawPath(
          edcPath,
          Paint()
            ..color = theme.primary.withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      }

      // First Early Reflection marker pin
      final refl = DspEngine.findFirstReflection(ir, sampleRate);
      if (refl != null && refl.timeMs + 5.0 <= windowMs) {
        final rx = plot.left + ((refl.timeMs + 5.0) / windowMs) * plot.width;
        final ry = (plot.bottom - ((refl.levelDb - minDb) / (maxDb - minDb)) * plot.height).clamp(
          plot.top + 8,
          plot.bottom - 8,
        );
        canvas.drawCircle(Offset(rx, ry), 4.0, Paint()..color = theme.danger);
        final tp = TextPainter(
          text: TextSpan(
            text:
                '${tr('Echo')} ${refl.timeMs.toStringAsFixed(1)}ms (${refl.distanceMeters.toStringAsFixed(1)}m)',
            style: AppThemes.monoStyle.copyWith(
              color: theme.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final bx = (rx + 6).clamp(plot.left + 4, plot.right - tp.width - 10);
        final by = (ry - tp.height - 10).clamp(plot.top + 4, plot.bottom - tp.height - 6);
        final rr = RRect.fromRectAndRadius(
          Rect.fromLTWH(bx - 4, by - 2, tp.width + 8, tp.height + 4),
          const Radius.circular(5),
        );
        canvas.drawRRect(rr, Paint()..color = theme.surfaceElevated.withValues(alpha: 0.9));
        canvas.drawRRect(
          rr,
          Paint()
            ..color = theme.danger.withValues(alpha: 0.7)
            ..style = PaintingStyle.stroke,
        );
        tp.paint(canvas, Offset(bx, by));
      }
      canvas.restore();
    } else {
      // Linear waveform view
      for (final v in [-1.0, -0.5, 0.0, 0.5, 1.0]) {
        final y = plot.center.dy - v * (plot.height * 0.46);
        canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
        final tp = TextPainter(
          text: TextSpan(text: v.toStringAsFixed(1), style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(plot.left - tp.width - 5, y - tp.height / 2));
      }

      canvas.save();
      canvas.clipRect(plot);
      final barPaint = Paint()
        ..color = theme.primary
        ..strokeWidth = 1.25;
      for (int i = 0; i < samplesShown; i += step) {
        double hi = -1.0;
        double lo = 1.0;
        final end = math.min(samplesShown, i + step);
        for (int j = i; j < end; j++) {
          final v = ir[j];
          if (v > hi) hi = v;
          if (v < lo) lo = v;
        }
        final x = plot.left + (i / math.max(1, samplesShown - 1)) * plot.width;
        final y1 = plot.center.dy - hi * (plot.height * 0.46);
        final y2 = plot.center.dy - lo * (plot.height * 0.46);
        canvas.drawLine(Offset(x, y1), Offset(x, y2), barPaint);
      }
      canvas.restore();
    }

    // Cursor
    if (cursorNormX != null) {
      final cx = plot.left + cursorNormX! * plot.width;
      final ms = cursorNormX! * windowMs;
      final distMeters = (ms / 1000.0) * 343.0; // speed of sound in air
      final sampleIdx = ((ms / 1000.0) * sampleRate).round().clamp(0, ir.length - 1);
      final valDb = ir[sampleIdx].abs() > 1e-6
          ? 20.0 * DspEngine.log10(ir[sampleIdx].abs())
          : -80.0;

      canvas.drawLine(
        Offset(cx, plot.top),
        Offset(cx, plot.bottom),
        Paint()..color = theme.textPrimary.withValues(alpha: 0.6),
      );
      final tp = TextPainter(
        text: TextSpan(
          text:
              '${ms.toStringAsFixed(1)} ms (${distMeters.toStringAsFixed(1)} m)  •  ${valDb.toStringAsFixed(1)} dB',
          style: AppThemes.monoStyle.copyWith(
            color: theme.textPrimary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final bw = tp.width + 12;
      double bx = cx + 8;
      if (bx + bw > plot.right - 4) bx = cx - bw - 8;
      final rr = RRect.fromRectAndRadius(
        Rect.fromLTWH(bx, plot.top + 8, bw, tp.height + 8),
        const Radius.circular(8),
      );
      canvas.drawRRect(rr, Paint()..color = theme.surfaceElevated.withValues(alpha: 0.94));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = theme.primary.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke,
      );
      tp.paint(canvas, Offset(bx + 6, plot.top + 12));
    }

    canvas.drawRect(
      plot,
      Paint()
        ..color = theme.border
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ImpulsePainter oldDelegate) => true;
}
