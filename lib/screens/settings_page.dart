import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/help_page.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/device_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

String weightingLabel(FrequencyWeighting w) => switch (w) {
  FrequencyWeighting.a => tr('A, like hearing'),
  FrequencyWeighting.c => tr('C, for loud sound'),
  FrequencyWeighting.z => tr('Z, no filter'),
};

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.engine, required this.billing});

  final AudioEngine engine;
  final BillingService billing;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([engine, billing]),
      builder: (context, _) {
        final s = engine.settings;
        final t = AppThemes.byId(s.themeId);
        void set(AppSettings next) => engine.updateSettings(next);

        return AppPage(
          theme: t,
          title: tr('Settings'),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              SectionTitle(tr('Microphone'), theme: t),
              _group(t, [
                _MicrophoneTile(engine: engine, theme: t),
                _switch(
                  tr('Raw microphone sound'),
                  tr(
                    'Asks Android not to change the level or remove noise. Turn it off only if your phone records badly with it.',
                  ),
                  s.rawMicrophone,
                  engine.setRawMicrophone,
                ),
                _CalibrationFileTile(engine: engine, theme: t),
                ListTile(
                  leading: Icon(Icons.speed_rounded, color: t.textSecondary),
                  title: Text(tr('Adjust loudness readings')),
                  subtitle: Text(tr('Match a sound level meter you trust')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openPage(context, SplCalibrationPage(engine: engine, theme: t)),
                ),
                _switch(
                  tr('Turn off microphone in background'),
                  null,
                  s.autoReleaseMicInBackground,
                  (v) => set(s.copyWith(autoReleaseMicInBackground: v)),
                ),
                _switch(
                  tr('Demo sound'),
                  tr('Try the app without a microphone. Readings are not real.'),
                  s.useDemoMode,
                  (v) => set(s.copyWith(useDemoMode: v)),
                ),
                if (s.useDemoMode)
                  _pick<DemoPreset>(
                    context,
                    t,
                    tr('Demo sound type'),
                    DemoPreset.values,
                    s.demoPreset,
                    demoLabel,
                    engine.setDemoPreset,
                  ),
              ]),
              SectionTitle(tr('Appearance'), theme: t),
              _group(t, [
                _pick<AppLanguage>(
                  context,
                  t,
                  tr('Language'),
                  AppLanguage.supported,
                  AppLanguage.supported.firstWhere(
                    (l) => l.code == s.languageCode,
                    orElse: () => AppLanguage.supported.first,
                  ),
                  (l) => l.nativeName,
                  (l) => set(s.copyWith(languageCode: l.code)),
                ),
                _pick<StudioThemePreset>(
                  context,
                  t,
                  tr('Colour theme'),
                  AppThemes.presets,
                  t,
                  (p) => switch (p.id) {
                    'paper' => tr('Light'),
                    'phosphor' => tr('Green screen'),
                    'night' => tr('Red for dark rooms'),
                    _ => tr('Dark'),
                  },
                  (p) => set(s.copyWith(themeId: p.id)),
                  leading: (p) => _swatch([p.background, p.background, p.primary, p.primary]),
                ),
                _pick<SpectrogramColormap>(
                  context,
                  t,
                  tr('Waterfall colours'),
                  SpectrogramColormap.all,
                  SpectrogramColormap.byId(s.colormapId),
                  (c) => c.name,
                  (c) => set(s.copyWith(colormapId: c.id)),
                  leading: (c) => _swatch(c.stops),
                ),
                _slider(
                  t,
                  tr('Chart text size'),
                  '${(s.labelScale * 100).round()}%',
                  s.labelScale,
                  0.85,
                  1.3,
                  (v) => set(s.copyWith(labelScale: v)),
                ),
                _switch(
                  tr('Turn the display upside down'),
                  tr('Point the microphone at the sound and still read the screen'),
                  s.upsideDown,
                  (v) => set(s.copyWith(upsideDown: v)),
                ),
                _switch(
                  tr('Keep screen on'),
                  tr('While ToneBench is open'),
                  s.keepScreenOn,
                  (v) => set(s.copyWith(keepScreenOn: v)),
                ),
              ]),
              SectionTitle(tr('Spectrum'), theme: t),
              _group(t, [
                _pick<int>(
                  context,
                  t,
                  tr('Detail'),
                  const [1024, 2048, 4096, 8192, 16384],
                  s.fftSize,
                  (v) =>
                      tr('{hz} Hz steps', {'hz': (AudioEngine.sampleRate / v).toStringAsFixed(1)}),
                  (v) => set(s.copyWith(fftSize: v)),
                  help: tr('Smaller steps show more detail in the bass but react more slowly.'),
                ),
                _pick<OctaveSmoothing>(
                  context,
                  t,
                  tr('Smoothing'),
                  OctaveSmoothing.values,
                  s.octaveSmoothing,
                  (v) => v == OctaveSmoothing.off ? tr('Off') : tr('{n} octave', {'n': v.label}),
                  (v) => set(s.copyWith(octaveSmoothing: v)),
                ),
                _pick<FrequencyWeighting>(
                  context,
                  t,
                  tr('Weighting'),
                  FrequencyWeighting.values,
                  s.weighting,
                  weightingLabel,
                  (v) => set(s.copyWith(weighting: v)),
                  help: tr(
                    'Changes how much bass and treble count in the chart and the loudness reading.',
                  ),
                ),
                _pick<WindowType>(
                  context,
                  t,
                  tr('Window function'),
                  WindowType.values,
                  s.windowType,
                  (v) => v.label,
                  (v) => set(s.copyWith(windowType: v)),
                  help: tr(
                    'Hann suits most uses. Flat-Top reads the level of a single tone most accurately.',
                  ),
                ),
                _slider(
                  t,
                  tr('Fast line smoothing'),
                  '${(s.fastSmoothing * 100).round()}%',
                  s.fastSmoothing,
                  0,
                  0.92,
                  (v) => set(s.copyWith(fastSmoothing: v)),
                ),
                _slider(
                  t,
                  tr('Average line smoothing'),
                  '${(s.slowSmoothing * 100).round()}%',
                  s.slowSmoothing,
                  0.4,
                  0.98,
                  (v) => set(s.copyWith(slowSmoothing: v)),
                ),
              ]),
              SectionTitle(tr('Chart'), theme: t),
              _group(t, [
                _pick<FrequencyScale>(
                  context,
                  t,
                  tr('Frequency spacing'),
                  FrequencyScale.values,
                  s.frequencyScale,
                  (v) => v == FrequencyScale.logarithmic ? tr('By octave') : tr('Even Hz spacing'),
                  (v) => set(s.copyWith(frequencyScale: v)),
                ),
                _pick<LegendPosition>(
                  context,
                  t,
                  tr('Legend'),
                  LegendPosition.values,
                  s.legendPosition,
                  legendLabel,
                  (v) => set(s.withLegendCorner(v)),
                  help: tr('You can also drag the legend on the chart.'),
                ),
                _slider(
                  t,
                  tr('Lowest level'),
                  '${s.minDb.round()} dB',
                  s.minDb,
                  -160,
                  -60,
                  (v) => set(s.copyWith(minDb: v)),
                ),
                _slider(
                  t,
                  tr('Highest level'),
                  '${s.maxDb.round()} dB',
                  s.maxDb,
                  -30,
                  12,
                  (v) => set(s.copyWith(maxDb: v)),
                ),
                _switch(
                  tr('Mark the strongest tones'),
                  null,
                  s.showHarmonics,
                  (v) => set(s.copyWith(showHarmonics: v)),
                ),
                _switch(
                  tr('Mark mains hum (50 and 60 Hz)'),
                  null,
                  s.showHumMarkers,
                  (v) => set(s.copyWith(showHumMarkers: v)),
                ),
                _switch(
                  tr('Fill under the line'),
                  null,
                  s.showFill,
                  (v) => set(s.copyWith(showFill: v)),
                ),
                _switch(
                  tr('Extra grid lines'),
                  null,
                  s.showSubgrid,
                  (v) => set(s.copyWith(showSubgrid: v)),
                ),
                _switch(
                  tr('Automatic waterfall range'),
                  null,
                  s.spectrogramAutoDb,
                  (v) => set(s.copyWith(spectrogramAutoDb: v)),
                ),
                if (!s.spectrogramAutoDb) ...[
                  _slider(
                    t,
                    tr('Waterfall lowest level'),
                    '${s.spectrogramFloorDb.round()} dB',
                    s.spectrogramFloorDb,
                    -150,
                    -45,
                    (v) => set(s.copyWith(spectrogramFloorDb: v)),
                  ),
                  _slider(
                    t,
                    tr('Waterfall highest level'),
                    '${s.spectrogramCeilDb.round()} dB',
                    s.spectrogramCeilDb,
                    -40,
                    0,
                    (v) => set(s.copyWith(spectrogramCeilDb: v)),
                  ),
                ],
              ]),
              SectionTitle(tr('Help and privacy'), theme: t),
              _group(t, [
                ListTile(
                  leading: Icon(Icons.help_outline_rounded, color: t.textSecondary),
                  title: Text(tr('How to use ToneBench')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openPage(context, HelpPage(theme: t)),
                ),
                ListTile(
                  leading: Icon(Icons.shield_outlined, color: t.textSecondary),
                  title: Text(tr('Your privacy')),
                  subtitle: Text(
                    tr(
                      'Sound is measured on this phone and is never uploaded. There are no ads and no tracking.',
                    ),
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                  onTap: () => _openPrivacyPolicy(context),
                ),
                ListTile(
                  leading: Icon(Icons.description_outlined, color: t.textSecondary),
                  title: Text(tr('Open source licences')),
                  onTap: () => showLicensePage(context: context, applicationName: 'ToneBench'),
                ),
              ]),
            ],
          ),
        );
      },
    );
  }

  /// Without a browser the address itself is shown, so the policy is reachable.
  Future<void> _openPrivacyPolicy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await DeviceService.openPrivacyPolicy()) return;
    messenger.showSnackBar(const SnackBar(content: Text(DeviceService.privacyPolicyUrl)));
  }

  Widget _group(StudioThemePreset t, List<Widget> children) => AppCard(
    theme: t,
    padding: EdgeInsets.zero,
    child: ListTileTheme(
      data: ListTileThemeData(
        textColor: t.textPrimary,
        iconColor: t.textSecondary,
        titleTextStyle: TextStyle(fontFamily: 'Barlow', color: t.textPrimary, fontSize: 16),
        subtitleTextStyle: TextStyle(
          fontFamily: 'Barlow',
          color: t.textSecondary,
          fontSize: 14,
          height: 1.3,
        ),
      ),
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: t.border),
            children[i],
          ],
        ],
      ),
    ),
  );

  static Widget _swatch(List<Color> colors) => Container(
    width: 34,
    height: 16,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(2),
      gradient: LinearGradient(colors: colors),
    ),
  );

  Widget _switch(String title, String? subtitle, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        value: value,
        onChanged: onChanged,
      );

  Widget _slider(
    StudioThemePreset t,
    String title,
    String valueText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: TextStyle(color: t.textPrimary, fontSize: 15)),
            ),
            Text(valueText, style: AppThemes.monoStyle.copyWith(color: t.primary, fontSize: 14)),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          semanticFormatterCallback: (_) => '$title $valueText',
          onChanged: onChanged,
        ),
      ],
    ),
  );
}

