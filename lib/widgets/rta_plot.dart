import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:tonebench/dsp/acoustics_lab.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/theme/app_themes.dart';

class RtaPlot extends StatefulWidget {
  const RtaPlot({
    super.key,
    required this.theme,
    required this.settings,
    required this.fastDb,
    required this.slowDb,
    required this.peakHoldDb,
    required this.sampleRate,
    required this.dominantPeak,
    required this.topPeaks,
    required this.savedCurves,
    required this.showCurves,
    required this.cursorMode,
    this.sweepOnlyMode = false,
    this.diffCurveAId,
    this.diffCurveBId,
    this.unreliableCurve,
    this.onLegendMoved,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final Float64List fastDb;
  final Float64List slowDb;
  final Float64List peakHoldDb;
  final int sampleRate;
  final PeakInfo dominantPeak;
  final List<PeakInfo> topPeaks;
  final List<MeasurementCurve> savedCurves;
  final bool showCurves;
  final bool cursorMode;
  final bool sweepOnlyMode;
  final String? diffCurveAId;
  final String? diffCurveBId;

  /// Shades where this sweep is uncertain.
  final MeasurementCurve? unreliableCurve;

  /// Called with the new place of the labels, from 0 to 1 in each direction.
  final ValueChanged<Offset>? onLegendMoved;

  @override
  State<RtaPlot> createState() => _RtaPlotState();
}

class _RtaPlotState extends State<RtaPlot> {
  // Interactive view window (frequency & dB bounds)
  double _viewMinFreq = 20.0;
  double _viewMaxFreq = 20000.0;
  double _viewMinDb = -120.0;
  double _viewMaxDb = 0.0;
  bool _hasCustomZoom = false;

  // Gesture state
  double _startMinFreq = 20.0;
  double _startMaxFreq = 20000.0;
  double _startMinDb = -120.0;
  double _startMaxDb = 0.0;
  Offset? _startFocal;

  // Cursor inspection position (normalized 0..1 inside plot rect)
  Offset? _cursorNorm;

  // The labels follow the finger here, and are saved when it lifts.
  final GlobalKey _legendKey = GlobalKey();
  Offset? _legendDrag;
  Size _legendRoom = const Size(1, 1);

  @override
  void didUpdateWidget(covariant RtaPlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasCustomZoom) {
      if (widget.sweepOnlyMode) {
        _viewMinDb = -50.0;
        _viewMaxDb = 15.0;
      } else {
        _viewMinDb = widget.settings.minDb;
        _viewMaxDb = widget.settings.maxDb;
      }
      _viewMinFreq = 20.0;
      _viewMaxFreq = 20000.0;
    }
  }

  void _resetZoom() {
    setState(() {
      _hasCustomZoom = false;
      _viewMinFreq = 20.0;
      _viewMaxFreq = 20000.0;
      _viewMinDb = widget.sweepOnlyMode ? -50.0 : widget.settings.minDb;
      _viewMaxDb = widget.sweepOnlyMode ? 15.0 : widget.settings.maxDb;
    });
  }

  void _updateCursor(Offset localPos, Size size) {
    final plot = _plotRect(size);
    if (plot.width <= 0 || plot.height <= 0) return;
    final nx = ((localPos.dx - plot.left) / plot.width).clamp(0.0, 1.0);
    final ny = ((localPos.dy - plot.top) / plot.height).clamp(0.0, 1.0);
    setState(() => _cursorNorm = Offset(nx, ny));
  }

  Rect _plotRect(Size size) {
    final leftPad = 38.0 * widget.settings.labelScale.clamp(0.85, 1.3);
    final bottomPad = 24.0 * widget.settings.labelScale.clamp(0.85, 1.3);
    return Rect.fromLTRB(
      leftPad,
      10,
      math.max(leftPad + 40, size.width - 10),
      math.max(30, size.height - bottomPad),
    );
  }

  @override
  Widget build(BuildContext context) {
    final minDb = _hasCustomZoom
        ? _viewMinDb
        : (widget.sweepOnlyMode ? -50.0 : widget.settings.minDb);
    final maxDb = _hasCustomZoom
        ? _viewMaxDb
        : (widget.sweepOnlyMode ? 15.0 : widget.settings.maxDb);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: _resetZoom,
          onTapDown: widget.cursorMode ? (d) => _updateCursor(d.localPosition, size) : null,
          onPanUpdate: widget.cursorMode ? (d) => _updateCursor(d.localPosition, size) : null,
          onScaleStart: widget.cursorMode
              ? null
              : (d) {
                  _startMinFreq = _viewMinFreq;
                  _startMaxFreq = _viewMaxFreq;
                  _startMinDb = minDb;
                  _startMaxDb = maxDb;
                  _startFocal = d.localFocalPoint;
                },
          onScaleUpdate: widget.cursorMode
              ? null
              : (d) {
                  if (_startFocal == null) return;
                  final plot = _plotRect(size);
                  final isLog = widget.settings.frequencyScale == FrequencyScale.logarithmic;

                  final startFMin = isLog ? DspEngine.log10(_startMinFreq) : _startMinFreq;
                  final startFMax = isLog ? DspEngine.log10(_startMaxFreq) : _startMaxFreq;
                  final fSpan = startFMax - startFMin;
                  final dbSpan = _startMaxDb - _startMinDb;

                  final sx = d.scale == 1.0 ? 1.0 : d.horizontalScale.clamp(0.4, 3.0);
                  final sy = d.scale == 1.0 ? 1.0 : d.verticalScale.clamp(0.4, 3.0);

                  final newFSpan = (fSpan / sx).clamp(isLog ? 0.25 : 200.0, isLog ? 3.05 : 20000.0);
                  final newDbSpan = (dbSpan / sy).clamp(18.0, 160.0);

                  final anchorX = ((_startFocal!.dx - plot.left) / plot.width).clamp(0.0, 1.0);
                  final anchorY =
                      1.0 - ((_startFocal!.dy - plot.top) / plot.height).clamp(0.0, 1.0);

                  final panFracX = (d.localFocalPoint.dx - _startFocal!.dx) / plot.width;
                  final panFracY = (d.localFocalPoint.dy - _startFocal!.dy) / plot.height;

                  final anchorF = startFMin + anchorX * fSpan;
                  double nFMin = anchorF - anchorX * newFSpan - panFracX * newFSpan;
                  double nFMax = nFMin + newFSpan;

                  final limitMin = isLog ? DspEngine.log10(20.0) : 20.0;
                  final limitMax = isLog ? DspEngine.log10(20000.0) : 20000.0;
                  if (nFMin < limitMin) {
                    nFMin = limitMin;
                    nFMax = math.min(limitMax, nFMin + newFSpan);
                  }
                  if (nFMax > limitMax) {
                    nFMax = limitMax;
                    nFMin = math.max(limitMin, nFMax - newFSpan);
                  }

                  final anchorDb = _startMinDb + anchorY * dbSpan;
                  double nDbMin = anchorDb - anchorY * newDbSpan + panFracY * newDbSpan;
                  double nDbMax = nDbMin + newDbSpan;
                  if (nDbMin < -160.0) {
                    nDbMin = -160.0;
                    nDbMax = math.min(24.0, nDbMin + newDbSpan);
                  }
                  if (nDbMax > 24.0) {
                    nDbMax = 24.0;
                    nDbMin = math.max(-160.0, nDbMax - newDbSpan);
                  }

                  setState(() {
                    _hasCustomZoom = true;
                    _viewMinFreq = isLog ? math.pow(10.0, nFMin).toDouble() : nFMin;
                    _viewMaxFreq = isLog ? math.pow(10.0, nFMax).toDouble() : nFMax;
                    _viewMinDb = nDbMin;
                    _viewMaxDb = nDbMax;
                  });
                },
          child: Stack(
            children: [
              CustomPaint(
                size: size,
                painter: _RtaPainter(
                  theme: widget.theme,
                  settings: widget.settings,
                  fastDb: widget.fastDb,
                  slowDb: widget.slowDb,
                  peakHoldDb: widget.peakHoldDb,
                  sampleRate: widget.sampleRate,
                  dominantPeak: widget.dominantPeak,
                  topPeaks: widget.topPeaks,
                  savedCurves: widget.savedCurves,
                  showCurves: widget.showCurves,
                  sweepOnlyMode: widget.sweepOnlyMode,
                  viewMinFreq: _viewMinFreq,
                  viewMaxFreq: _viewMaxFreq,
                  viewMinDb: minDb,
                  viewMaxDb: maxDb,
                  cursorNorm: widget.cursorMode ? _cursorNorm : null,
                  diffCurveAId: widget.diffCurveAId,
                  diffCurveBId: widget.diffCurveBId,
                  unreliableCurve: widget.unreliableCurve,
                ),
              ),
              if (_hasCustomZoom)
                Positioned(
                  right: 16,
                  bottom: 32,
                  child: Material(
                    color: widget.theme.surfaceElevated.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      onTap: _resetZoom,
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: widget.theme.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.zoom_out_map_rounded, size: 13, color: widget.theme.primary),
                            const SizedBox(width: 4),
                            Text(
                              tr('Reset zoom'),
                              style: TextStyle(
                                color: widget.theme.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.settings.legendPosition != LegendPosition.hidden) _buildLegend(size),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLegend(Size area) {
    final items = <(String, Color)>[];
    if (!widget.sweepOnlyMode && widget.showCurves) {
      if (widget.settings.showFastLine) {
        items.add((tr('Now'), widget.theme.fastLine));
      }
      if (widget.settings.showSlowLine) {
        items.add((tr('Average'), widget.theme.slowLine));
      }
      if (widget.settings.peakHoldMode != PeakHoldMode.off) {
        items.add((tr('Peaks'), widget.theme.peakLine));
      }
    }
    if (widget.settings.targetCurve != TargetCurveType.none) {
      items.add((tr('Target'), widget.theme.textMuted));
    }
    for (final c in widget.savedCurves) {
      if (widget.sweepOnlyMode && !c.isResponse) continue;
      if (c.visible && items.length < 7) {
        items.add((c.name, c.color));
      }
    }
    if (widget.diffCurveAId != null && widget.diffCurveBId != null) {
      items.add((tr('Difference'), const Color(0xFFF43F5E)));
    }
    if (widget.unreliableCurve != null && _hasShading(widget.unreliableCurve!)) {
      items.add((tr('Uncertain'), widget.theme.warning));
    }
    if (items.isEmpty) return const SizedBox.shrink();

    final pos = widget.settings.legendPosition;
    final top = pos == LegendPosition.topLeft || pos == LegendPosition.topRight;
    final left = pos == LegendPosition.topLeft || pos == LegendPosition.bottomLeft;

    final saved = widget.settings.legendX == null || widget.settings.legendY == null
        ? null
        : Offset(widget.settings.legendX!, widget.settings.legendY!);
    final spot = _legendDrag ?? saved;
    final corner = Offset(left ? 0 : 1, top ? 0 : 1);

    return CustomSingleChildLayout(
      delegate: _LegendLayout(spot, corner),
      child: RawGestureDetector(
        key: _legendKey,
        gestures: {
          _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(
            _EagerPan.new,
            (pan) => pan
              ..onStart = (_) {
                final legend = _legendKey.currentContext!.findRenderObject()! as RenderBox;
                final plot = context.findRenderObject()! as RenderBox;
                final at = plot.globalToLocal(legend.localToGlobal(Offset.zero));
                _legendRoom = Size(
                  math.max(1, plot.size.width - legend.size.width),
                  math.max(1, plot.size.height - legend.size.height),
                );
                setState(
                  () => _legendDrag = Offset(at.dx / _legendRoom.width, at.dy / _legendRoom.height),
                );
              }
              ..onUpdate = (d) {
                setState(() {
                  _legendDrag = Offset(
                    (_legendDrag!.dx + d.delta.dx / _legendRoom.width).clamp(0.0, 1.0),
                    (_legendDrag!.dy + d.delta.dy / _legendRoom.height).clamp(0.0, 1.0),
                  );
                });
              }
              ..onEnd = (_) {
                widget.onLegendMoved?.call(_legendDrag!);
                _legendDrag = null;
              },
          ),
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: math.max(20, area.height * 0.7)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: widget.theme.surface.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: widget.theme.border.withValues(alpha: 0.8)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (label, color) in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 2.5,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: area.width * 0.42),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.theme.textSecondary,
                                fontSize: 11.8 * widget.settings.labelScale.clamp(0.85, 1.25),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Takes the touch at once, so dragging the labels never scrolls the page.
class _EagerPan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Puts the labels at [spot], as a fraction of the free space, or in a corner
/// clear of the axis numbers.
class _LegendLayout extends SingleChildLayoutDelegate {
  _LegendLayout(this.spot, this.corner);
  final Offset? spot;
  final Offset corner;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final free = Offset(size.width - child.width, size.height - child.height);
    final at = spot;
    if (at != null) return Offset(at.dx * free.dx, at.dy * free.dy);
    return Offset(corner.dx == 0 ? 48 : free.dx - 16, corner.dy == 0 ? 16 : free.dy - 32);
  }

  @override
  bool shouldRelayout(_LegendLayout old) => old.spot != spot || old.corner != corner;
}

bool _hasShading(MeasurementCurve c) {
  for (int i = 0; i < c.frequencies.length; i++) {
    if (!c.isReliableAt(i)) return true;
  }
  return false;
}

class _RtaPainter extends CustomPainter {
  _RtaPainter({
    required this.theme,
    required this.settings,
    required this.fastDb,
    required this.slowDb,
    required this.peakHoldDb,
    required this.sampleRate,
    required this.dominantPeak,
    required this.topPeaks,
    required this.savedCurves,
    required this.showCurves,
    required this.sweepOnlyMode,
    required this.viewMinFreq,
    required this.viewMaxFreq,
    required this.viewMinDb,
    required this.viewMaxDb,
    required this.cursorNorm,
    required this.diffCurveAId,
    required this.diffCurveBId,
    required this.unreliableCurve,
  });

  final StudioThemePreset theme;
  final AppSettings settings;
  final Float64List fastDb;
  final Float64List slowDb;
  final Float64List peakHoldDb;
  final int sampleRate;
  final PeakInfo dominantPeak;
  final List<PeakInfo> topPeaks;
  final List<MeasurementCurve> savedCurves;
  final bool showCurves;
  final bool sweepOnlyMode;
  final double viewMinFreq;
  final double viewMaxFreq;
  final double viewMinDb;
  final double viewMaxDb;
  final Offset? cursorNorm;
  final String? diffCurveAId;
  final String? diffCurveBId;
  final MeasurementCurve? unreliableCurve;

  bool get _isLog => settings.frequencyScale == FrequencyScale.logarithmic;

  double _freqToX(double freq, Rect plot) {
    if (_isLog) {
      final minL = DspEngine.log10(viewMinFreq);
      final maxL = DspEngine.log10(viewMaxFreq);
      return plot.left +
          ((DspEngine.log10(freq.clamp(1, 30000)) - minL) / (maxL - minL)) * plot.width;
    }
    return plot.left + ((freq - viewMinFreq) / (viewMaxFreq - viewMinFreq)) * plot.width;
  }

  double _xToFreq(double normX) {
    if (_isLog) {
      final minL = DspEngine.log10(viewMinFreq);
      final maxL = DspEngine.log10(viewMaxFreq);
      return math.pow(10.0, minL + normX * (maxL - minL)).toDouble();
    }
    return viewMinFreq + normX * (viewMaxFreq - viewMinFreq);
  }

  double _dbToY(double db, Rect plot) {
    final t = (db - viewMinDb) / math.max(1.0, viewMaxDb - viewMinDb);
    return plot.bottom - t * plot.height;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final leftPad = 38.0 * settings.labelScale.clamp(0.85, 1.3);
    final bottomPad = 24.0 * settings.labelScale.clamp(0.85, 1.3);
    final plot = Rect.fromLTRB(
      leftPad,
      10,
      math.max(leftPad + 40, size.width - 10),
      math.max(30, size.height - bottomPad),
    );

    // Background fill
    canvas.drawRect(Offset.zero & size, Paint()..color = theme.plotBackground);

    _drawGrid(canvas, plot);

    canvas.save();
    canvas.clipRect(plot);

    // Hum marker guides (50/60 Hz fundamentals & harmonics)
    if (settings.showHumMarkers) {
      final humPaint = Paint()
        ..color = theme.warning.withValues(alpha: 0.28)
        ..strokeWidth = 1.0;
      for (final f in [50.0, 60.0, 100.0, 120.0, 180.0]) {
        if (f >= viewMinFreq && f <= viewMaxFreq) {
          final x = _freqToX(f, plot);
          canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), humPaint);
        }
      }
    }

    // Axial Room Mode standing-wave overlay (from Acoustics Lab dimensions)
    if (settings.showRoomModeOverlay) {
      final modes = AcousticsLab.computeRoomModes(
        lengthM: settings.roomLengthM,
        widthM: settings.roomWidthM,
        heightM: settings.roomHeightM,
        maxFreqHz: 260,
      ).where((m) => m.type == RoomModeType.axial);
      final modePaint = Paint()
        ..color = theme.danger.withValues(alpha: 0.42)
        ..strokeWidth = 1.0;
      final mStyle = AppThemes.monoStyle.copyWith(
        color: theme.danger.withValues(alpha: 0.85),
        fontSize: 11,
        fontWeight: FontWeight.w700,
      );
      for (final m in modes) {
        if (m.frequencyHz < viewMinFreq || m.frequencyHz > viewMaxFreq) continue;
        final x = _freqToX(m.frequencyHz, plot);
        canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), modePaint);
        final tp = TextPainter(
          text: TextSpan(text: '${m.frequencyHz.round()}', style: mStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 2, plot.bottom - tp.height - 2));
      }
    }

    if (unreliableCurve != null) _shadeUnreliable(canvas, plot, unreliableCurve!);

    // Target curve overlay
    if (settings.targetCurve != TargetCurveType.none) {
      _drawTargetCurve(canvas, plot);
    }

    // Saved measurement overlays
    for (final curve in savedCurves) {
      if (!curve.visible) continue;
      // Snapshots hold absolute levels, so they do not fit the sweep scale.
      if (sweepOnlyMode && !curve.isResponse) continue;
      _drawSavedCurve(canvas, plot, curve);
    }

    // Difference curve (A - B)
    if (diffCurveAId != null && diffCurveBId != null) {
      MeasurementCurve? a;
      MeasurementCurve? b;
      for (final c in savedCurves) {
        if (c.id == diffCurveAId) a = c;
        if (c.id == diffCurveBId) b = c;
      }
      if (a != null && b != null) {
        _drawDiffCurve(canvas, plot, a, b);
      }
    }

    // Live RTA curves & 1/3-octave bars
    if (!sweepOnlyMode && showCurves && fastDb.length > 2) {
      final style = settings.rtaDisplayStyle;
      final drawBars = style == RtaDisplayStyle.bars || style == RtaDisplayStyle.both;
      final drawLines = style == RtaDisplayStyle.line || style == RtaDisplayStyle.both;

      if (drawBars) {
        _drawThirdOctaveBars(canvas, plot);
      }

      if (settings.peakHoldMode != PeakHoldMode.off && drawLines) {
        _drawSpectrumCurve(
          canvas,
          plot,
          peakHoldDb,
          Paint()
            ..color = theme.peakLine.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..strokeJoin = StrokeJoin.round,
          fill: false,
        );
      }

      if (settings.showSlowLine && drawLines) {
        _drawSpectrumCurve(
          canvas,
          plot,
          slowDb,
          Paint()
            ..color = theme.slowLine.withValues(alpha: 0.92)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..strokeJoin = StrokeJoin.round,
          fill: false,
        );
      }

      if (settings.showFastLine && drawLines) {
        _drawSpectrumCurve(
          canvas,
          plot,
          fastDb,
          Paint()
            ..color = theme.fastLine
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0
            ..strokeJoin = StrokeJoin.round,
          fill: settings.showFill && !drawBars,
        );
      }

      // Harmonic dot markers
      if (settings.showHarmonics) {
        for (int i = 0; i < topPeaks.length; i++) {
          final p = topPeaks[i];
          if (p.frequency < viewMinFreq || p.frequency > viewMaxFreq) continue;
          if (p.magnitudeDb < viewMinDb) continue;
          final x = _freqToX(p.frequency, plot);
          final y = _dbToY(p.magnitudeDb, plot).clamp(plot.top, plot.bottom);
          final isDom = i == 0;
          canvas.drawCircle(
            Offset(x, y),
            isDom ? 4.5 : 3.0,
            Paint()..color = isDom ? theme.secondary : theme.primary,
          );
          if (isDom) {
            _drawPeakTag(canvas, plot, Offset(x, y), p);
          }
        }
      }
    }

    // Cursor crosshair inspection
    if (cursorNorm != null) {
      _drawCursor(canvas, plot, cursorNorm!);
    }

    canvas.restore();

    // Crisp outer frame
    canvas.drawRect(
      plot,
      Paint()
        ..color = theme.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  void _drawGrid(Canvas canvas, Rect plot) {
    final majorPaint = Paint()
      ..color = theme.gridMajor
      ..strokeWidth = 0.8;
    final minorPaint = Paint()
      ..color = theme.gridMinor
      ..strokeWidth = 0.55;

    final labelFontSize = 11.0 * settings.labelScale.clamp(0.85, 1.3);
    final labelStyle = AppThemes.monoStyle.copyWith(
      color: theme.textMuted,
      fontSize: labelFontSize,
      fontWeight: FontWeight.w500,
    );

    // Horizontal dB lines
    final dbRange = viewMaxDb - viewMinDb;
    final dbStep = dbRange > 90 ? 20.0 : (dbRange > 45 ? 10.0 : (dbRange > 22 ? 5.0 : 3.0));
    final firstDb = (viewMinDb / dbStep).ceil() * dbStep;

    if (settings.showSubgrid) {
      final subStep = dbStep / 2.0;
      for (double db = (viewMinDb / subStep).ceil() * subStep; db <= viewMaxDb; db += subStep) {
        final y = _dbToY(db, plot);
        canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), minorPaint);
      }
    }

    double labelTop = double.infinity;
    for (double db = firstDb; db <= viewMaxDb + 0.01; db += dbStep) {
      final y = _dbToY(db, plot);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), majorPaint);
      final tp = TextPainter(
        text: TextSpan(text: '${db.round()}', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      if (labelTop - y < tp.height) continue;
      labelTop = y;
      tp.paint(canvas, Offset(plot.left - tp.width - 5, y - tp.height / 2));
    }

    // Vertical frequency lines
    if (_isLog) {
      const majorFreqs = [20, 30, 50, 100, 200, 300, 500, 1000, 2000, 3000, 5000, 10000, 20000];
      if (settings.showSubgrid) {
        for (int decade = 10; decade <= 10000; decade *= 10) {
          for (int m = 2; m <= 9; m++) {
            final f = (decade * m).toDouble();
            if (f < viewMinFreq || f > viewMaxFreq) continue;
            final x = _freqToX(f, plot);
            canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), minorPaint);
          }
        }
      }
      double labelEnd = -100;
      final lastWidth = viewMaxFreq >= 20000 ? labelStyle.fontSize! * 1.8 : 0;
      for (final fi in majorFreqs) {
        final f = fi.toDouble();
        if (f < viewMinFreq || f > viewMaxFreq) continue;
        final x = _freqToX(f, plot);
        canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), majorPaint);
        final text = fi >= 1000 ? '${fi ~/ 1000}k' : '$fi';
        final tp = TextPainter(
          text: TextSpan(text: text, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final tx = (x - tp.width / 2).clamp(plot.left, plot.right - tp.width);
        // The end labels matter most, so others give way to them.
        if (fi != 20000 && tx + tp.width > plot.right - lastWidth - 6) continue;
        if (tx < labelEnd + 5) continue;
        labelEnd = tx + tp.width;
        tp.paint(canvas, Offset(tx, plot.bottom + 5));
      }
    } else {
      final fRange = viewMaxFreq - viewMinFreq;
      final fStep = fRange > 10000
          ? 2000.0
          : (fRange > 4000 ? 1000.0 : (fRange > 1500 ? 500.0 : 200.0));
      for (double f = (viewMinFreq / fStep).ceil() * fStep; f <= viewMaxFreq; f += fStep) {
        final x = _freqToX(f, plot);
        canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), majorPaint);
        final text = f >= 1000
            ? '${(f / 1000).toStringAsFixed(f % 1000 == 0 ? 0 : 1)}k'
            : '${f.round()}';
        final tp = TextPainter(
          text: TextSpan(text: text, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final tx = (x - tp.width / 2).clamp(plot.left, plot.right - tp.width);
        tp.paint(canvas, Offset(tx, plot.bottom + 5));
      }
    }
  }

  void _drawThirdOctaveBars(Canvas canvas, Rect plot) {
    final fftSize = (fastDb.length - 1) * 2;
    final liveBands = DspEngine.computeThirdOctaveBands(fastDb, sampleRate, fftSize);
    final peakBands = settings.peakHoldMode != PeakHoldMode.off
        ? DspEngine.computeThirdOctaveBands(peakHoldDb, sampleRate, fftSize)
        : null;
    final centers = DspEngine.thirdOctaveCenters;
    final edgeRatio = math.pow(2.0, 1.0 / 6.0).toDouble();

    final barGrad = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: [
        theme.primary.withValues(alpha: 0.16),
        theme.primary.withValues(alpha: 0.58),
        theme.secondary.withValues(alpha: 0.85),
      ],
      stops: const [0.0, 0.72, 1.0],
    ).createShader(plot);
    final barPaint = Paint()..shader = barGrad;
    final peakCapPaint = Paint()
      ..color = theme.peakLine
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < centers.length; i++) {
      final fc = centers[i];
      if (fc < viewMinFreq * 0.8 || fc > viewMaxFreq * 1.2) continue;
      final xLo = _freqToX(fc / edgeRatio, plot);
      final xHi = _freqToX(fc * edgeRatio, plot);
      final gap = math.max(1.2, (xHi - xLo) * 0.12);
      final left = xLo + gap;
      final right = xHi - gap;
      if (right <= left) continue;

      final y = _dbToY(liveBands[i], plot).clamp(plot.top, plot.bottom);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTRB(left, y, right, plot.bottom),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );
      canvas.drawRRect(rect, barPaint);

      if (peakBands != null) {
        final py = _dbToY(peakBands[i], plot).clamp(plot.top + 1, plot.bottom);
        canvas.drawLine(Offset(left, py), Offset(right, py), peakCapPaint);
      }
    }
  }

