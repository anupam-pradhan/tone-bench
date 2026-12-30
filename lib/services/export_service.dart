import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tonebench/models/analyzer_models.dart';

class ExportService {
  ExportService._();

  /// Opens the share sheet for a file made in memory.
  static Future<bool> shareBytes(Uint8List bytes, String name, String mimeType) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mimeType, name: name)],
          fileNameOverrides: [name],
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Captures a RepaintBoundary widget as a crisp PNG and opens the share/download sheet.
  static Future<bool> exportWidgetPng(
    GlobalKey boundaryKey, {
    String filePrefix = 'tonebench',
    double pixelRatio = 2.5,
  }) async {
    try {
      final ctx = boundaryKey.currentContext;
      if (ctx == null) return false;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return false;

      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return false;

      final bytes = byteData.buffer.asUint8List();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = XFile.fromData(bytes, mimeType: 'image/png', name: '${filePrefix}_$stamp.png');
      await SharePlus.instance.share(ShareParams(files: [file], text: 'ToneBench capture'));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Exports live/paused RTA spectrum bins as a standard CSV file.
  static Future<bool> exportSpectrumCsv({
    required Float64List spectrumDb,
    Float64List? slowDb,
    Float64List? peakDb,
    required int sampleRate,
    required int fftSize,
    String filePrefix = 'tonebench_rta',
  }) async {
    try {
      final buf = StringBuffer()..writeln('frequency_hz,magnitude_dbfs,slow_dbfs,peak_hold_dbfs');
      final binHz = sampleRate / fftSize;
      for (int i = 1; i < spectrumDb.length; i++) {
        final f = i * binHz;
        if (f < 15.0 || f > 22050.0) continue;
        final fast = spectrumDb[i].toStringAsFixed(2);
        final slow = slowDb != null && i < slowDb.length ? slowDb[i].toStringAsFixed(2) : '';
        final peak = peakDb != null && i < peakDb.length ? peakDb[i].toStringAsFixed(2) : '';
        buf.writeln('${f.toStringAsFixed(2)},$fast,$slow,$peak');
      }

      final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = XFile.fromData(bytes, mimeType: 'text/csv', name: '${filePrefix}_$stamp.csv');
      await SharePlus.instance.share(
        ShareParams(files: [file], text: 'ToneBench RTA Spectrum CSV'),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Exports a saved sweep/measurement curve (and optional IR metadata) as CSV.
  static Future<bool> exportCurveCsv(MeasurementCurve curve) async {
    try {
      final safeName = curve.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final buf = StringBuffer()
        ..writeln('# Measurement: ${curve.name}')
        ..writeln('# Date: ${curve.timestamp.toIso8601String()}')
        ..writeln('# Channel: ${curve.channel.label}')
        ..writeln('# Sample Rate: ${curve.sampleRate} Hz');
      if (curve.metrics != null) {
        buf
          ..writeln('# RT60: ${curve.metrics!.rt60Ms.toStringAsFixed(1)} ms')
          ..writeln('# EDT: ${curve.metrics!.edtMs.toStringAsFixed(1)} ms')
          ..writeln('# C50: ${curve.metrics!.c50Db.toStringAsFixed(2)} dB')
          ..writeln('# C80: ${curve.metrics!.c80Db.toStringAsFixed(2)} dB');
      }
      buf.writeln('frequency_hz,magnitude_db');
      for (int i = 0; i < curve.frequencies.length; i++) {
        buf.writeln(
          '${curve.frequencies[i].toStringAsFixed(2)},${curve.magnitudesDb[i].toStringAsFixed(2)}',
        );
      }

      final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
      final file = XFile.fromData(
        bytes,
        mimeType: 'text/csv',
        name: 'tonebench_${safeName.isEmpty ? 'sweep' : safeName}.csv',
      );
      await SharePlus.instance.share(
        ShareParams(files: [file], text: 'ToneBench Measurement: ${curve.name}'),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Exports a saved measurement as a REW/VituixCAD-compatible .FRD text file
  /// ("freq_hz  magnitude_db  phase_deg") for loudspeaker & crossover design.
  static Future<bool> exportCurveFrd(MeasurementCurve curve) async {
    try {
      final safeName = curve.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final buf = StringBuffer()
        ..writeln('* ToneBench FRD Export')
        ..writeln('* Measurement: ${curve.name}')
        ..writeln('* Channel: ${curve.channel.label}')
        ..writeln('* Sample Rate: ${curve.sampleRate} Hz');
      for (int i = 0; i < curve.frequencies.length; i++) {
        buf.writeln(
          '${curve.frequencies[i].toStringAsFixed(2)}\t${curve.magnitudesDb[i].toStringAsFixed(2)}\t0.00',
        );
      }

      final bytes = Uint8List.fromList(utf8.encode(buf.toString()));
      final file = XFile.fromData(
        bytes,
        mimeType: 'text/plain',
        name: 'tonebench_${safeName.isEmpty ? 'sweep' : safeName}.frd',
      );
      await SharePlus.instance.share(
        ShareParams(files: [file], text: 'ToneBench FRD: ${curve.name}'),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
