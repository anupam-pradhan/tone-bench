import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/generator_panel.dart';
import 'package:tonebench/screens/measurements_page.dart';
import 'package:tonebench/screens/onboarding_screen.dart';
import 'package:tonebench/screens/pro_page.dart';
import 'package:tonebench/screens/room_panel.dart';
import 'package:tonebench/screens/settings_page.dart';
import 'package:tonebench/screens/tools_panel.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/export_service.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/device_service.dart';
import 'package:tonebench/services/review_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/meter_panel.dart';
import 'package:tonebench/widgets/oscilloscope_view.dart';
import 'package:tonebench/widgets/replay_bar.dart';
import 'package:tonebench/widgets/rta_plot.dart';
import 'package:tonebench/widgets/spectrogram_view.dart';
import 'package:tonebench/widgets/tool_view.dart';
import 'package:tonebench/widgets/ui_kit.dart';
import 'package:tonebench/widgets/motion.dart';

enum HomeTab {
  meter('Meter', Icons.speed_rounded),
  sound('Sound', Icons.graphic_eq_rounded),
  room('Room', Icons.speaker_rounded),
  generator('Generator', Icons.volume_up_rounded),
  tools('Tools', Icons.handyman_rounded);

  const HomeTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum SoundView {
  spectrum('Spectrum'),
  waterfall('Waterfall'),
  scope('Scope');

  const SoundView(this.label);
  final String label;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.engine,
    required this.billing,
    required this.sessionLogger,
  });

  final AudioEngine engine;
  final BillingService billing;
  final SessionLogger sessionLogger;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey _exportKey = GlobalKey();
  HomeTab _tab = HomeTab.meter;
  SoundView _view = SoundView.spectrum;
  bool _cursorMode = false;

  /// Hides the controls, so the chart fills the screen.
  bool _fullChart = false;

  late final _lifecycle = AppLifecycleListener(onResume: _openShortcut);

  @override
  void initState() {
    super.initState();
    _lifecycle;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openShortcut());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Opens what was picked by holding the app icon.
  Future<void> _openShortcut() async {
    final name = await DeviceService.takeShortcut();
    if (name == null || !mounted) return;
    if (!settings.hasSeenOnboarding) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (name) {
      case 'meter':
        setState(() => _tab = HomeTab.meter);
      case 'noise_log':
        await _tools(theme).open(context, LabTool.noiseLog);
      case 'tuner':
        await _tools(theme).open(context, LabTool.tuner);
    }
  }

  AudioEngine get engine => widget.engine;
  BillingService get billing => widget.billing;
  AppSettings get settings => engine.settings;
  StudioThemePreset get theme => AppThemes.byId(settings.themeId);

  void _setTab(HomeTab tab) {
    if (_tab == tab) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = tab);
  }

  void _openPro() => openPage(context, ProPage(billing: billing, engine: engine));

  void _openSettings() => openPage(context, SettingsPage(engine: engine, billing: billing));

  void _openMeasurements() => openPage(context, MeasurementsPage(engine: engine, billing: billing));

  Future<void> _useMicrophone() async {
    await engine.retryMicrophone();
    if (engine.micProblem == MicProblem.denied) {
      // Android stops asking after two refusals, so offer the system page.
      if (await Permission.microphone.isPermanentlyDenied) await openAppSettings();
    }
  }

  Future<void> _toggleRecording() async {
    if (engine.isRecordingClip) {
      await engine.stopRecording();
      return;
    }
    if (_logInTheWay()) return;
    if (!await requirePro(context, billing, engine) || !mounted) return;
    if (engine.isDemoActive) {
      showMessage(context, tr('Turn on the microphone to record.'));
      return;
    }
    engine.startRecording();
    showMessage(
      context,
      tr('Recording. It stops after {n} minutes.', {'n': AudioEngine.maxRecordingSec ~/ 60}),
    );
  }

  Future<void> _export(String kind) async {
    final ok = kind == 'png'
        ? await ExportService.exportWidgetPng(_exportKey, filePrefix: 'tonebench_${_view.name}')
        : await ExportService.exportSpectrumCsv(
            spectrumDb: engine.fastDb,
            slowDb: engine.slowDb,
            peakDb: engine.peakHoldDb,
            sampleRate: AudioEngine.sampleRate,
            fftSize: settings.fftSize,
          );
    if (!mounted) return;
    if (ok) {
      ReviewService.recordSuccessAction();
    } else {
      showMessage(context, tr('The file could not be shared. Please try again.'));
    }
  }

  /// Says why a button does nothing while a noise log needs the microphone.
  bool _logInTheWay() {
    if (!engine.isLoggingNoise) return false;
    showMessage(context, tr('A noise log is running. Stop it first.'));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([engine, billing]),
      builder: (context, _) {
        final t = theme;
        if (!engine.initialized) {
          return Scaffold(
            backgroundColor: t.background,
            body: Center(child: BrandMark(size: 72)),
          );
        }
        if (!settings.hasSeenOnboarding) {
          return OnboardingScreen(
            theme: t,
            onGetStarted: () async {
              engine.updateSettings(settings.copyWith(hasSeenOnboarding: true));
              await engine.start();
            },
          );
        }

        final window = MediaQuery.sizeOf(context);
        // A phone on its side is short, so the tabs move to the edge there too.
        final wide = window.width >= 760 || window.height < 480;
        final full = _fullChart && (_tab == HomeTab.sound || _tab == HomeTab.room);
        return PopScope(
          // Leaving would end a running noise log, so the app only steps aside.
          canPop: !full && !engine.isLoggingNoise,
          onPopInvokedWithResult: (popped, _) {
            if (popped) return;
            if (full) {
              setState(() => _fullChart = false);
            } else {
              unawaited(DeviceService.moveToBackground());
            }
          },
          child: Scaffold(
            backgroundColor: t.background,
            body: SafeArea(
              child: Row(
                children: [
                  if (wide && !full) _rail(t),
                  Expanded(
                    child: Column(
                      children: [
                        if (!full) _topBar(t),
                        if (engine.isDemoActive) _demoNotice(t),
                        if (engine.isReplaying) ReplayBar(engine: engine, theme: t),
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Appear(key: ValueKey(_tab), child: _body(t)),
                              if (full)
                                Positioned(
                                  left: 48,
                                  bottom: 30,
                                  child: IconButton.filled(
                                    tooltip: tr('Show controls'),
                                    onPressed: () => setState(() => _fullChart = false),
                                    style: IconButton.styleFrom(
                                      backgroundColor: t.surfaceElevated,
                                      foregroundColor: t.textPrimary,
                                    ),
                                    icon: const Icon(Icons.fullscreen_exit_rounded),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: wide || full ? null : _bottomNav(t),
          ),
        );
      },
    );
  }

  Widget _demoNotice(StudioThemePreset t) {
    final text = settings.useDemoMode
        ? tr('Demo sound. Not real readings.')
        : switch (engine.micProblem) {
            MicProblem.denied => tr('Microphone is off. Showing demo sound, not real readings.'),
            _ => tr('Microphone not available. Showing demo sound, not real readings.'),
          };
    return NoticeBar(
      theme: t,
      icon: Icons.mic_off_rounded,
      text: text,
      color: t.warning,
      actionLabel: tr('Use mic'),
      onAction: _useMicrophone,
    );
  }

  Widget _topBar(StudioThemePreset t) {
    final (status, color) = engine.isReplaying
        ? (tr('Replay'), t.secondary)
        : engine.isRecordingClip
        ? (tr('Recording {n} s', {'n': engine.recordingSec.floor()}), t.danger)
        : engine.isLoggingNoise
        ? (tr('Noise log is running'), t.danger)
        : engine.isPaused
        ? (tr('Paused'), t.warning)
        : (engine.isDemoActive ? (tr('Demo'), t.warning) : (tr('Listening'), t.success));
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const BrandMark(size: 28),
                const SizedBox(width: 10),
                Flexible(
                  flex: 3,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'ToneBench',
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 2,
                  child: Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.textSecondary, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          if (!billing.isPro)
            TextButton(
              onPressed: _openPro,
              child: Text(
                tr('Get Pro'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          IconButton(
            tooltip: tr('Settings'),
            onPressed: _openSettings,
            icon: Icon(Icons.settings_rounded, color: t.textSecondary, size: 23),
          ),
        ],
      ),
    );
  }

  Widget _body(StudioThemePreset t) => switch (_tab) {
    HomeTab.sound => _soundTab(t),
    HomeTab.room => RoomPanel(
      engine: engine,
      theme: t,
      billing: billing,
      onOpenMeasurements: _openMeasurements,
      onUseMicrophone: _useMicrophone,
      fullChart: _fullChart,
      onFullChart: () => setState(() => _fullChart = true),
    ),
    HomeTab.meter => MeterPanel(
      theme: t,
      settings: settings,
      splFast: engine.splFast,
      splSlow: engine.splSlow,
      splPeakHold: engine.splPeakHold,
      splLeq: engine.splLaeq,
      topPeaks: engine.topPeaks,
      splHistory: engine.splHistory,
      splMin: engine.splMinSession,
      onWeighting: (w) {
        if (engine.isLoggingNoise) {
          showMessage(context, tr('Stop the noise log first.'));
          return;
        }
        engine.updateSettings(settings.copyWith(weighting: w));
      },
      logging: engine.isLoggingNoise,
      onOpenNoiseLog: () => _tools(t).open(context, LabTool.noiseLog),
      onOpenTuner: () => _tools(t).open(context, LabTool.tuner),
      onReset: () {
        engine.resetPeakHold();
        engine.resetLaeq();
      },
      onMatchTone: (hz) {
        engine.setGeneratorConfig(source: GeneratorSourceType.sineTone, frequencyHz: hz);
        _setTab(HomeTab.generator);
      },
      onCalibrate: () => openPage(context, SplCalibrationPage(engine: engine, theme: t)),
    ),
    HomeTab.generator => GeneratorPanel(engine: engine, theme: t),
    HomeTab.tools => _tools(t),
  };

  ToolsPanel _tools(StudioThemePreset t) =>
      ToolsPanel(engine: engine, logger: widget.sessionLogger, theme: t, billing: billing);

  Widget _soundTab(StudioThemePreset t) => Column(
    children: [
      if (!_fullChart)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: ChoiceRow<SoundView>(
            theme: t,
            values: SoundView.values,
            selected: _view,
            label: (v) => tr(v.label),
            fill: true,
            onChanged: (v) => setState(() => _view = v),
          ),
        ),
      Expanded(
        child: RepaintBoundary(
          key: _exportKey,
          child: Semantics(
            label: _plotSummary(),
            child: Appear(
              key: ValueKey(_view),
              rise: 0,
              child: switch (_view) {
                SoundView.spectrum => _spectrum(t),
                SoundView.waterfall => _waterfall(t),
                SoundView.scope => OscilloscopeView(
                  theme: t,
                  waveform: engine.latestWaveform,
                  sampleRate: AudioEngine.sampleRate,
                  dominantFreqHz: engine.dominantPeak.frequency,
                  rmsDbfs: engine.instantRmsDb,
                  crestFactorDb: engine.crestFactorDb,
                ),
              },
            ),
          ),
        ),
      ),
      if (!_fullChart) _toolbar(t),
    ],
  );

  /// The chart in one sentence, for screen readers.
  String _plotSummary() {
    final p = engine.dominantPeak;
    if (p.frequency < 20) return tr('Live sound chart');
    return tr('Live sound chart. Strongest tone {hz}, note {note}.', {
      'hz': p.formattedFreq,
      'note': p.noteLabel,
    });
  }

  Widget _spectrum(StudioThemePreset t) {
    final plot = RtaPlot(
      theme: t,
      settings: settings,
      fastDb: engine.fastDb,
      slowDb: engine.slowDb,
      peakHoldDb: engine.peakHoldDb,
      sampleRate: AudioEngine.sampleRate,
      dominantPeak: engine.dominantPeak,
      topPeaks: engine.topPeaks,
      savedCurves: engine.savedCurves,
      showCurves: true,
      cursorMode: _cursorMode,
      diffCurveAId: engine.diffCurveAId,
      diffCurveBId: engine.diffCurveBId,
      onLegendMoved: (at) =>
          engine.updateSettings(settings.copyWith(legendX: at.dx, legendY: at.dy)),
    );
    if (!settings.showSplitWaterfall || MediaQuery.sizeOf(context).height < 480) return plot;
    return Column(
      children: [
        Expanded(flex: 58, child: plot),
        Container(height: 1, color: t.border),
        Expanded(flex: 42, child: _waterfall(t)),
      ],
    );
  }

  Widget _waterfall(StudioThemePreset t) => SpectrogramView(
    theme: t,
    settings: settings,
    columns: engine.spectrogramColumns,
    revision: engine.spectrogramRevision,
    floorDb: engine.effectiveSpecFloorDb,
    ceilDb: engine.effectiveSpecCeilDb,
    timeElapsed: engine.specTimeElapsed,
    cursorMode: _cursorMode,
  );

  Widget _toolbar(StudioThemePreset t) {
    final s = settings;
    final spectrum = _view == SoundView.spectrum;
    final buttons = <Widget>[
      AppChip(
        theme: t,
        icon: Icons.fullscreen_rounded,
        label: tr('Full screen'),
        onTap: () => setState(() => _fullChart = true),
      ),
      if (_view != SoundView.scope)
        AppChip(
          theme: t,
          icon: Icons.touch_app_rounded,
          label: tr('Read values'),
          selected: _cursorMode,
          onTap: () => setState(() => _cursorMode = !_cursorMode),
        ),
      if (spectrum) ...[
        if (MediaQuery.sizeOf(context).height >= 480)
          AppChip(
            theme: t,
            icon: Icons.view_agenda_outlined,
            label: tr('Waterfall below'),
            selected: s.showSplitWaterfall,
            onTap: () =>
                engine.updateSettings(s.copyWith(showSplitWaterfall: !s.showSplitWaterfall)),
          ),
        _menuChip<RtaDisplayStyle>(
          t,
          icon: Icons.bar_chart_rounded,
          title: tr('Style'),
          values: RtaDisplayStyle.values,
          selected: s.rtaDisplayStyle,
          label: styleLabel,
          onSelected: (v) => engine.updateSettings(s.copyWith(rtaDisplayStyle: v)),
        ),
        _menuChip<PeakHoldMode>(
          t,
          icon: Icons.vertical_align_top_rounded,
          title: tr('Peaks'),
          values: PeakHoldMode.values,
          selected: s.peakHoldMode,
          label: peakModeLabel,
          onSelected: (v) => engine.updateSettings(s.copyWith(peakHoldMode: v)),
        ),
        if (s.peakHoldMode != PeakHoldMode.off)
          AppChip(
            theme: t,
            icon: Icons.refresh_rounded,
            label: tr('Reset peaks'),
            onTap: engine.resetPeakHold,
          ),
      ],
      if (_view == SoundView.waterfall) ...[
        AppChip(
          theme: t,
          icon: Icons.straighten_rounded,
          label: tr('Even Hz spacing'),
          selected: s.spectrogramLinear,
          onTap: () => engine.updateSettings(s.copyWith(spectrogramLinear: !s.spectrogramLinear)),
        ),
        AppChip(
          theme: t,
          icon: Icons.clear_all_rounded,
          label: tr('Clear'),
          onTap: engine.clearSpectrogram,
        ),
      ],
      if (!engine.isReplaying)
        AppChip(
          theme: t,
          icon: engine.isRecordingClip
              ? Icons.stop_rounded
              : (billing.isPro ? Icons.fiber_manual_record_rounded : Icons.lock_outline_rounded),
          label: engine.isRecordingClip ? tr('Stop recording') : tr('Record'),
          selected: engine.isRecordingClip,
          color: t.danger,
          onTap: _toggleRecording,
        ),
      AppChip(
        theme: t,
        icon: Icons.layers_rounded,
        label: tr('Measurements'),
        onTap: _openMeasurements,
      ),
      PopupMenuButton<String>(
        tooltip: tr('Share'),
        onSelected: _export,
        itemBuilder: (_) => [
          PopupMenuItem(value: 'png', child: Text(tr('Picture (PNG)'))),
          if (_view != SoundView.scope)
            PopupMenuItem(value: 'csv', child: Text(tr('Spectrum values (CSV)'))),
        ],
        child: IgnorePointer(
          child: AppChip(theme: t, icon: Icons.ios_share_rounded, label: tr('Share'), onTap: () {}),
        ),
      ),
    ];

    return Container(
      color: t.surface,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const SizedBox(width: 6),
          IconButton.filled(
            tooltip: engine.isPaused ? tr('Resume') : tr('Pause'),
            onPressed: () {
              HapticFeedback.selectionClick();
              if (_logInTheWay()) return;
              engine.togglePause();
            },
            style: IconButton.styleFrom(
              backgroundColor: engine.isPaused ? t.primary : t.surfaceElevated,
              foregroundColor: engine.isPaused ? onAccent(t) : t.textPrimary,
            ),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
              child: Icon(
                engine.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                key: ValueKey(engine.isPaused),
                size: 22,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  for (final b in buttons)
                    Padding(padding: const EdgeInsets.only(right: 6), child: b),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuChip<T>(
    StudioThemePreset t, {
    required IconData icon,
    required String title,
    required List<T> values,
    required T selected,
    required String Function(T) label,
    required ValueChanged<T> onSelected,
  }) => PopupMenuButton<T>(
    tooltip: title,
    initialValue: selected,
    onSelected: onSelected,
    itemBuilder: (_) => [for (final v in values) PopupMenuItem(value: v, child: Text(label(v)))],
    child: IgnorePointer(
      child: AppChip(theme: t, icon: icon, label: '$title: ${label(selected)}', onTap: () {}),
    ),
  );

  Widget _bottomNav(StudioThemePreset t) => NavigationBarTheme(
    data: NavigationBarThemeData(
      backgroundColor: t.surface,
      indicatorColor: t.primary,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected) ? t.textPrimary : t.textSecondary,
          fontSize: 12,
          overflow: TextOverflow.ellipsis,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected) ? onAccent(t) : t.textSecondary,
        ),
      ),
    ),
    child: NavigationBar(
      height: 70,
      selectedIndex: _tab.index,
      onDestinationSelected: (i) => _setTab(HomeTab.values[i]),
      destinations: [
        for (final tab in HomeTab.values)
          NavigationDestination(
            icon: Badge(
              isLabelVisible: tab == HomeTab.generator && engine.generatorPlaying,
              backgroundColor: t.secondary,
              child: Icon(tab.icon),
            ),
            label: tr(tab.label),
          ),
      ],
    ),
  );

  Widget _rail(StudioThemePreset t) => NavigationRail(
    backgroundColor: t.surface,
    selectedIndex: _tab.index,
    onDestinationSelected: (i) => _setTab(HomeTab.values[i]),
    labelType: NavigationRailLabelType.all,
    scrollable: true,
    indicatorColor: t.primary,
    selectedIconTheme: IconThemeData(color: onAccent(t)),
    unselectedIconTheme: IconThemeData(color: t.textSecondary),
    selectedLabelTextStyle: TextStyle(color: t.primary, fontSize: 12, fontWeight: FontWeight.w700),
    unselectedLabelTextStyle: TextStyle(color: t.textSecondary, fontSize: 12),
    destinations: [
      for (final tab in HomeTab.values)
        NavigationRailDestination(icon: Icon(tab.icon), label: Text(tr(tab.label))),
    ],
  );
}

String styleLabel(RtaDisplayStyle v) => switch (v) {
  RtaDisplayStyle.line => tr('Line'),
  RtaDisplayStyle.bars => tr('Bars'),
  RtaDisplayStyle.both => tr('Both'),
};

String peakModeLabel(PeakHoldMode v) => switch (v) {
  PeakHoldMode.off => tr('Off'),
  PeakHoldMode.manual => tr('Hold'),
  PeakHoldMode.autoDecay => tr('Fade'),
};
