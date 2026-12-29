import 'dart:typed_data';

import 'package:flutter/material.dart'
    show
        Color,
        Size,
        TextPainter,
        TextSpan,
        TextStyle,
        TextDirection,
        FontWeight,
        CustomPainter,
        Canvas,
        Offset;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/dsp/peq_optimizer.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/widgets/response_chart.dart';

/// Builds a one-page PDF about one or more room measurements.
class ReportService {
  ReportService._();

  static const _ink = PdfColor.fromInt(0xFF17201D);
  static const _soft = PdfColor.fromInt(0xFF55605C);
  static const _lineColors = [
    Color(0xFF1B7F5C),
    Color(0xFFD9622B),
    Color(0xFF2B6CB0),
    Color(0xFF8B4BB8),
  ];

  /// The most curves that stay readable on one page.
  static const maxCurves = 4;

  static Future<Uint8List> build({
    required List<MeasurementCurve> curves,
    MeasurementProject? project,
    TargetCurveType target = TargetCurveType.flat,
    DateTime? now,
  }) async {
    final shown = curves.take(maxCurves).toList();
    final lines = [
      for (final (i, c) in shown.indexed) ChartLine(c.frequencies, c.magnitudesDb, _lineColors[i]),
    ];
    final (lo, hi) = ResponseChartPainter.rangeFor(lines);
    final chart = pw.MemoryImage(
      await paintToPng(
        ResponseChartPainter(lines: lines, colors: ChartColors.paper, minDb: lo, maxDb: hi),
        const Size(760, 330),
      ),
    );

    final date = _date(now ?? DateTime.now());
    final title = await _text(project?.name ?? tr('Room sound report'), 22, _ink, bold: true);
    final made = await _text(tr('Made with ToneBench on {date}', {'date': date}), 10, _soft);
    final notes = project == null || project.notes.isEmpty
        ? null
        : await _text(project.notes, 11, _ink);
    final chartTitle = await _text(tr('Level by frequency'), 13, _ink, bold: true);

    final headers = [
      tr('Measurement'),
      tr('Evenness'),
      tr('Bass down to'),
      tr('Bass peak'),
      tr('Echo time'),
    ];
    final headerCells = [for (final h in headers) await _text(h, 9, _soft, width: 100)];
    final rows = <pw.TableRow>[];
    for (final (i, c) in shown.indexed) {
      final r = DspEngine.analyzeRoomResponse(c);
      final name = await _text(
        c.isDemo ? '${c.name} (${tr('Demo')})' : c.name,
        10,
        PdfColor.fromInt(_lineColors[i].toARGB32()),
        bold: true,
        width: 170,
      );
      rows.add(
        pw.TableRow(
          children: [
            _cell(name),
            for (final v in [
              '±${r.flatnessDb.toStringAsFixed(1)} dB',
              '${r.lowExtHz.round()} Hz',
              '${r.worstModeHz.round()} Hz, ${r.worstModeDb.toStringAsFixed(1)} dB',
              c.metrics == null ? '-' : '${(c.metrics!.rt60Ms / 1000).toStringAsFixed(2)} s',
            ])
              _cell(await _text(v, 10, _ink)),
          ],
        ),
      );
    }

    final bands = PeqOptimizer.computeAutoPeq(curve: shown.first, target: target);
    final eqTitle = await _text(
      tr('Suggested EQ for {name}', {'name': shown.first.name}),
      13,
      _ink,
      bold: true,
    );
    final eqRows = [
      for (final b in bands)
        await _text(
          '${b.frequencyHz.round()} Hz   ${b.gainDb >= 0 ? '+' : ''}${b.gainDb.toStringAsFixed(1)} dB   Q ${b.q.toStringAsFixed(1)}',
          10,
          _ink,
        ),
    ];
    final caution = await _text(
      shown.any((c) => c.isDemo)
          ? tr('This report includes demo data that does not describe a real room.')
          : tr('Measured with a phone. Use it as a guide, not as a certified test.'),
      9,
      _soft,
    );

    final doc = pw.Document(title: 'ToneBench', creator: 'ToneBench');
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        footer: (_) => pw.Padding(padding: const pw.EdgeInsets.only(top: 10), child: caution),
        build: (_) => [
          title,
          pw.SizedBox(height: 4),
          made,
          if (notes != null) ...[pw.SizedBox(height: 10), notes],
          pw.SizedBox(height: 22),
          chartTitle,
          pw.SizedBox(height: 8),
          pw.Image(chart, width: 515),
          pw.SizedBox(height: 14),
          pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: PdfColor.fromInt(0xFFDDE2E0)),
              bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFDDE2E0)),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.4),
              1: pw.FlexColumnWidth(1.2),
              2: pw.FlexColumnWidth(1.3),
              3: pw.FlexColumnWidth(1.7),
              4: pw.FlexColumnWidth(1.1),
            },
            children: [
              pw.TableRow(children: [for (final h in headerCells) _cell(h)]),
              ...rows,
            ],
          ),
          if (eqRows.isNotEmpty) ...[
            pw.SizedBox(height: 22),
            eqTitle,
            pw.SizedBox(height: 6),
            for (final r in eqRows)
              pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: r),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static pw.Widget _cell(pw.Widget child) =>
      pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 3), child: child);

  /// The PDF fonts only cover Western European letters. Any other text, such as
  /// Hindi or Japanese, is drawn by the phone and placed as a sharp picture.
  static Future<pw.Widget> _text(
    String text,
    double size,
    PdfColor color, {
    bool bold = false,
    double width = 515,
  }) async {
    if (text.runes.every((r) => r == 10 || (r >= 32 && r < 127) || (r >= 160 && r < 256))) {
      return pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: Color(color.toInt()),
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    final box = Size(painter.width.ceilToDouble(), painter.height.ceilToDouble());
    final png = await paintToPng(_TextOnly(painter), box, scale: 4);
    return pw.Image(pw.MemoryImage(png), width: box.width, height: box.height);
  }
}

class _TextOnly extends CustomPainter {
  _TextOnly(this.painter);
  final TextPainter painter;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, Offset.zero);

  @override
  bool shouldRepaint(_TextOnly old) => false;
}
