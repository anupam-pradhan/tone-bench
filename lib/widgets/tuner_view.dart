import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/pitch_detector.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/motion.dart';
import 'package:tonebench/widgets/ui_kit.dart';

/// Tunes an instrument string by string, or shows any note.
class TunerView extends StatefulWidget {
  const TunerView({super.key, required this.engine, required this.theme});

  final AudioEngine engine;
  final StudioThemePreset theme;

  @override
  State<TunerView> createState() => _TunerViewState();
}

class _TunerViewState extends State<TunerView> {
  static const _step = Duration(milliseconds: 90);
  static const _holdSteps = 12;
  static const _median = 5;

  Instrument _instrument = Instrument.any;
  TuningString? _only;
  double _a4 = 440;
  Timer? _timer;
  List<double> _recent = const [];
  int _silent = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_step, (_) => _listen());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _listen() {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final hz = PitchDetector.detect(widget.engine.recentSamples(8192), AudioEngine.sampleRate);
    if (hz == null) {
      if (_recent.isEmpty) return;
      _silent++;
      // Keeps the last note on screen while a string fades out.
      if (_silent > _holdSteps) setState(() => _recent = const []);
      return;
    }
    _silent = 0;
    // A new note replaces the old one at once instead of sliding to it.
    final jumped = _recent.isNotEmpty && (hz / _recent.last - 1).abs() > 0.04;
    final kept = jumped ? const <double>[] : _recent;
    setState(() => _recent = [...kept.skip(math.max(0, kept.length - _median + 1)), hz]);
  }

  /// The middle of the last readings, so one wrong reading does not show.
  double? get _hz => _recent.isEmpty ? null : ([..._recent]..sort())[_recent.length ~/ 2];

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final hz = _hz;
    final reading = hz == null ? null : TuningReading.of(hz, _instrument, _a4, only: _only);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _dial(t, reading),
        if (_instrument.midi.isNotEmpty) ...[const SizedBox(height: 14), _strings(t, reading)],
        SectionTitle(tr('Instrument'), theme: t),
        ChoiceRow<Instrument>(
          theme: t,
          values: Instrument.values,
          selected: _instrument,
          label: (i) => tr(i.label),
          onChanged: (i) => setState(() {
            _instrument = i;
            _only = null;
          }),
        ),
        SectionTitle(tr('Concert pitch (A4)'), theme: t),
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: tr('Lower by 1 Hz'),
              onPressed: _a4 <= 415 ? null : () => setState(() => _a4 -= 1),
              icon: const Icon(Icons.remove_rounded),
            ),
            Expanded(
              child: Text(
                '${_a4.round()} Hz',
                textAlign: TextAlign.center,
                style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 24),
              ),
            ),
            IconButton.filledTonal(
              tooltip: tr('Raise by 1 Hz'),
              onPressed: _a4 >= 466 ? null : () => setState(() => _a4 += 1),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
      ],
    );
  }

  Widget _dial(StudioThemePreset t, TuningReading? r) {
    final good = r?.inTune ?? false;
    final status = r == null
        ? tr('Play one steady note')
        : good
        ? tr('In tune')
        : r.cents > 0
        ? tr('{n} cents sharp', {'n': r.cents.round()})
        : tr('{n} cents flat', {'n': -r.cents.round()});
    return AppCard(
      theme: t,
      accent: good ? t.success : null,
      child: Semantics(
        label: r == null ? status : '${r.target.name}. $status',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(
              r?.target.name ?? '–',
              style: AppThemes.monoStyle.copyWith(
                color: good ? t.success : t.textPrimary,
                fontSize: 96,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween(end: (r?.cents ?? 0).clamp(-50.0, 50.0)),
              duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 120),
              builder: (_, cents, _) => CustomPaint(
                size: const Size(double.infinity, 64),
                painter: _CentsPainter(theme: t, cents: r == null ? null : cents, good: good),
              ),
            ),
            const SizedBox(height: 10),
            Text(status, style: TextStyle(color: good ? t.success : t.textPrimary, fontSize: 18)),
            Text(
              r == null ? ' ' : '${r.hz.toStringAsFixed(1)} Hz',
              style: AppThemes.monoStyle.copyWith(color: t.textSecondary, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  Widget _strings(StudioThemePreset t, TuningReading? r) => Row(
    children: [
      for (final s in _instrument.strings)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: AppChip(
              theme: t,
              label: s.name,
              expand: true,
              selected: _only?.midi == s.midi || (_only == null && r?.target.midi == s.midi),
              onTap: () => setState(() => _only = _only?.midi == s.midi ? null : s),
            ),
          ),
        ),
    ],
  );
}

/// A ruler from 50 cents flat to 50 cents sharp with a needle.
class _CentsPainter extends CustomPainter {
  _CentsPainter({required this.theme, required this.cents, required this.good});

  final StudioThemePreset theme;
  final double? cents;
  final bool good;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double c) => 8 + (c + 50) / 100 * (size.width - 16);
    canvas.drawRRect(
      RRect.fromLTRBR(
        x(-TuningReading.inTuneCents),
        0,
        x(TuningReading.inTuneCents),
        size.height,
        const Radius.circular(6),
      ),
      Paint()..color = theme.success.withValues(alpha: 0.2),
    );
    for (int c = -50; c <= 50; c += 5) {
      final long = c % 25 == 0;
      canvas.drawLine(
        Offset(x(c.toDouble()), size.height),
        Offset(x(c.toDouble()), size.height - (long ? 26 : 14)),
        Paint()
          ..color = long ? theme.textSecondary : theme.textMuted
          ..strokeWidth = long ? 2 : 1
          ..strokeCap = StrokeCap.round,
      );
    }
    final at = cents;
    if (at == null) return;
    canvas.drawLine(
      Offset(x(at), 4),
      Offset(x(at), size.height),
      Paint()
        ..color = good ? theme.success : theme.primary
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_CentsPainter old) =>
      old.cents != cents || old.good != good || old.theme.id != theme.id;
}