  /// Renders spectrum reaching cleanly to the exact left & right edges of the plot.
  void _drawSpectrumCurve(
    Canvas canvas,
    Rect plot,
    Float64List bins,
    Paint strokePaint, {
    required bool fill,
  }) {
    final steps = math.max(180, plot.width.round());
    final fftSize = (bins.length - 1) * 2;
    final binHz = sampleRate / fftSize;
    final path = Path();
    Path? fillPath;
    if (fill) fillPath = Path();

    for (int i = 0; i <= steps; i++) {
      final nx = i / steps;
      final freq = _xToFreq(nx);
      final exactBin = (freq / binHz).clamp(1.0, bins.length - 2.0);
      final b0 = exactBin.floor();
      final frac = exactBin - b0;
      final db = bins[b0] * (1.0 - frac) + bins[b0 + 1] * frac;
      final x = plot.left + nx * plot.width;
      final y = _dbToY(db, plot).clamp(plot.top - 4.0, plot.bottom + 2.0);

      if (i == 0) {
        path.moveTo(x, y);
        fillPath?.moveTo(x, plot.bottom);
        fillPath?.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath?.lineTo(x, y);
      }
    }

    if (fillPath != null) {
      fillPath
        ..lineTo(plot.right, plot.bottom)
        ..close();
      final grad = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          theme.fastLine.withValues(alpha: 0.28),
          theme.fastLine.withValues(alpha: 0.08),
          theme.fastLine.withValues(alpha: 0.01),
        ],
      ).createShader(plot);
      canvas.drawPath(fillPath, Paint()..shader = grad);
    }

    canvas.drawPath(path, strokePaint);
  }

  void _drawSavedCurve(Canvas canvas, Rect plot, MeasurementCurve curve) {
    if (curve.frequencies.length < 2) return;
    final path = Path();
    bool started = false;
    final dbOffset = sweepOnlyMode || !curve.isResponse ? 0.0 : -12.0;
    for (int i = 0; i < curve.frequencies.length; i++) {
      final f = curve.frequencies[i];
      if (f < viewMinFreq * 0.95 || f > viewMaxFreq * 1.05) continue;
      final x = _freqToX(f, plot);
      final y = _dbToY(curve.magnitudesDb[i] + dbOffset, plot).clamp(plot.top - 4, plot.bottom + 4);
      if (!started) {
        path.moveTo(x, y);
        started = true;
      } else {
        path.lineTo(x, y);
      }
    }
    if (!started) return;
    canvas.drawPath(
      path,
      Paint()
        ..color = curve.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = sweepOnlyMode ? 2.2 : 1.75
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawDiffCurve(Canvas canvas, Rect plot, MeasurementCurve a, MeasurementCurve b) {
    final steps = 160;
    final path = Path();
    final refDb = sweepOnlyMode ? 0.0 : (viewMinDb + viewMaxDb) * 0.5;
    for (int i = 0; i <= steps; i++) {
      final nx = i / steps;
      final f = _xToFreq(nx);
      final va = _sampleCurve(a, f);
      final vb = _sampleCurve(b, f);
      final diff = (va - vb) + refDb;
      final x = plot.left + nx * plot.width;
      final y = _dbToY(diff, plot).clamp(plot.top, plot.bottom);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFF43F5E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9,
    );
  }

  double _sampleCurve(MeasurementCurve c, double f) {
    final freqs = c.frequencies;
    if (f <= freqs.first) return c.magnitudesDb.first;
    if (f >= freqs.last) return c.magnitudesDb.last;
    int lo = 0;
    int hi = freqs.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (freqs[mid] <= f) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final t = (f - freqs[lo]) / math.max(1e-6, freqs[hi] - freqs[lo]);
    return c.magnitudesDb[lo] + (c.magnitudesDb[hi] - c.magnitudesDb[lo]) * t;
  }

  void _shadeUnreliable(Canvas canvas, Rect plot, MeasurementCurve c) {
    final fill = Paint()..color = theme.warning.withValues(alpha: 0.13);
    final line = Paint()
      ..color = theme.warning.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    int i = 0;
    while (i < c.frequencies.length) {
      if (c.isReliableAt(i)) {
        i++;
        continue;
      }
      final from = i;
      while (i < c.frequencies.length && !c.isReliableAt(i)) {
        i++;
      }
      final area = Rect.fromLTRB(
        _freqToX(c.frequencies[from], plot),
        plot.top,
        _freqToX(c.frequencies[math.min(i, c.frequencies.length - 1)], plot),
        plot.bottom,
      ).intersect(plot);
      if (area.width <= 0) continue;
      canvas.drawRect(area, fill);
      // Stripes, so the shading does not depend on colour alone.
      canvas.save();
      canvas.clipRect(area);
      for (double x = area.left - area.height; x < area.right; x += 14) {
        canvas.drawLine(Offset(x, area.bottom), Offset(x + area.height, area.top), line);
      }
      canvas.restore();
    }
  }

  void _drawTargetCurve(Canvas canvas, Rect plot) {
    final path = Path();
    final refDb = sweepOnlyMode ? 0.0 : (viewMinDb + viewMaxDb) * 0.55;
    for (int i = 0; i <= 120; i++) {
      final nx = i / 120;
      final f = _xToFreq(nx);
      final db = refDb + DspEngine.targetCurveDb(f, settings.targetCurve);
      final x = plot.left + nx * plot.width;
      final y = _dbToY(db, plot);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final dashPaint = Paint()
      ..color = theme.textMuted.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), dashPaint);
        d += 11;
      }
    }
  }

  void _drawPeakTag(Canvas canvas, Rect plot, Offset pt, PeakInfo peak) {
    final label = '${peak.formattedFreq}  ${peak.noteLabel}';
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: AppThemes.monoStyle.copyWith(
          color: theme.isDark ? const Color(0xFF0A0D12) : Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rectW = tp.width + 10;
    final rectH = tp.height + 5;
    double bx = pt.dx - rectW / 2;
    double by = pt.dy - rectH - 9;
    bx = bx.clamp(plot.left + 4, plot.right - rectW - 4);
    if (by < plot.top + 4) by = pt.dy + 9;

    final rr = RRect.fromRectAndRadius(
      Rect.fromLTWH(bx, by, rectW, rectH),
      const Radius.circular(6),
    );
    canvas.drawRRect(rr, Paint()..color = theme.secondary);
    tp.paint(canvas, Offset(bx + 5, by + 2.5));
  }

  void _drawCursor(Canvas canvas, Rect plot, Offset norm) {
    final x = plot.left + norm.dx * plot.width;
    final y = plot.top + norm.dy * plot.height;
    final freq = _xToFreq(norm.dx);
    final noteInfo = DspEngine.peakInfoFromFrequency(freq, 0);

    // Sample live curve or primary saved curve at cursor frequency
    double measuredDb = viewMinDb + (1.0 - norm.dy) * (viewMaxDb - viewMinDb);
    if (!sweepOnlyMode && fastDb.length > 2) {
      final fftSize = (fastDb.length - 1) * 2;
      final exactBin = (freq / (sampleRate / fftSize)).clamp(1.0, fastDb.length - 2.0);
      final b0 = exactBin.floor();
      final frac = exactBin - b0;
      measuredDb = fastDb[b0] * (1.0 - frac) + fastDb[b0 + 1] * frac;
    }

    final guidePaint = Paint()
      ..color = theme.textPrimary.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), guidePaint);
    canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), guidePaint);

    final snapY = _dbToY(measuredDb, plot).clamp(plot.top, plot.bottom);
    canvas.drawCircle(Offset(x, snapY), 5, Paint()..color = theme.primary);
    canvas.drawCircle(Offset(x, snapY), 2.5, Paint()..color = theme.plotBackground);

    final freqStr = freq >= 1000
        ? '${(freq / 1000).toStringAsFixed(2)} kHz'
        : '${freq.toStringAsFixed(1)} Hz';
    final text = '$freqStr (${noteInfo.noteLabel})  •  ${measuredDb.toStringAsFixed(1)} dB';
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: AppThemes.monoStyle.copyWith(
          color: theme.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final bw = tp.width + 14;
    final bh = tp.height + 8;
    double bx = x + 10;
    if (bx + bw > plot.right - 4) bx = x - bw - 10;
    double by = plot.top + 8;

    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(8));
    canvas.drawRRect(rr, Paint()..color = theme.surfaceElevated.withValues(alpha: 0.95));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = theme.primary.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    tp.paint(canvas, Offset(bx + 7, by + 4));
  }

  @override
  bool shouldRepaint(covariant _RtaPainter oldDelegate) => true;
}
