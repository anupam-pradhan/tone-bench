import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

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
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TileGrid(
            children: [
              ValueTile(
                theme: t,
                label: tr('Main tone'),
                value: widget.dominantFreqHz >= 20
                    ? '${widget.dominantFreqHz.toStringAsFixed(1)} Hz'
                    : '–',
              ),
              ValueTile(
                theme: t,
                label: tr('Peak'),
                value: '${(peakAmp * 100).round()}%',
                color: peakAmp > 0.98 ? t.danger : null,
                help: tr(
                  'How close the wave gets to the loudest the microphone can record. At 100% the sound is distorted.',
                ),
              ),
              ValueTile(
                theme: t,
                label: tr('Punch'),
                value: '${widget.crestFactorDb.toStringAsFixed(1)} dB',
                help: tr(
                  'Crest factor. A pure tone is about 3 dB. Music and speech are higher because they have short peaks.',
                ),
              ),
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
        Container(
          width: double.infinity,
          color: t.surface,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final ms in [5.0, 10.0, 20.0, 40.0])
                  _choice(
                    '${ms.round()} ms',
                    _windowMs == ms,
                    () => setState(() => _windowMs = ms),
                  ),
                const SizedBox(width: 10),
                for (final g in [1.0, 2.0, 4.0, 8.0])
                  _choice('×${g.round()}', _gain == g, () => setState(() => _gain = g)),
                const SizedBox(width: 10),
                AppChip(
                  theme: t,
                  icon: Icons.lock_clock_outlined,
                  label: tr('Hold wave still'),
                  selected: _triggerEnabled,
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

  Widget _choice(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: AppChip(
      theme: widget.theme,
      label: label,
      selected: selected,
      exclusive: true,
      onTap: onTap,
    ),
  );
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
    final plot = Rect.fromLTRB(
      34,
      10,
      math.max(80, size.width - 10),
      math.max(40, size.height - 22),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = theme.plotBackground);

    final gridMajor = Paint()
      ..color = theme.gridMajor
      ..strokeWidth = 0.7;
    final gridMinor = Paint()
      ..color = theme.gridMinor
      ..strokeWidth = 0.5;
    final labelStyle = AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 11);

    // 8 horizontal divisions (time) and 6 vertical divisions (amplitude)
    for (int i = 0; i <= 8; i++) {
      final x = plot.left + (i / 8.0) * plot.width;
      canvas.drawLine(
        Offset(x, plot.top),
        Offset(x, plot.bottom),
        i % 2 == 0 ? gridMajor : gridMinor,
      );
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
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        j == 2
            ? (Paint()
                ..color = theme.border
                ..strokeWidth = 1.1)
            : gridMajor,
      );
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