String demoLabel(DemoPreset p) => switch (p) {
  DemoPreset.musicMix => tr('Music'),
  DemoPreset.pinkNoise => tr('Pink noise'),
  DemoPreset.vocalAcoustic => tr('Voice'),
  DemoPreset.hvacHum => tr('Mains hum'),
  DemoPreset.testTone1k => tr('1 kHz tone'),
  DemoPreset.sweepDemo => tr('Sweep'),
};

String legendLabel(LegendPosition p) => switch (p) {
  LegendPosition.topRight => tr('Top right'),
  LegendPosition.topLeft => tr('Top left'),
  LegendPosition.bottomRight => tr('Bottom right'),
  LegendPosition.bottomLeft => tr('Bottom left'),
  LegendPosition.hidden => tr('Hidden'),
};

/// A settings row that opens a list of choices.
Widget _pick<T>(
  BuildContext context,
  StudioThemePreset t,
  String title,
  List<T> values,
  T selected,
  String Function(T) label,
  ValueChanged<T> onChanged, {
  String? help,
  Widget Function(T)? leading,
}) => ListTile(
  title: Text(title),
  subtitle: Text(label(selected)),
  trailing: leading?.call(selected) ?? const Icon(Icons.unfold_more_rounded),
  onTap: () async {
    final choice = await chooseFrom<T>(
      context,
      t,
      title: title,
      values: values,
      selected: selected,
      label: label,
      help: help,
      leading: leading,
    );
    if (choice != null) onChanged(choice);
  },
);

