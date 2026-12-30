import 'package:material_ui/material_ui.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/export_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

/// Controls for the clip that is on the charts in place of the microphone.
class ReplayBar extends StatelessWidget {
  const ReplayBar({super.key, required this.engine, required this.theme});

  final AudioEngine engine;
  final StudioThemePreset theme;

  static String _time(double sec) =>
      '${sec ~/ 60}:${(sec % 60).floor().toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final clip = engine.clip;
    if (clip == null) return const SizedBox.shrink();
    final position = clip.durationSec == 0
        ? 0.0
        : (engine.replayPositionSec / clip.durationSec).clamp(0.0, 1.0);
    return Container(
      color: t.surfaceElevated,
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: engine.isPaused ? tr('Play') : tr('Pause'),
                onPressed: engine.togglePause,
                icon: Icon(
                  engine.isPaused ? Icons.play_circle_rounded : Icons.pause_circle_rounded,
                  color: t.primary,
                  size: 30,
                ),
              ),
              Expanded(
                child: Text(
                  clip.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_time(engine.replayPositionSec)} / ${_time(clip.durationSec)}',
                style: AppThemes.monoStyle.copyWith(color: t.textSecondary, fontSize: 12),
              ),
              IconButton(
                tooltip: tr('Share sound (WAV)'),
                onPressed: () async {
                  final ok = await ExportService.shareBytes(
                    clip.toWav(),
                    'tonebench_recording.wav',
                    'audio/wav',
                  );
                  if (!ok && context.mounted) {
                    showMessage(context, tr('The file could not be shared. Please try again.'));
                  }
                },
                icon: Icon(Icons.ios_share_rounded, color: t.textSecondary, size: 20),
              ),
              IconButton(
                tooltip: tr('Back to live sound'),
                onPressed: engine.closeReplay,
                icon: Icon(Icons.close_rounded, color: t.textSecondary, size: 22),
              ),
            ],
          ),
          SizedBox(
            height: 30,
            child: Slider(
              value: position,
              semanticFormatterCallback: (_) => _time(engine.replayPositionSec),
              onChanged: engine.seekReplay,
            ),
          ),
        ],
      ),
    );
  }
}
