import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class SpectrogramView extends StatefulWidget {
  const SpectrogramView({
    super.key,
    required this.theme,
    required this.settings,
    required this.columns,
    required this.revision,
    required this.floorDb,
    required this.ceilDb,
    required this.timeElapsed,
    required this.cursorMode,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final List<Float32List> columns;
  final int revision;
  final double floorDb;
  final double ceilDb;
  final double timeElapsed;
  final bool cursorMode;

  @override
  State<SpectrogramView> createState() => _SpectrogramViewState();
}

class _SpectrogramViewState extends State<SpectrogramView> {
  ui.Image? _image;
  int _lastDecodedRevision = -1;
  String _lastColormapId = '';
  bool _decoding = false;
  late Uint32List _lut;

  Offset? _cursorNorm;
  double _zoomX = 1.0;
  double _zoomY = 1.0;
  double _startZoomX = 1.0;
  double _startZoomY = 1.0;

  @override
  void initState() {
    super.initState();
    _lastColormapId = widget.settings.colormapId;
    _lut = SpectrogramColormap.byId(_lastColormapId).buildRgbaLut();
    _scheduleDecode();
  }

  @override
  void didUpdateWidget(covariant SpectrogramView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settings.colormapId != _lastColormapId) {
      _lastColormapId = widget.settings.colormapId;
      _lut = SpectrogramColormap.byId(_lastColormapId).buildRgbaLut();
      _lastDecodedRevision = -1;
    }
    if (widget.revision != _lastDecodedRevision) {
      _scheduleDecode();
    }
  }

  void _scheduleDecode() {
    if (_decoding || widget.columns.isEmpty) return;
    _decoding = true;
    final cols = List<Float32List>.from(widget.columns);
    final rev = widget.revision;
    final width = cols.length;
    final height = cols.first.length;
    final floor = widget.floorDb;
    final invRange = 1.0 / math.max(1.0, widget.ceilDb - floor);

    final pixels = Uint32List(width * height);
    for (int x = 0; x < width; x++) {
      final col = cols[x];
      for (int y = 0; y < height; y++) {
        // Flip vertically so low frequencies sit at bottom, high frequencies at top.
        final val = col[height - 1 - y];
        final norm = ((val - floor) * invRange).clamp(0.0, 1.0);
        final lutIdx = (norm * 255.0).round().clamp(0, 255);
        pixels[y * width + x] = _lut[lutIdx];
      }
    }

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels.buffer.asUint8List(),
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );

    completer.future.then((img) {
      if (!mounted) {
        img.dispose();
        return;
      }
      final prev = _image;
      setState(() {
        _image = img;
        _lastDecodedRevision = rev;
        _decoding = false;
      });
      prev?.dispose();
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  double _yToFreq(double normYFromTop) {
    final normFromBottom = 1.0 - normYFromTop;
    if (widget.settings.spectrogramLinear) {
      return 20.0 + normFromBottom * (20000.0 - 20.0);
    }
    final logMin = DspEngine.log10(20.0);
    final logMax = DspEngine.log10(20000.0);
    return math.pow(10.0, logMin + normFromBottom * (logMax - logMin)).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final colormap = SpectrogramColormap.byId(widget.settings.colormapId);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final leftPad = 38.0 * widget.settings.labelScale.clamp(0.85, 1.3);
        const rightPad = 24.0;
        final bottomPad = 24.0 * widget.settings.labelScale.clamp(0.85, 1.3);
        final plot = Rect.fromLTRB(
          leftPad,
          10,
          math.max(leftPad + 40, size.width - rightPad),
          math.max(30, size.height - bottomPad),
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: () => setState(() {
            _zoomX = 1.0;
            _zoomY = 1.0;
          }),
          onTapDown: widget.cursorMode
              ? (d) {
                  final nx = ((d.localPosition.dx - plot.left) / plot.width).clamp(0.0, 1.0);
                  final ny = ((d.localPosition.dy - plot.top) / plot.height).clamp(0.0, 1.0);
                  setState(() => _cursorNorm = Offset(nx, ny));
                }
              : null,
          onPanUpdate: widget.cursorMode
              ? (d) {
                  final nx = ((d.localPosition.dx - plot.left) / plot.width).clamp(0.0, 1.0);
                  final ny = ((d.localPosition.dy - plot.top) / plot.height).clamp(0.0, 1.0);
                  setState(() => _cursorNorm = Offset(nx, ny));
                }
              : null,
          onScaleStart: widget.cursorMode
              ? null
              : (_) {
                  _startZoomX = _zoomX;
                  _startZoomY = _zoomY;
                },
          onScaleUpdate: widget.cursorMode
              ? null
              : (d) {
                  if (d.scale == 1.0) return;
                  setState(() {
                    _zoomX = (_startZoomX * d.horizontalScale).clamp(1.0, 5.0);
                    _zoomY = (_startZoomY * d.verticalScale).clamp(1.0, 5.0);
                  });
                },
          child: Stack(
            children: [
              CustomPaint(
                size: size,
                painter: _SpectrogramPainter(
                  theme: widget.theme,
                  settings: widget.settings,
                  image: _image,
                  colormap: colormap,
                  plot: plot,
                  floorDb: widget.floorDb,
                  ceilDb: widget.ceilDb,
                  colCount: widget.columns.length,
                  zoomX: _zoomX,
                  zoomY: _zoomY,
                  cursorNorm: widget.cursorMode ? _cursorNorm : null,
                  yToFreq: _yToFreq,
                  columns: widget.columns,
                ),
              ),
              if (widget.columns.isEmpty)
                Center(
                  child: Text(
                    'Listening for audio…',
                    style: TextStyle(color: widget.theme.textMuted, fontSize: 13),
                  ),
                ),
              // Linear/Log quick badge
              Positioned(
                top: 16,
                left: leftPad + 8,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: widget.theme.surface.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: widget.theme.border),
                    ),
                    child: Text(
                      '${widget.settings.spectrogramLinear ? 'LINEAR' : 'LOG'}  •  ${colormap.name.toUpperCase()}',
                      style: AppThemes.monoStyle.copyWith(
                        color: widget.theme.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SpectrogramPainter extends CustomPainter {
  _SpectrogramPainter({
    required this.theme,
    required this.settings,
    required this.image,
    required this.colormap,
    required this.plot,
    required this.floorDb,
    required this.ceilDb,
    required this.colCount,
    required this.zoomX,
    required this.zoomY,
    required this.cursorNorm,
    required this.yToFreq,
    required this.columns,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final ui.Image? image;
  final SpectrogramColormap colormap;
  final Rect plot;
  final double floorDb;
  final double ceilDb;
  final int colCount;
  final double zoomX;
  final double zoomY;
  final Offset? cursorNorm;
  final double Function(double) yToFreq;
  final List<Float32List> columns;

  double _freqToY(double f) {
    if (settings.spectrogramLinear) {
      final norm = ((f - 20.0) / (20000.0 - 20.0)).clamp(0.0, 1.0);
      return plot.bottom - norm * plot.height;
    }
    final logMin = DspEngine.log10(20.0);
    final logMax = DspEngine.log10(20000.0);
    final norm = ((DspEngine.log10(f.clamp(20.0, 20000.0)) - logMin) / (logMax - logMin)).clamp(0.0, 1.0);
    return plot.bottom - norm * plot.height;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = theme.plotBackground);

    // Draw decoded waterfall image
    if (image != null) {
      canvas.save();
      canvas.clipRect(plot);
      final srcW = image!.width / zoomX;
      final srcH = image!.height / zoomY;
      final src = Rect.fromLTWH(
        image!.width - srcW,
        image!.height - srcH,
        srcW,
        srcH,
      );
      // Right-align newest columns when buffer is filling up
      final fillRatio = (colCount / 180.0).clamp(0.0, 1.0);
      final dstLeft = plot.right - plot.width * math.max(fillRatio, zoomX > 1 ? 1.0 : fillRatio);
      final dst = Rect.fromLTRB(dstLeft, plot.top, plot.right, plot.bottom);
      canvas.drawImageRect(
        image!,
        src,
        dst,
        Paint()..filterQuality = FilterQuality.low,
      );
      canvas.restore();
    }

    // Frequency grid & labels
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 0.6;
    final labelStyle = AppThemes.monoStyle.copyWith(
      color: theme.textMuted,
      fontSize: 9.5 * settings.labelScale.clamp(0.85, 1.3),
      fontWeight: FontWeight.w500,
    );

    final freqs = settings.spectrogramLinear
        ? [2000, 4000, 6000, 8000, 10000, 12000, 14000, 16000, 18000]
        : [30, 60, 100, 200, 500, 1000, 2000, 5000, 10000, 20000];

    for (final fi in freqs) {
      final y = _freqToY(fi.toDouble());
      if (y < plot.top + 4 || y > plot.bottom - 4) continue;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final text = fi >= 1000 ? '${fi ~/ 1000}k' : '$fi';
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plot.left - tp.width - 5, y - tp.height / 2));
    }

    // Timescale labels (approx 33 ms per column => 180 cols ~= 6s)
    const totalSec = 6.0;
    for (int i = 0; i <= 3; i++) {
      final frac = i / 3.0;
      final x = plot.left + frac * plot.width;
      final secAgo = totalSec * (1.0 - frac);
      final text = i == 3 ? 'Now' : '-${secAgo.toStringAsFixed(0)}s';
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (x - tp.width / 2).clamp(plot.left, plot.right - tp.width);
      tp.paint(canvas, Offset(tx, plot.bottom + 5));
    }

    // Right-side colorbar scale
    final barRect = Rect.fromLTWH(plot.right + 6, plot.top, 8, plot.height);
    final grad = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: colormap.stops,
    ).createShader(barRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(barRect, const Radius.circular(3)),
      Paint()..shader = grad,
    );

    // Cursor inspection overlay
    if (cursorNorm != null && columns.isNotEmpty) {
      final cx = plot.left + cursorNorm!.dx * plot.width;
      final cy = plot.top + cursorNorm!.dy * plot.height;
      final freq = yToFreq(cursorNorm!.dy);
      final secAgo = totalSec * (1.0 - cursorNorm!.dx);
      final colIdx = (cursorNorm!.dx * (columns.length - 1)).round().clamp(0, columns.length - 1);
      final col = columns[colIdx];
      final binIdx = ((1.0 - cursorNorm!.dy) * (col.length - 1)).round().clamp(0, col.length - 1);
      final db = col[binIdx];

      final gp = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.0;
      canvas.drawLine(Offset(cx, plot.top), Offset(cx, plot.bottom), gp);
      canvas.drawLine(Offset(plot.left, cy), Offset(plot.right, cy), gp);

      final fLabel = freq >= 1000
          ? '${(freq / 1000).toStringAsFixed(2)} kHz'
          : '${freq.toStringAsFixed(0)} Hz';
      final tp = TextPainter(
        text: TextSpan(
          text: '$fLabel  •  -${secAgo.toStringAsFixed(1)}s  •  ${db.toStringAsFixed(1)} dB',
          style: AppThemes.monoStyle.copyWith(
            color: theme.textPrimary,
            fontSize: 10.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final bw = tp.width + 14;
      final bh = tp.height + 8;
      double bx = cx + 8;
      if (bx + bw > plot.right - 4) bx = cx - bw - 8;
      final rr = RRect.fromRectAndRadius(
        Rect.fromLTWH(bx, plot.top + 8, bw, bh),
        const Radius.circular(8),
      );
      canvas.drawRRect(rr, Paint()..color = theme.surfaceElevated.withValues(alpha: 0.94));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = theme.primary.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke,
      );
      tp.paint(canvas, Offset(bx + 7, plot.top + 12));
    }

    // Outer frame
    canvas.drawRect(
      plot,
      Paint()
        ..color = theme.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _SpectrogramPainter oldDelegate) => true;
}