Future<T?> chooseFrom<T>(
  BuildContext context,
  StudioThemePreset t, {
  required String title,
  required List<T> values,
  required T? selected,
  required String Function(T) label,
  String? help,
  Widget Function(T)? leading,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (ctx) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: t.textPrimary, fontSize: 18, fontWeight: FontWeight.w700),
                ),
                if (help != null) ...[
                  const SizedBox(height: 4),
                  Text(help, style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4)),
                ],
              ],
            ),
          ),
          for (final v in values)
            ListTile(
              leading: leading?.call(v),
              title: Text(
                label(v),
                style: TextStyle(
                  color: v == selected ? t.primary : t.textPrimary,
                  fontSize: 15,
                  fontWeight: v == selected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              selected: v == selected,
              trailing: v == selected ? Icon(Icons.check_rounded, color: t.primary) : null,
              onTap: () => Navigator.pop(ctx, v),
            ),
        ],
      ),
    ),
  ),
);

class _MicrophoneTile extends StatefulWidget {
  const _MicrophoneTile({required this.engine, required this.theme});
  final AudioEngine engine;
  final StudioThemePreset theme;

  @override
  State<_MicrophoneTile> createState() => _MicrophoneTileState();
}

class _MicrophoneTileState extends State<_MicrophoneTile> {
  static const _automatic = InputDevice(id: '', label: '');

