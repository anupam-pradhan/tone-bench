import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/room_panel.dart' show channelLabel;
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

String sourceLabel(GeneratorSourceType s) => switch (s) {
  GeneratorSourceType.sineTone => tr('Sine'),
  GeneratorSourceType.squareTone => tr('Square'),
  GeneratorSourceType.triangleTone => tr('Triangle'),
  GeneratorSourceType.sawtoothTone => tr('Sawtooth'),
  GeneratorSourceType.pinkNoise => tr('Pink noise'),
  GeneratorSourceType.whiteNoise => tr('White noise'),
  GeneratorSourceType.brownNoise => tr('Brown noise'),
  GeneratorSourceType.notchedNoise => tr('Notched noise'),
  GeneratorSourceType.polarityPulse => tr('Polarity click'),
};

String _sourceHelp(GeneratorSourceType s) => switch (s) {
  GeneratorSourceType.sineTone => tr('One pure tone. Good for finding rattles and hums.'),
  GeneratorSourceType.squareTone ||
  GeneratorSourceType.triangleTone ||
  GeneratorSourceType.sawtoothTone => tr(
    'A tone with overtones, so it sounds brighter than a sine.',
  ),
  GeneratorSourceType.pinkNoise => tr(
    'Equal energy in every octave. The usual choice for checking speakers.',
  ),
  GeneratorSourceType.whiteNoise => tr('Equal energy at every frequency. Sounds like hiss.'),
  GeneratorSourceType.brownNoise => tr('Deep, soft noise with little treble.'),
  GeneratorSourceType.notchedNoise => tr(
    'Noise with a gap around the chosen tone. For listening only. It is not a medical treatment.',
  ),
  GeneratorSourceType.polarityPulse => tr(
    'Two clicks a second. The scope should jump up first if the speaker is wired correctly.',
  ),
};

class GeneratorPanel extends StatelessWidget {
  const GeneratorPanel({super.key, required this.engine, required this.theme});

  final AudioEngine engine;
  final StudioThemePreset theme;

  static const _tones = [
    GeneratorSourceType.sineTone,
    GeneratorSourceType.squareTone,
    GeneratorSourceType.triangleTone,
    GeneratorSourceType.sawtoothTone,
  ];
  static const _noises = [
    GeneratorSourceType.pinkNoise,
    GeneratorSourceType.whiteNoise,
    GeneratorSourceType.brownNoise,
    GeneratorSourceType.notchedNoise,
    GeneratorSourceType.polarityPulse,
  ];

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final src = engine.generatorSource;
    final freq = engine.generatorFreqHz;
    final hasPitch = !src.isNoise && src != GeneratorSourceType.polarityPulse;
    final playing = engine.generatorPlaying;
    final loud = engine.generatorGain > 0.6;
    final heard = engine.dominantPeak.frequency;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              SectionTitle(tr('Tones'), theme: t),
              ChoiceRow<GeneratorSourceType>(
                theme: t,
                values: _tones,
                selected: src,
                label: sourceLabel,
                onChanged: (v) => engine.setGeneratorConfig(source: v),
              ),
              SectionTitle(tr('Noise and checks'), theme: t),
              ChoiceRow<GeneratorSourceType>(
                theme: t,
                values: _noises,
                selected: src,
                label: sourceLabel,
                onChanged: (v) => engine.setGeneratorConfig(source: v),
              ),
              const SizedBox(height: 8),
              Text(
                _sourceHelp(src),
                style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
              ),
              if (hasPitch) ...[
                SectionTitle(tr('Frequency'), theme: t),
                Row(
                  children: [
                    IconButton.filledTonal(
                      tooltip: tr('Lower by 1 Hz'),
                      onPressed: () => engine.setGeneratorConfig(frequencyHz: freq - 1),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          FittedBox(
                            child: Text(
                              freq >= 1000
                                  ? '${(freq / 1000).toStringAsFixed(3)} kHz'
                                  : '${freq.toStringAsFixed(1)} Hz',
                              style: AppThemes.monoStyle.copyWith(
                                color: t.textPrimary,
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            DspEngine.peakInfoFromFrequency(freq, 0).noteLabel,
                            style: TextStyle(color: t.textSecondary, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: tr('Raise by 1 Hz'),
                      onPressed: () => engine.setGeneratorConfig(frequencyHz: freq + 1),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                Slider(
                  value: DspEngine.log10(freq.clamp(20.0, 20000.0)),
                  min: DspEngine.log10(20),
                  max: DspEngine.log10(20000),
                  semanticFormatterCallback: (v) => '${math.pow(10, v).round()} Hz',
                  onChanged: (v) =>
                      engine.setGeneratorConfig(frequencyHz: math.pow(10.0, v).toDouble()),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final hz in [50.0, 60.0, 100.0, 440.0, 1000.0, 4000.0, 10000.0])
                      AppChip(
                        theme: t,
                        label: hz >= 1000 ? '${(hz / 1000).round()} kHz' : '${hz.round()} Hz',
                        selected: (freq - hz).abs() < 0.05,
                        onTap: () => engine.setGeneratorConfig(frequencyHz: hz),
                      ),
                    if (!engine.isDemoActive && !playing && heard >= 20)
                      AppChip(
                        theme: t,
                        icon: Icons.hearing_rounded,
                        label: tr('Match what I hear'),
                        onTap: () => engine.setGeneratorConfig(frequencyHz: heard),
                      ),
                  ],
                ),
              ],
              SectionTitle(tr('Speaker'), theme: t),
              ChoiceRow<OutputChannel>(
                theme: t,
                values: OutputChannel.values,
                selected: engine.generatorChannel,
                label: channelLabel,
                fill: true,
                onChanged: (v) => engine.setGeneratorConfig(channel: v),
              ),
              SectionTitle(tr('Volume'), theme: t),
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: engine.generatorGain,
                      max: 0.9,
                      activeColor: loud ? t.warning : t.primary,
                      onChanged: (v) => engine.setGeneratorConfig(gain: v),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      '${(engine.generatorGain / 0.9 * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: AppThemes.monoStyle.copyWith(
                        color: t.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                loud
                    ? tr('This is loud. Lower your phone volume first, especially with headphones.')
                    : tr(
                        'Start low, then turn it up. Loud tones can harm your hearing and speakers.',
                      ),
                style: TextStyle(
                  color: loud ? t.warning : t.textSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          color: t.surface,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: engine.sweepRunning ? null : engine.toggleGenerator,
              style: FilledButton.styleFrom(
                backgroundColor: playing ? t.secondary : t.primary,
                foregroundColor: onAccent(t),
              ),
              icon: Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
              label: Text(
                playing ? tr('Stop') : tr('Play'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
