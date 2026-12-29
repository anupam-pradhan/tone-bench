import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class GeneratorSheet extends StatelessWidget {
  const GeneratorSheet({
    super.key,
    required this.engine,
    required this.theme,
  });

  final AudioEngine engine;
  final StudioThemePreset theme;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: engine,
      builder: (context, _) {
        final isPlaying = engine.generatorPlaying;
        final src = engine.generatorSource;
        final freq = engine.generatorFreqHz;
        final logVal = DspEngine.log10(freq.clamp(20.0, 20000.0));
        final peakFreq = engine.dominantPeak.frequency;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.graphic_eq_rounded, color: theme.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Signal & Masking Generator',
                              style: TextStyle(
                                color: theme.textPrimary,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Noise (tinnitus masking) • Precision tone waves • L/R routing',
                              style: TextStyle(
                                color: theme.textSecondary,
                                fontSize: 11.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: engine.toggleGenerator,
                        icon: Icon(
                          isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                          size: 18,
                        ),
                        label: Text(isPlaying ? 'Stop' : 'Play'),
                        style: FilledButton.styleFrom(
                          backgroundColor: isPlaying ? theme.danger : theme.primary,
                          foregroundColor: isPlaying ? Colors.white : (theme.isDark ? const Color(0xFF061014) : Colors.white),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // One-tap studio scenario presets
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (label, srcType, hz) in const [
                          ('Pink Cal', GeneratorSourceType.pinkNoise, 1000.0),
                          ('60Hz Hum', GeneratorSourceType.sineTone, 60.0),
                          ('440Hz A4', GeneratorSourceType.sineTone, 440.0),
                          ('1kHz Ref', GeneratorSourceType.sineTone, 1000.0),
                          ('Tinnitus 4k', GeneratorSourceType.notchedNoise, 4000.0),
                          ('Polarity', GeneratorSourceType.polarityPulse, 100.0),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              label: Text(label, style: const TextStyle(fontSize: 10.8, fontWeight: FontWeight.w600)),
                              backgroundColor: theme.surfaceElevated,
                              side: BorderSide(color: theme.border),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => engine.setGeneratorConfig(
                                source: srcType,
                                frequencyHz: hz,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Noise & Therapy section
                  Text(
                    'NOISE, TINNITUS THERAPY & DIAGNOSTICS',
                    style: TextStyle(
                      color: theme.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in [
                        GeneratorSourceType.pinkNoise,
                        GeneratorSourceType.whiteNoise,
                        GeneratorSourceType.brownNoise,
                        GeneratorSourceType.notchedNoise,
                        GeneratorSourceType.polarityPulse,
                      ])
                        _chip(
                          t.label,
                          selected: src == t,
                          onTap: () => engine.setGeneratorConfig(source: t),
                        ),
                    ],
                  ),
                  if (src == GeneratorSourceType.notchedNoise) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Band-stop RBJ notch filter removes a ½-octave band around the Hz below — ideal for tinnitus relief therapy.',
                      style: TextStyle(color: theme.secondary, fontSize: 10.8),
                    ),
                  ],
                  if (src == GeneratorSourceType.polarityPulse) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Asymmetric positive-first 2 Hz pulse for checking subwoofer & speaker wiring polarity.',
                      style: TextStyle(color: theme.secondary, fontSize: 10.8),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Tone section
                  Text(
                    'TONE WAVEFORM',
                    style: TextStyle(
                      color: theme.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in [
                        GeneratorSourceType.sineTone,
                        GeneratorSourceType.squareTone,
                        GeneratorSourceType.triangleTone,
                        GeneratorSourceType.sawtoothTone,
                      ])
                        _chip(
                          t.label,
                          selected: src == t,
                          onTap: () => engine.setGeneratorConfig(source: t),
                        ),
                    ],
                  ),

                  if (!src.isNoise && src != GeneratorSourceType.polarityPulse) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text(
                          freq >= 1000
                              ? '${(freq / 1000).toStringAsFixed(3)} kHz'
                              : '${freq.toStringAsFixed(1)} Hz',
                          style: AppThemes.monoStyle.copyWith(
                            color: theme.primary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          DspEngine.peakInfoFromFrequency(freq, 0).noteLabel,
                          style: AppThemes.monoStyle.copyWith(
                            color: theme.secondary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        if (peakFreq >= 20)
                          OutlinedButton.icon(
                            onPressed: () => engine.setGeneratorConfig(frequencyHz: peakFreq),
                            icon: const Icon(Icons.my_location_rounded, size: 13),
                            label: const Text('Match Peak'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: theme.secondary,
                              side: BorderSide(color: theme.secondary.withValues(alpha: 0.5)),
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => engine.setGeneratorConfig(frequencyHz: freq - 1),
                          icon: Icon(Icons.remove_circle_outline_rounded, color: theme.textSecondary, size: 20),
                        ),
                        Expanded(
                          child: Slider(
                            value: logVal.clamp(DspEngine.log10(20), DspEngine.log10(20000)),
                            min: DspEngine.log10(20),
                            max: DspEngine.log10(20000),
                            onChanged: (v) => engine.setGeneratorConfig(
                              frequencyHz: math.pow(10.0, v).toDouble(),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => engine.setGeneratorConfig(frequencyHz: freq + 1),
                          icon: Icon(Icons.add_circle_outline_rounded, color: theme.textSecondary, size: 20),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final presetHz in [60.0, 100.0, 250.0, 440.0, 1000.0, 4000.0, 8000.0])
                          ActionChip(
                            label: Text(
                              presetHz >= 1000
                                  ? '${(presetHz / 1000).round()}k'
                                  : '${presetHz.round()}',
                              style: AppThemes.monoStyle.copyWith(fontSize: 11),
                            ),
                            backgroundColor: theme.surfaceElevated,
                            side: BorderSide(color: theme.border),
                            onPressed: () => engine.setGeneratorConfig(frequencyHz: presetHz),
                          ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        'OUTPUT CHANNEL',
                        style: TextStyle(
                          color: theme.textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const Spacer(),
                      for (final ch in OutputChannel.values) ...[
                        const SizedBox(width: 6),
                        _chip(
                          ch.label,
                          selected: engine.generatorChannel == ch,
                          onTap: () => engine.setGeneratorConfig(channel: ch),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.volume_up_rounded, color: theme.textSecondary, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Slider(
                          value: engine.generatorGain,
                          min: 0.0,
                          max: 0.9,
                          onChanged: (v) => engine.setGeneratorConfig(gain: v),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${(engine.generatorGain * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: AppThemes.monoStyle.copyWith(
                            color: theme.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Safety limiter active (max -1 dBFS). Start at low volume when using headphones or external speakers.',
                    style: TextStyle(color: theme.textMuted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _chip(String label, {required bool selected, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? theme.primary.withValues(alpha: 0.16) : theme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? theme.primary : theme.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? theme.primary : theme.textSecondary,
            fontSize: 11.8,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