  /// What Android is really recording from, which can differ from the choice.
  String? _active;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final active = await DeviceService.activeMicrophone();
    if (mounted) setState(() => _active = active);
  }

  String _label(InputDevice d) => d.id.isEmpty ? tr('Automatic') : d.label;

  Future<void> _choose() async {
    final engine = widget.engine;
    final devices = [_automatic, ...await engine.listInputDevices()];
    if (!mounted) return;
    final pick = await chooseFrom<InputDevice>(
      context,
      widget.theme,
      title: tr('Microphone'),
      values: devices,
      selected: devices.firstWhere(
        (d) => d.id == engine.settings.inputDeviceId,
        orElse: () => _automatic,
      ),
      label: _label,
      help: tr('Plug in a USB or wired microphone first if you want to use it.'),
    );
    if (pick == null) return;
    await engine.selectInputDevice(pick.id);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final chosen = widget.engine.settings.inputDeviceId;
    final active = _active;
    return ListTile(
      leading: Icon(Icons.mic_rounded, color: widget.theme.textSecondary),
      title: Text(tr('Microphone')),
      subtitle: Text(
        active == null
            ? (chosen.isEmpty ? tr('Automatic') : tr('Chosen by you'))
            : tr('In use now: {name}', {
                'name': active == 'builtin' ? tr('phone microphone') : active,
              }),
      ),
      trailing: const Icon(Icons.unfold_more_rounded),
      onTap: _choose,
    );
  }
}

