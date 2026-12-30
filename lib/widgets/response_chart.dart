import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/theme/app_themes.dart';

/// Colours for a response chart, on screen or on white paper.
class ChartColors {
  const ChartColors({required this.background, required this.grid, required this.text});

  factory ChartColors.of(StudioThemePreset t) =>
      ChartColors(background: t.plotBackground, grid: t.gridMajor, text: t.textSecondary);

  static const paper = ChartColors(
    background: Color(0xFFFFFFFF),
    grid: Color(0xFFDDE2E0),
    text: Color(0xFF4A5551),
  );

  final Color background;
  final Color grid;
  final Color text;
}

class ChartLine {
  const ChartLine(this.frequencies, this.values, this.color);
  final Float64List frequencies;
  final Float64List values;
  final Color color;
}

/// A still chart of level against frequency, from 20 Hz to 20 kHz.
class ResponseChartPainter extends CustomPainter {
  ResponseChartPainter({
    required this.lines,
    required this.colors,
    required this.minDb,
    required this.maxDb,
    this.markZero = false,
  });

  final List<ChartLine> lines;
  final ChartColors colors;
  final double minDb;
  final double maxDb;
  final bool markZero;

  /// A range that fits [lines], in steps of 10 dB.
  static (double, double) rangeFor(List<ChartLine> lines, {double minSpan = 30}) {
    double lo = double.infinity;
    double hi = double.negativeInfinity;
    for (final l in lines) {
      for (int i = 0; i < l.values.length; i++) {
        // Phones and small speakers say little outside this range.
        if (l.frequencies[i] < 30 || l.frequencies[i] > 16000) continue;
        lo = math.min(lo, l.values[i]);
        hi = math.max(hi, l.values[i]);
      }
    }
    if (!lo.isFinite || !hi.isFinite) return (-40, 0);
    double max = (hi / 10).ceil() * 10.0;
    double min = (lo / 10).floor() * 10.0;
    if (max - min < minSpan) min = max - minSpan;
    return (math.max(min, max - 80), max);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.background);
    final plot = Rect.fromLTRB(38, 10, size.width - 12, size.height - 24);
    const decades = 3.0;
    double x(double f) =>
        plot.left + (DspEngine.log10(f) - DspEngine.log10(20)) / decades * plot.width;
    double y(double db) => plot.bottom - (db - minDb) / (maxDb - minDb) * plot.height;

    final grid = Paint()
      ..color = colors.grid
      ..strokeWidth = 1;
    void label(String s, Offset Function(Size) at) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(color: colors.text, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at(tp.size));
    }

    for (final f in [20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 20000]) {
      final px = x(f.toDouble());
      canvas.drawLine(Offset(px, plot.top), Offset(px, plot.bottom), grid);
      label(
        f >= 1000 ? '${f ~/ 1000}k' : '$f',
        (s) =>
            Offset((px - s.width / 2).clamp(plot.left - 6, size.width - s.width), plot.bottom + 5),
      );
    }
    final step = maxDb - minDb > 45 ? 20.0 : (maxDb - minDb > 24 ? 10.0 : 5.0);
    for (double db = (minDb / step).ceil() * step; db <= maxDb + 0.01; db += step) {
      final py = y(db);
      canvas.drawLine(
        Offset(plot.left, py),
        Offset(plot.right, py),
        markZero && db.abs() < 0.01
            ? (Paint()
                ..color = colors.text
                ..strokeWidth = 1.4)
            : grid,
      );
      label('${db.round()}', (s) => Offset(plot.left - s.width - 6, py - s.height / 2));
    }

    canvas.save();
    canvas.clipRect(plot);
    for (final l in lines) {
      final path = Path();
      for (int i = 0; i < l.values.length; i++) {
        final p = Offset(x(l.frequencies[i].clamp(20.0, 20000.0)), y(l.values[i]));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = l.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ResponseChartPainter old) => true;
}

/// Draws [painter] into a PNG, for reports.
Future<Uint8List> paintToPng(CustomPainter painter, Size size, {double scale = 3}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  painter.paint(canvas, size);
  final image = await recorder.endRecording().toImage(
    (size.width * scale).round(),
    (size.height * scale).round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
