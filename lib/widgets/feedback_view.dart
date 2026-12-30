import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/feedback_finder.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

/// Names the tone that rings when a microphone feeds back, and the equalizer
/// slider that stops it.
class FeedbackView extends StatefulWidget {
  const FeedbackView({super.key, required this.engine, required this.theme});

  final AudioEngine engine;
  final StudioThemePreset theme;

  @override
  State<FeedbackView> createState() => _FeedbackViewState();
}

class _FeedbackViewState extends State<FeedbackView> {
  static const _step = Duration(milliseconds: 60);
  final _finder = FeedbackFinder();
  final _clock = Stopwatch()..start();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_step, (_) {
      if (!mounted) return;
      final dt = _clock.elapsedMicroseconds / 1e6;
      _clock.reset();
      if (widget.engine.isPaused) return;
      setState(() => _finder.add(widget.engine.liveSpectrum, AudioEngine.sampleRate, dt));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String _hz(double f) => f >= 1000
      ? '${(f / 1000).toStringAsFixed(f % 1000 == 0 ? 0 : 2)} kHz'
      : '${f % 1 == 0 ? f.round() : f.toStringAsFixed(1)} Hz';

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final tones = _finder.tones;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          tr(
            'Turn the stage microphone up slowly until it starts to ring. The ringing tone appears here with the equalizer band to lower.',
          ),
          style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 14),
        if (tones.isEmpty)
          AppCard(
            theme: t,
            child: Row(
              children: [
                Icon(Icons.hearing_rounded, color: t.primary, size: 28),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    tr('Listening. No ringing tone yet.'),
                    style: TextStyle(color: t.textPrimary, fontSize: 17),
                  ),
                ),
              ],
            ),
          ),
        for (final tone in tones)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              theme: t,
              accent: tone.ringing ? t.danger : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    child: Text(
                      _hz(tone.hz),
                      style: AppThemes.monoStyle.copyWith(
                        color: tone.ringing ? t.danger : t.textPrimary,
                        fontSize: 48,
                        height: 1.05,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('Lower the {band} band on your equalizer', {'band': _hz(tone.band)}),
                    style: TextStyle(color: t.textPrimary, fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
        if (tones.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(_finder.clear), child: Text(tr('Clear'))),
          ),
        const SizedBox(height: 8),
        Text(
          tr('Whistles and test tones can look like feedback.'),
          style: TextStyle(color: t.textSecondary, fontSize: 14),
        ),
      ],
    );
  }
}
