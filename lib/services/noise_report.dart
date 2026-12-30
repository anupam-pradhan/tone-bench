import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show Size;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/services/report_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/noise_log_view.dart';
import 'package:tonebench/widgets/response_chart.dart';

/// A PDF of one noise log, with its chart, numbers and loud moments.
class NoiseReport {
  NoiseReport._();

  static const _ink = PdfColor.fromInt(0xFF17191B);
  static const _soft = PdfColor.fromInt(0xFF555B60);
  static const _line = PdfColor.fromInt(0xFFDDE0E2);

  /// The longest list of loud moments that is still useful to read.
  static const maxEvents = 200;

  static Future<Uint8List> build(SplSessionRecord log) async {
    final stats = log.stats;
    final events = log.loudEvents;
    final chart = pw.MemoryImage(
      await paintToPng(
        LogChartPainter(theme: AppThemes.byId('paper'), log: log),
        const Size(760, 260),
      ),
    );
    final numbers = [
      (tr('Average'), 'L${log.weighting}eq ${stats.leqDb.toStringAsFixed(1)} dB'),
      (tr('Highest'), '${log.maxDb.toStringAsFixed(1)} dB'),
      (tr('Loud parts'), 'L10 ${stats.l10Db.toStringAsFixed(1)} dB'),
      (tr('Background'), 'L90 ${stats.l90Db.toStringAsFixed(1)} dB'),
      (tr('Length'), logLength(log.durationSec)),
      if (log.hasDose) (tr('Daily noise'), '${stats.dosePercent.toStringAsFixed(1)}%'),
    ];
    final cells = [
      for (final (name, value) in numbers)
        pw.Container(
          width: 165,
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              await ReportService.text(name, 9, _soft, width: 160),
              await ReportService.text(value, 14, _ink, bold: true, width: 160),
            ],
          ),
        ),
    ];
    final title = await ReportService.text(log.name, 22, _ink, bold: true);
    final from = await ReportService.text(
      '${_stamp(log.startedAt)} - ${_stamp(log.timeAt(log.durationSec))}',
      11,
      _soft,
    );
    final heading = await ReportService.text(
      '${tr('Louder than {n} dB', {'n': log.limitDb.round()})}: ${events.length}',
      13,
      _ink,
      bold: true,
    );
    final note = log.note.isEmpty ? null : await ReportService.text(log.note, 11, _ink);
    final heardTitle = log.marks.isEmpty
        ? null
        : await ReportService.text(tr('What you heard'), 13, _ink, bold: true);
    // Drawn as pictures, because the built-in PDF font has no Asian letters.
    final heard = <String, pw.Widget>{
      for (final what in {for (final m in log.marks) m.what})
        what: await ReportService.text(tr(what), 10, _ink, width: 300),
    };
    final caution = await ReportService.text(
      tr('Measured with a phone. Use it as a guide, not as a certified test.'),
      9,
      _soft,
    );

    final doc = pw.Document(title: 'ToneBench', creator: 'ToneBench')
      ..addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          footer: (_) => pw.Padding(padding: const pw.EdgeInsets.only(top: 10), child: caution),
          build: (_) => [
            title,
            pw.SizedBox(height: 4),
            from,
            if (note != null) ...[pw.SizedBox(height: 10), note],
            pw.SizedBox(height: 18),
            pw.Image(chart, width: 515),
            pw.SizedBox(height: 12),
            pw.Wrap(spacing: 8, children: cells),
            pw.SizedBox(height: 18),
            if (heardTitle != null) ...[
              heardTitle,
              pw.SizedBox(height: 6),
              for (final m in log.marks.take(maxEvents))
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 3),
                  child: pw.Row(
                    children: [
                      pw.Expanded(child: _plain(_stamp(log.timeAt(m.sec)))),
                      pw.Expanded(flex: 2, child: heard[m.what]!),
                    ],
                  ),
                ),
              pw.SizedBox(height: 18),
            ],
            heading,
            pw.SizedBox(height: 6),
            for (final e in events.take(maxEvents))
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
                ),
                child: pw.Row(
                  children: [
                    pw.Expanded(child: _plain(_stamp(log.timeAt(e.startSec)))),
                    pw.Expanded(child: _plain(logLength(e.seconds))),
                    _plain('${e.highestDb.round()} dB'),
                  ],
                ),
              ),
            if (events.length > maxEvents) _plain('+ ${events.length - maxEvents}'),
          ],
        ),
      );
    return doc.save();
  }

  static pw.Widget _plain(String text) =>
      pw.Text(text, style: const pw.TextStyle(fontSize: 10, color: _ink));

  static String _stamp(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }
}
