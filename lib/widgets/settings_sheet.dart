import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/l10n/app_strings.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/services/android_hardware_service.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';
import 'package:spectral_scan_pro/widgets/calibration_wizard_sheet.dart';

class SettingsSheet extends StatelessWidget {
  const SettingsSheet({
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
        final s = engine.settings;
        void update(AppSettings next) => engine.updateSettings(next);

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.86,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
              child: Column(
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
                      Icon(Icons.tune_rounded, color: theme.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppStrings(s.languageCode).get('settings_title'),
                          style: TextStyle(
                            color: theme.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => CalibrationWizardSheet(
                              engine: engine,
                              theme: theme,
                            ),
                          );
                        },
                        icon: const Icon(Icons.track_changes_rounded, size: 15),
                        label: const Text('Cal Wizard', style: TextStyle(fontSize: 11)),
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 10-language global selector
                  _dropdownRow<String>(
                    label: AppStrings(s.languageCode).get('language'),
                    value: s.languageCode,
                    items: AppStrings.supported.map((l) => l.code).toList(),
                    format: (code) {
                      final lang = AppStrings.supported.firstWhere(
                        (l) => l.code == code,
                        orElse: () => AppStrings.supported.first,
                      );
                      return '${lang.nativeName} (${lang.code.toUpperCase()})';
                    },
                    onChanged: (code) => update(s.copyWith(languageCode: code)),
                  ),
                  const SizedBox(height: 12),

                  // Theme picker
                  _section('COLOR THEME (NO HARSH PURPLE DEFAULT)'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in AppThemes.presets)
                        InkWell(
                          onTap: () => update(s.copyWith(themeId: preset.id)),
                          borderRadius: BorderRadius.circular(12),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: preset.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: s.themeId == preset.id ? preset.primary : theme.border,
                                width: s.themeId == preset.id ? 1.8 : 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: preset.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  preset.name,
                                  style: TextStyle(
                                    color: preset.textPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Spectrogram colormap
                  _section('SPECTROGRAM COLORMAP'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cm in SpectrogramColormap.all)
                        InkWell(
                          onTap: () => update(s.copyWith(colormapId: cm.id)),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: theme.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: s.colormapId == cm.id ? theme.primary : theme.border,
                                width: s.colormapId == cm.id ? 1.6 : 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 24,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    gradient: LinearGradient(colors: cm.stops),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  cm.name,
                                  style: TextStyle(color: theme.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Input & Demo Signal
                  _section('AUDIO INPUT SOURCE'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Demo Signal Mode', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      engine.micActive
                          ? 'Live microphone active (48 kHz raw, AGC/AEC/NS disabled)'
                          : (engine.statusMessage ?? 'Simulated audio for testing & preview'),
                      style: TextStyle(color: theme.textSecondary, fontSize: 11.5),
                    ),
                    value: s.useDemoMode,
                    onChanged: (v) => update(s.copyWith(useDemoMode: v)),
                  ),
                  if (engine.isDemoActive)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in DemoPreset.values)
                          ChoiceChip(
                            label: Text(p.label, style: const TextStyle(fontSize: 11)),
                            selected: s.demoPreset == p,
                            onSelected: (_) => engine.setDemoPreset(p),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-Release Mic in Background', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'Frees microphone when switching apps (fixes Android background lock)',
                      style: TextStyle(color: theme.textSecondary, fontSize: 11.2),
                    ),
                    value: s.autoReleaseMicInBackground,
                    onChanged: (v) => update(s.copyWith(autoReleaseMicInBackground: v)),
                  ),
                  FutureBuilder<List<AudioInputDeviceInfo>>(
                    future: AndroidHardwareService.getInputDevices(),
                    builder: (_, snap) {
                      final devs = snap.data ?? const [];
                      if (devs.isEmpty) return const SizedBox.shrink();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: theme.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DETECTED INPUT DEVICES (ANDROID)',
                              style: TextStyle(color: theme.textMuted, fontSize: 9.2, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 6),
                            for (final d in devs)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Icon(
                                      d.isUsb ? Icons.usb_rounded : Icons.mic_rounded,
                                      size: 14,
                                      color: d.isUsb ? theme.success : theme.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${d.name} · ${d.type}',
                                        style: TextStyle(color: theme.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      '${d.maxSampleRate ~/ 1000}k',
                                      style: AppThemes.monoStyle.copyWith(color: theme.textMuted, fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // FFT Engine
                  _section('FFT & SMOOTHING ENGINE'),
                  _dropdownRow<int>(
                    label: 'FFT Block Size',
                    value: s.fftSize,
                    items: const [1024, 2048, 4096, 8192, 16384],
                    format: (v) => '$v  (${(AudioEngine.sampleRate / v).toStringAsFixed(1)} Hz/bin)',
                    onChanged: (v) => update(s.copyWith(fftSize: v)),
                  ),
                  _dropdownRow<WindowType>(
                    label: 'Window Function',
                    value: s.windowType,
                    items: WindowType.values,
                    format: (v) => v.label,
                    onChanged: (v) => update(s.copyWith(windowType: v)),
                  ),
                  _dropdownRow<OctaveSmoothing>(
                    label: 'Octave Smoothing',
                    value: s.octaveSmoothing,
                    items: OctaveSmoothing.values,
                    format: (v) => v.label,
                    onChanged: (v) => update(s.copyWith(octaveSmoothing: v)),
                  ),
                  _dropdownRow<FrequencyWeighting>(
                    label: 'Weighting Filter',
                    value: s.weighting,
                    items: FrequencyWeighting.values,
                    format: (v) => v.label,
                    onChanged: (v) => update(s.copyWith(weighting: v)),
                  ),
                  _dropdownRow<PeakHoldMode>(
                    label: 'Peak Hold Mode',
                    value: s.peakHoldMode,
                    items: PeakHoldMode.values,
                    format: (v) => v.label,
                    onChanged: (v) => update(s.copyWith(peakHoldMode: v)),
                  ),
                  _sliderRow(
                    'Fast Smoothing',
                    '${(s.fastSmoothing * 100).round()}%',
                    s.fastSmoothing,
                    0.0,
                    0.92,
                    (v) => update(s.copyWith(fastSmoothing: v)),
                  ),
                  _sliderRow(
                    'Average (Slow) Smoothing',
                    '${(s.slowSmoothing * 100).round()}%',
                    s.slowSmoothing,
                    0.4,
                    0.98,
                    (v) => update(s.copyWith(slowSmoothing: v)),
                  ),
                  _sliderRow(
                    'SPL Calibration Offset',
                    '+${s.splCalibrationOffset.toStringAsFixed(1)} dB',
                    s.splCalibrationOffset,
                    60.0,
                    125.0,
                    (v) => update(s.copyWith(splCalibrationOffset: v)),
                  ),
                  const SizedBox(height: 12),

                  // Display & Grid
                  _section('DISPLAY & PLOT LAYOUT'),
                  _dropdownRow<FrequencyScale>(
                    label: 'RTA Frequency Axis',
                    value: s.frequencyScale,
                    items: FrequencyScale.values,
                    format: (v) => v.label,
                    onChanged: (v) => update(s.copyWith(frequencyScale: v)),
                  ),
                  _dropdownRow<LegendPosition>(
                    label: 'Legend Position',
                    value: s.legendPosition,
                    items: LegendPosition.values,
                    format: (v) => v.label,
                    onChanged: (v) => update(s.copyWith(legendPosition: v)),
                  ),
                  _sliderRow(
                    'Plot Label Size',
                    '${(s.labelScale * 100).round()}%',
                    s.labelScale,
                    0.85,
                    1.3,
                    (v) => update(s.copyWith(labelScale: v)),
                  ),
                  _sliderRow(
                    'Min Floor dBFS',
                    '${s.minDb.round()} dB',
                    s.minDb,
                    -160.0,
                    -60.0,
                    (v) => update(s.copyWith(minDb: v)),
                  ),
                  _sliderRow(
                    'Max Ceiling dBFS',
                    '${s.maxDb.round()} dB',
                    s.maxDb,
                    -30.0,
                    12.0,
                    (v) => update(s.copyWith(maxDb: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Linear Spectrogram Grid', style: TextStyle(fontSize: 13)),
                    value: s.spectrogramLinear,
                    onChanged: (v) => update(s.copyWith(spectrogramLinear: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show Subgrid Lines', style: TextStyle(fontSize: 13)),
                    value: s.showSubgrid,
                    onChanged: (v) => update(s.copyWith(showSubgrid: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show 50/60 Hz Hum Markers', style: TextStyle(fontSize: 13)),
                    value: s.showHumMarkers,
                    onChanged: (v) => update(s.copyWith(showHumMarkers: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show Peak & Harmonic Dots', style: TextStyle(fontSize: 13)),
                    value: s.showHarmonics,
                    onChanged: (v) => update(s.copyWith(showHarmonics: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show Spectrum Fill Gradient', style: TextStyle(fontSize: 13)),
                    value: s.showFill,
                    onChanged: (v) => update(s.copyWith(showFill: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto dB Range (Waterfall)', style: TextStyle(fontSize: 13)),
                    value: s.spectrogramAutoDb,
                    onChanged: (v) => update(s.copyWith(spectrogramAutoDb: v)),
                  ),
                  if (!s.spectrogramAutoDb) ...[
                    _sliderRow(
                      'Waterfall Floor dB',
                      '${s.spectrogramFloorDb.round()} dB',
                      s.spectrogramFloorDb,
                      -150.0,
                      -40.0,
                      (v) => update(s.copyWith(spectrogramFloorDb: v)),
                    ),
                    _sliderRow(
                      'Waterfall Ceiling dB',
                      '${s.spectrogramCeilDb.round()} dB',
                      s.spectrogramCeilDb,
                      -40.0,
                      0.0,
                      (v) => update(s.copyWith(spectrogramCeilDb: v)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: theme.textMuted,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
        ),
      ),
    );
  }

  Widget _dropdownRow<T>({
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) format,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: theme.textPrimary, fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: theme.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isDense: true,
                style: AppThemes.monoStyle.copyWith(
                  color: theme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                dropdownColor: theme.surfaceElevated,
                items: [
                  for (final item in items)
                    DropdownMenuItem<T>(
                      value: item,
                      child: Text(format(item)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    String valueLabel,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: TextStyle(color: theme.textPrimary, fontSize: 12.8)),
            const Spacer(),
            Text(
              valueLabel,
              style: AppThemes.monoStyle.copyWith(
                color: theme.primary,
                fontSize: 11.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
      ],
    );
  }
}
