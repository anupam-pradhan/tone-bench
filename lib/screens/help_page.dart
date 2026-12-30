import 'package:material_ui/material_ui.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

class HelpPage extends StatelessWidget {
  const HelpPage({super.key, required this.theme});
  final StudioThemePreset theme;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final topics = [
      (
        Icons.graphic_eq_rounded,
        tr('Sound'),
        tr(
          'Low tones are on the left and high tones on the right. The bright line reacts quickly, the blue line shows the average, and the orange line keeps the peaks. Pinch to zoom, and double-tap to zoom back out.',
        ),
      ),
      (
        Icons.water_rounded,
        tr('Waterfall'),
        tr(
          'Shows how sound changes over time. A steady hum appears as a straight line across the picture.',
        ),
      ),
      (
        Icons.speaker_rounded,
        tr('Room'),
        tr(
          'Play a sweep to see which tones your room makes louder or quieter. Echoes shows how quickly sound dies away. Repeat a sweep before trusting small differences.',
        ),
      ),
      (
        Icons.speed_rounded,
        tr('Meter'),
        tr(
          'Shows loudness and the strongest note. A phone is not a certified sound level meter. Adjust it against a real meter for closer readings.',
        ),
      ),
      (
        Icons.volume_up_rounded,
        tr('Generator'),
        tr('Plays tones and noise. Start at a low volume, especially with headphones.'),
      ),
      (
        Icons.handyman_rounded,
        tr('Tools'),
        tr('Work out room resonances, check distortion, log noise over time, and more.'),
      ),
      (
        Icons.mic_external_on_rounded,
        tr('Better accuracy'),
        tr(
          'Phone microphones are weak in deep bass. For speaker work, connect a USB measurement microphone and add its correction file in Settings.',
        ),
      ),
    ];
    return AppPage(
      theme: t,
      title: tr('How to use ToneBench'),
      child: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: topics.length,
        separatorBuilder: (_, _) => const SizedBox(height: 20),
        itemBuilder: (_, i) {
          final (icon, title, text) = topics[i];
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: t.primary, size: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      text,
                      style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
