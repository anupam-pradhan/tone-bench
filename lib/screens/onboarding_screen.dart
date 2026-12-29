import 'package:flutter/material.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';
import 'package:tonebench/widgets/motion.dart';

/// Explains the app and why it needs the microphone, before Android asks.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.theme, required this.onGetStarted});

  final StudioThemePreset theme;
  final VoidCallback onGetStarted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _started = false;

  void _start() {
    if (_started) return;
    setState(() => _started = true);
    widget.onGetStarted();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Scaffold(
      backgroundColor: t.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 36, 24, 12),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: BrandMark(theme: t, size: 68),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        tr('See what you hear'),
                        style: TextStyle(
                          color: t.textPrimary,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('ToneBench turns your phone into a set of sound measuring tools.'),
                        style: TextStyle(color: t.textSecondary, fontSize: 16, height: 1.4),
                      ),
                      const SizedBox(height: 28),
                      Appear(
                        order: 2,
                        rise: 18,
                        child: _row(
                          t,
                          Icons.graphic_eq_rounded,
                          tr('Look at sound live'),
                          tr('Find hums, tones and noise on a moving chart.'),
                        ),
                      ),
                      Appear(
                        order: 4,
                        rise: 18,
                        child: _row(
                          t,
                          Icons.speaker_rounded,
                          tr('Test speakers and rooms'),
                          tr('Play a sweep and see where the bass is too strong or weak.'),
                        ),
                      ),
                      Appear(
                        order: 6,
                        rise: 18,
                        child: _row(
                          t,
                          Icons.speed_rounded,
                          tr('Check levels and tuning'),
                          tr('Measure loudness, tune an instrument, or play test tones.'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Appear(
                        order: 8,
                        rise: 18,
                        child: AppCard(
                          theme: t,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.mic_rounded, color: t.primary, size: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  tr(
                                    'Android will ask to use the microphone. Sound is measured on this phone and is never uploaded.',
                                  ),
                                  style: TextStyle(color: t.textPrimary, fontSize: 14, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      onPressed: _started ? null : _start,
                      child: Text(
                        tr('Start'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(StudioThemePreset t, IconData icon, String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 26, color: t.primary),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: t.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(text, style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.35)),
            ],
          ),
        ),
      ],
    ),
  );
}
