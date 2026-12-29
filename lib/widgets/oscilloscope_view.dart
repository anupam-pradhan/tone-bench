import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class OscilloscopeView extends StatefulWidget {
  const OscilloscopeView({
    super.key,
    required this.theme,
    required this.waveform,
    required this.sampleRate,
    required this.dominantFreqHz,
    required this.rmsDbfs,
    required this.crestFactorDb,
  });

  final StudioThemePreset theme;
  final Float64List waveform;
  final int sampleRate;
  final double dominantFreqHz;
  final double rmsDbfs;
  final double crestFactorDb;

  @override
  State<OscilloscopeView> createState() => _OscilloscopeViewState();
}

class _OscilloscopeViewState extends State<OscilloscopeView> {
  double _windowMs = 20.0; // 5, 10, 20, 40 ms
  double _gain = 2.0; // 1x, 2x, 4x, 8x
  bool _triggerEnabled = true;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final peakAmp = _computePeak(widget.waveform);

    return Column(
      children: [
        // Top live oscilloscope readout strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: Row(
            children: [
              _stat('FREQ', widget.dominantFreqHz >= 20 ? '${widget.dominantFreqHz.toStringAsFixed(1)} Hz' : '--', t.primary, t),
              _stat('Vpp / FS', (peakAmp * 2.0).toStringAsFixed(3), t.secondary, t),
              _stat('RMS', '${widget.rmsDbfs.toStringAsFixed(1)} dB', t.slowLine, t),
              _stat('CREST', '${widget.crestFactorDb.toStringAsFixed(1)} dB', t.textPrimary, t),
            ],
          ),
        ),
        // Scope canvas
        Expanded(
          child: CustomPaint(
            size: Size.infinite,
            painter: _ScopePainter(
              theme: t,
              waveform: widget.waveform,
              sampleRate: widget.sampleRate,
              windowMs: _windowMs,
              gain: _gain,
              triggerEnabled: _triggerEnabled,
            ),
          ),
        ),
        // Scope controls bar (timebase, gain, rising-edge trigger)
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(top: BorderSide(color: t.border)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(
                  'TIME:',
                  style: TextStyle(color: t.textMuted, fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 5),
                for (final ms in [5.0, 10.0, 20.0, 40.0]) ...[
                  _pill(
                    '${ms.round()}ms',
                    selected: _windowMs == ms,
                    t: t,
                    onTap: () => setState(() => _windowMs = ms),
                  ),
                  const SizedBox(width: 4),
                ],
                const SizedBox(width: 8),
                Text(
                  'GAIN:',
                  style: TextStyle(color: t.textMuted, fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 5),
                for (final g in [1.0, 2.0, 4.0, 8.0]) ...[
                  _pill(
                    '${g.round()}x',
                    selected: _gain == g,
                    t: t,
                    onTap: () => setState(() => _gain = g),
                  ),
                  const SizedBox(width: 4),
                ],
                const SizedBox(width: 8),
                _pill(
                  _triggerEnabled ? 'TRIG: RISE' : 'TRIG: FREE',
                  selected: _triggerEnabled,
                  t: t,
                  onTap: () => setState(() => _triggerEnabled = !_triggerEnabled),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  double _computePeak(Float64List wave) {
    double m = 0;
    for (int i = 0; i < wave.length; i++) {
      final a = wave[i].abs();
      if (a > m) m = a;
    }
    return m;
  }

  Widget _stat(String label, String val, Color color, StudioThemePreset t) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: t.textMuted,
              fontSize: 8.8,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          Text(
            val,
            style: AppThemes.monoStyle.copyWith(
              color: color,
              fontSize: 11.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, {required bool selected, required StudioThemePreset t, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? t.primary.withValues(alpha: 0.16) : t.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? t.primary : t.border),
        ),
        child: Text(
          label,
          style: AppThemes.monoStyle.copyWith(
            color: selected ? t.primary : t.textSecondary,
            fontSize: 10.2,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ScopePainter extends CustomPainter {
  _ScopePainter({
    required this.theme,
    required this.waveform,
    required this.sampleRate,
    required this.windowMs,
    required this.gain,
    required this.triggerEnabled,
  });

  final StudioThemePreset theme;
  final Float64List waveform;
  final int sampleRate;
  final double windowMs;
  final double gain;
  final bool triggerEnabled;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(34, 10, math.max(80, size.width - 10), math.max(40, size.height - 22));
    canvas.drawRect(Offset.zero & size, Paint()..color = theme.plotBackground);

    final gridMajor = Paint()
      ..color = theme.gridMajor
      ..strokeWidth = 0.7;
    final gridMinor = Paint()
      ..color = theme.gridMinor
      ..strokeWidth = 0.5;
    final labelStyle = AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 9.0);

    // 8 horizontal divisions (time) and 6 vertical divisions (amplitude)
    for (int i = 0; i <= 8; i++) {
      final x = plot.left + (i / 8.0) * plot.width;
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), i % 2 == 0 ? gridMajor : gridMinor);
      if (i % 2 == 0) {
        final ms = (i / 8.0) * windowMs;
        final tp = TextPainter(
          text: TextSpan(text: '${ms.toStringAsFixed(0)}ms', style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final tx = (x - tp.width / 2).clamp(plot.left, plot.right - tp.width);
        tp.paint(canvas, Offset(tx, plot.bottom + 4));
      }
    }
    for (int j = 0; j <= 4; j++) {
      final y = plot.top + (j / 4.0) * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), j == 2 ? (Paint()..color = theme.border..strokeWidth = 1.1) : gridMajor);
      final amp = (1.0 - j / 2.0) / gain;
      final tp = TextPainter(
        text: TextSpan(text: amp.toStringAsFixed(2), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plot.left - tp.width - 4, y - tp.height / 2));
    }

    if (waveform.length < 32) return;

    final samplesToShow = ((windowMs / 1000.0) * sampleRate).round().clamp(64, waveform.length);
    int startIdx = 0;
    if (triggerEnabled && waveform.length > samplesToShow + 16) {
      final searchEnd = waveform.length - samplesToShow;
      for (int i = 1; i < searchEnd; i++) {
        if (waveform[i - 1] <= 0.0 && waveform[i] > 0.0 && waveform[i] - waveform[i - 1] > 0.002) {
          startIdx = i;
          break;
        }
      }
    }

    canvas.save();
    canvas.clipRect(plot);

    final path = Path();
    final step = math.max(1, samplesToShow ~/ math.max(200, plot.width.round()));
    int idx = 0;
    for (int i = 0; i < samplesToShow; i += step) {
      final s = waveform[(startIdx + i).clamp(0, waveform.length - 1)] * gain;
      final x = plot.left + (i / math.max(1, samplesToShow - 1)) * plot.width;
      final y = (plot.center.dy - s * plot.height * 0.48).clamp(plot.top, plot.bottom);
      if (idx == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      idx++;
    }

    // Phosphor glow under-trace
    canvas.drawPath(
      path,
      Paint()
        ..color = theme.primary.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = theme.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.restore();
    canvas.drawRect(
      plot,
      Paint()
        ..color = theme.border
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ScopePainter oldDelegate) => true;
}