class _CalibrationFileTile extends StatelessWidget {
  const _CalibrationFileTile({required this.engine, required this.theme});
  final AudioEngine engine;
  final StudioThemePreset theme;

  Future<void> _import(BuildContext context) async {
    CalibrationProfile? parsed;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'cal', 'csv'],
      );
      if (files.isEmpty) return;
      final bytes = await files.first.readAsBytes();
      parsed = DspEngine.parseCalibrationFile(
        files.first.name,
        utf8.decode(bytes, allowMalformed: true),
      );
    } catch (_) {
      parsed = null;
    }
    if (parsed != null) await engine.importCalibration(parsed);
    if (!context.mounted) return;
    showMessage(
      context,
      parsed == null
          ? tr('That file could not be read. Each line needs a frequency and a level.')
          : tr('Microphone correction is on.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cal = engine.calibration;
    return ListTile(
      leading: Icon(Icons.tune_rounded, color: theme.textSecondary),
      title: Text(tr('Microphone correction file')),
      subtitle: Text(
        cal?.name ?? tr('Add the .txt or .cal file that came with your measurement microphone'),
      ),
      trailing: cal == null
          ? const Icon(Icons.add_rounded)
          : IconButton(
              tooltip: tr('Remove'),
              onPressed: () => engine.importCalibration(null),
              icon: const Icon(Icons.close_rounded),
            ),
      onTap: () => _import(context),
    );
  }
}

/// Matches the loudness reading to a trusted meter.
class SplCalibrationPage extends StatelessWidget {
  const SplCalibrationPage({super.key, required this.engine, required this.theme});
  final AudioEngine engine;
  final StudioThemePreset theme;

  static const _defaultOffset = 94.0;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return AppPage(
      theme: t,
      title: tr('Adjust loudness readings'),
      child: ListenableBuilder(
        listenable: engine,
        builder: (context, _) {
          final offset = engine.settings.splCalibrationOffset;
          void set(double v) => engine.updateSettings(
            engine.settings.copyWith(splCalibrationOffset: v.clamp(60.0, 125.0)),
          );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                tr(
                  'Phones differ, so loudness is only an estimate until you do this. Play steady noise, hold a sound level meter next to the phone, and adjust until both show the same number.',
                ),
                style: TextStyle(color: t.textSecondary, fontSize: 15, height: 1.45),
              ),
              const SizedBox(height: 20),
              AppCard(
                theme: t,
                child: Column(
                  children: [
                    Text(
                      tr('Slow reading'),
                      style: TextStyle(color: t.textSecondary, fontSize: 14),
                    ),
                    FittedBox(
                      child: Text(
                        '${engine.splSlow.clamp(0, 140).toStringAsFixed(1)} dB',
                        style: AppThemes.monoStyle.copyWith(
                          color: t.primary,
                          fontSize: 48,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (engine.isDemoActive)
                      Text(
                        tr('Demo sound. Turn on the microphone first.'),
                        style: TextStyle(color: t.warning, fontSize: 14),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final (i, step) in [-1.0, -0.1, 0.1, 1.0].indexed) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () => set(offset + step),
                              child: Text('${step > 0 ? '+' : '−'}${step.abs()}'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Slider(value: offset, min: 60, max: 125, onChanged: set),
                    Text(
                      tr('Correction: {n} dB', {
                        'n':
                            '${offset >= _defaultOffset ? '+' : '−'}'
                            '${(offset - _defaultOffset).abs().toStringAsFixed(1)}',
                      }),
                      style: TextStyle(color: t.textSecondary, fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: () => set(_defaultOffset), child: Text(tr('Reset'))),
            ],
          );
        },
      ),
    );
  }
}
