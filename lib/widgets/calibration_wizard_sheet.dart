import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

/// Interactive 2-step SPL microphone calibration wizard.
class CalibrationWizardSheet extends StatelessWidget {
  const CalibrationWizardSheet({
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
        final offset = engine.settings.splCalibrationOffset;
        final curSpl = engine.splSlow.clamp(0.0, 140.0);

        void setOffset(double v) {
          engine.updateSettings(
            engine.settings.copyWith(splCalibrationOffset: v.clamp(60.0, 125.0)),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: theme.border, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(Icons.track_changes_rounded, color: theme.primary, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'Mic Calibration Wizard',
                      style: TextStyle(color: theme.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Place your phone next to a reference SPL meter (or 94 dB calibrator) and adjust the offset until both readouts match.',
                  style: TextStyle(color: theme.textSecondary, fontSize: 12.2, height: 1.38),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: theme.border),
                  ),
                  child: Column(
                    children: [
                      Text('LIVE CALIBRATED SLOW READING', style: TextStyle(color: theme.textMuted, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                      const SizedBox(height: 4),
                      Text(
                        '${curSpl.toStringAsFixed(1)} dB',
                        style: AppThemes.monoStyle.copyWith(color: theme.primary, fontSize: 38, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Offset: +${offset.toStringAsFixed(1)} dB  (Raw: ${engine.slowLevelDb.toStringAsFixed(1)} dBFS)',
                        style: AppThemes.monoStyle.copyWith(color: theme.textSecondary, fontSize: 11.2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OutlinedButton(onPressed: () => setOffset(offset - 1.0), child: const Text('-1.0')),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: () => setOffset(offset - 0.2), child: const Text('-0.2')),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: () => setOffset(offset + 0.2), child: const Text('+0.2')),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: () => setOffset(offset + 1.0), child: const Text('+1.0')),
                  ],
                ),
                Slider(value: offset, min: 60, max: 125, onChanged: setOffset),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => setOffset(94.0),
                      child: const Text('Reset Default (+94 dB)'),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('Save Calibration'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
