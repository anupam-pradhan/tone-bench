import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/l10n/app_strings.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/screens/onboarding_screen.dart';
import 'package:spectral_scan_pro/services/ad_service.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/services/billing_service.dart';
import 'package:spectral_scan_pro/services/export_service.dart';
import 'package:spectral_scan_pro/services/review_service.dart';
import 'package:spectral_scan_pro/services/session_logger.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';
import 'package:spectral_scan_pro/widgets/about_pro_sheet.dart';
import 'package:spectral_scan_pro/widgets/acoustics_lab_panel.dart';
import 'package:spectral_scan_pro/widgets/ad_banner_bar.dart';
import 'package:spectral_scan_pro/widgets/ad_unlock_sheet.dart';
import 'package:spectral_scan_pro/widgets/curves_sheet.dart';
import 'package:spectral_scan_pro/widgets/generator_sheet.dart';
import 'package:spectral_scan_pro/widgets/impulse_plot.dart';
import 'package:spectral_scan_pro/widgets/meter_panel.dart';
import 'package:spectral_scan_pro/widgets/oscilloscope_view.dart';
import 'package:spectral_scan_pro/widgets/rta_plot.dart';
import 'package:spectral_scan_pro/widgets/settings_sheet.dart';
import 'package:spectral_scan_pro/widgets/spectrogram_view.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.engine,
    required this.adService,
    required this.billingService,
    required this.sessionLogger,
  });

  final AudioEngine engine;
  final AdService adService;
  final BillingService billingService;
  final SessionLogger sessionLogger;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey _exportKey = GlobalKey();
  AnalyzerMode _mode = AnalyzerMode.rta;
  bool _cursorMode = false;
  bool _showLiveCurves = true;
  ImpulseDisplayMode _impulseMode = ImpulseDisplayMode.etcDb;

  AudioEngine get engine => widget.engine;
  AdService get ads => widget.adService;
  BillingService get billing => widget.billingService;
  SessionLogger get logger => widget.sessionLogger;
  AppStrings get s => AppStrings(engine.settings.languageCode);

  void _setMode(AnalyzerMode mode) {
    if (_mode == mode) return;
    HapticFeedback.selectionClick();
    setState(() => _mode = mode);
  }

  void _openGenerator() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => GeneratorSheet(
        engine: engine,
        theme: AppThemes.byId(engine.settings.themeId),
      ),
    );
  }

  void _openCurves() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => CurvesSheet(
        engine: engine,
        theme: AppThemes.byId(engine.settings.themeId),
      ),
    );
  }

  void _openSettings() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SettingsSheet(
        engine: engine,
        theme: AppThemes.byId(engine.settings.themeId),
      ),
    );
  }

  void _openAdUnlock() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => AdUnlockSheet(
        adService: ads,
        billingService: billing,
        theme: AppThemes.byId(engine.settings.themeId),
      ),
    );
  }

  void _openAboutPro() {
    HapticFeedback.lightImpact();
    final theme = AppThemes.byId(engine.settings.themeId);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => AboutProSheet(
        theme: theme,
        onReplayOnboarding: () {
          engine.updateSettings(
            engine.settings.copyWith(hasSeenOnboarding: false),
          );
        },
      ),
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 12.5)),
        duration: const Duration(milliseconds: 1900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleExport(String action) async {
    HapticFeedback.lightImpact();
    bool ok = false;
    if (action == 'png') {
      ok = await ExportService.exportWidgetPng(
        _exportKey,
        filePrefix: 'spectralscan_${_mode.name}',
      );
    } else if (action == 'csv') {
      ok = await ExportService.exportSpectrumCsv(
        spectrumDb: engine.fastDb,
        slowDb: engine.slowDb,
        peakDb: engine.peakHoldDb,
        sampleRate: AudioEngine.sampleRate,
        fftSize: engine.settings.fftSize,
      );
    } else if (action == 'frd') {
      if (!billing.isPro && !ads.isDayPassActive) {
        _showSnack('FRD export is a Pro feature — watch 3 videos today or unlock once!');
        _openAdUnlock();
        return;
      }
      final snap = await engine.snapshotCurrentRta(
        customName: 'Export_${DateTime.now().hour}${DateTime.now().minute}',
      );
      ok = await ExportService.exportCurveFrd(snap);
    }
    if (ok) {
      ReviewService.recordSuccessAction();
    } else {
      _showSnack('Export ready — sharing not available in this preview.');
    }
  }

  Future<void> _matchToneAndOpen(double freqHz) async {
    await engine.setGeneratorConfig(
      source: GeneratorSourceType.sineTone,
      frequencyHz: freqHz,
    );
    _openGenerator();
  }

  String _modeLabel(AnalyzerMode m) => switch (m) {
        AnalyzerMode.rta => s.get('tab_rta'),
        AnalyzerMode.spectrogram => s.get('tab_waterfall'),
        AnalyzerMode.scope => s.get('tab_scope'),
        AnalyzerMode.sweep => s.get('tab_sweep'),
        AnalyzerMode.impulse => s.get('tab_impulse'),
        AnalyzerMode.meter => s.get('tab_meter'),
        AnalyzerMode.lab => s.get('tab_lab'),
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([engine, ads, billing]),
      builder: (context, _) {
        final theme = AppThemes.byId(engine.settings.themeId);

        if (engine.initialized && !engine.settings.hasSeenOnboarding) {
          return OnboardingScreen(
            theme: theme,
            onGetStarted: () {
              HapticFeedback.mediumImpact();
              engine.updateSettings(
                engine.settings.copyWith(hasSeenOnboarding: true),
              );
            },
          );
        }

        final isWide = MediaQuery.of(context).size.width >= 760;

        return Scaffold(
          backgroundColor: theme.background,
          body: SafeArea(
            child: Row(
              children: [
                if (isWide) _buildSideRail(theme),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopBar(theme),
                      Expanded(
                        child: RepaintBoundary(
                          key: _exportKey,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.015),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: KeyedSubtree(
                              key: ValueKey('${_mode.name}_${engine.settings.showSplitWaterfall}'),
                              child: _buildActiveView(theme),
                            ),
                          ),
                        ),
                      ),
                      if (_mode == AnalyzerMode.sweep) _buildSweepBar(theme),
                      _buildQuickToolbar(theme),
                      AdBannerBar(
                        adService: ads,
                        billingService: billing,
                        theme: theme,
                        onTapRemoveAds: _openAdUnlock,
                      ),
                      if (!isWide) _buildBottomNav(theme),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(StudioThemePreset theme) {
    final peak = engine.dominantPeak;
    final spl = engine.splFast.clamp(0, 140);
    final weightBadge = switch (engine.settings.weighting) {
      FrequencyWeighting.a => 'dBA',
      FrequencyWeighting.c => 'dBC',
      FrequencyWeighting.z => 'dBZ',
    };
    final proActive = billing.isPro || ads.isDayPassActive;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(bottom: BorderSide(color: theme.border)),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: _openAboutPro,
            borderRadius: BorderRadius.circular(10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [theme.primary, theme.secondary],
                    ),
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: 18,
                    color: theme.isDark ? const Color(0xFF061014) : Colors.white,
                  ),
                ),
                const SizedBox(width: 7),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'SpectralScan',
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5.5,
                          height: 5.5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: engine.isPaused
                                ? theme.warning
                                : (engine.micActive ? theme.success : theme.primary),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          engine.isPaused
                              ? 'FROZEN'
                              : (engine.micActive ? 'MIC 48k' : 'DEMO'),
                          style: AppThemes.monoStyle.copyWith(
                            color: theme.textMuted,
                            fontSize: 8.8,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          // Live SPL pill
          InkWell(
            onTap: () => _setMode(AnalyzerMode.meter),
            borderRadius: BorderRadius.circular(9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4.5),
              decoration: BoxDecoration(
                color: theme.surfaceElevated,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: spl >= 85 ? theme.warning.withValues(alpha: 0.65) : theme.border,
                ),
              ),
              child: Text(
                '${spl.toStringAsFixed(0)} $weightBadge',
                style: AppThemes.monoStyle.copyWith(
                  color: spl >= 85 ? theme.warning : theme.primary,
                  fontSize: 10.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Peak Hz / Note pill
          InkWell(
            onTap: () => _setMode(AnalyzerMode.meter),
            borderRadius: BorderRadius.circular(9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4.5),
              decoration: BoxDecoration(
                color: theme.surfaceElevated,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: theme.border),
              ),
              child: Text(
                peak.frequency >= 20
                    ? '${peak.frequency >= 1000 ? '${(peak.frequency / 1000).toStringAsFixed(1)}k' : peak.frequency.round()}Hz'
                    : '-- Hz',
                style: AppThemes.monoStyle.copyWith(
                  color: theme.secondary,
                  fontSize: 10.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Crown pill: opens 3-video day pass / lifetime unlock sheet
          InkWell(
            onTap: _openAdUnlock,
            borderRadius: BorderRadius.circular(9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4.5),
              decoration: BoxDecoration(
                color: proActive
                    ? theme.success.withValues(alpha: 0.16)
                    : theme.secondary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: proActive ? theme.success : theme.secondary,
                ),
              ),
              child: Text(
                billing.isPro
                    ? 'PRO'
                    : (ads.isDayPassActive ? 'DAY' : '${ads.videosWatchedToday}/3'),
                style: AppThemes.monoStyle.copyWith(
                  color: proActive ? theme.success : theme.secondary,
                  fontSize: 9.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: s.get('generator_title'),
            onPressed: _openGenerator,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: Icon(
              engine.generatorPlaying ? Icons.volume_up_rounded : Icons.campaign_rounded,
              color: engine.generatorPlaying ? theme.secondary : theme.textSecondary,
              size: 19,
            ),
          ),
          IconButton(
            tooltip: s.get('settings_title'),
            onPressed: _openSettings,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: Icon(Icons.tune_rounded, color: theme.textSecondary, size: 19),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveView(StudioThemePreset theme) {
    switch (_mode) {
      case AnalyzerMode.rta:
        final rtaWidget = RtaPlot(
          theme: theme,
          settings: engine.settings,
          fastDb: engine.fastDb,
          slowDb: engine.slowDb,
          peakHoldDb: engine.peakHoldDb,
          sampleRate: AudioEngine.sampleRate,
          dominantPeak: engine.dominantPeak,
          topPeaks: engine.topPeaks,
          savedCurves: engine.savedCurves,
          showCurves: _showLiveCurves,
          cursorMode: _cursorMode,
          diffCurveAId: engine.diffCurveAId,
          diffCurveBId: engine.diffCurveBId,
        );
        if (!engine.settings.showSplitWaterfall) return rtaWidget;
        return Column(
          children: [
            Expanded(flex: 58, child: rtaWidget),
            Container(height: 1.5, color: theme.border),
            Expanded(
              flex: 42,
              child: SpectrogramView(
                theme: theme,
                settings: engine.settings,
                columns: engine.spectrogramColumns,
                revision: engine.spectrogramRevision,
                floorDb: engine.effectiveSpecFloorDb,
                ceilDb: engine.effectiveSpecCeilDb,
                timeElapsed: engine.specTimeElapsed,
                cursorMode: _cursorMode,
              ),
            ),
          ],
        );

      case AnalyzerMode.spectrogram:
        return SpectrogramView(
          theme: theme,
          settings: engine.settings,
          columns: engine.spectrogramColumns,
          revision: engine.spectrogramRevision,
          floorDb: engine.effectiveSpecFloorDb,
          ceilDb: engine.effectiveSpecCeilDb,
          timeElapsed: engine.specTimeElapsed,
          cursorMode: _cursorMode,
        );

      case AnalyzerMode.scope:
        return OscilloscopeView(
          theme: theme,
          waveform: engine.latestWaveform,
          sampleRate: AudioEngine.sampleRate,
          dominantFreqHz: engine.dominantPeak.frequency,
          rmsDbfs: engine.instantRmsDb,
          crestFactorDb: engine.crestFactorDb,
        );

      case AnalyzerMode.sweep:
        final activeCurve = engine.activeImpulseCurve;
        final health = activeCurve != null
            ? DspEngine.analyzeRoomResponse(activeCurve)
            : null;
        return Column(
          children: [
            if (health != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: theme.surface,
                  border: Border(bottom: BorderSide(color: theme.border)),
                ),
                child: Row(
                  children: [
                    _miniMetric(theme, 'FLATNESS', '±${health.flatnessDb.toStringAsFixed(1)} dB', theme.primary),
                    _miniMetric(theme, 'LOW -3dB', '${health.lowExtHz.round()} Hz', theme.slowLine),
                    _miniMetric(theme, 'ROOM MODE', '${health.worstModeHz.round()} Hz (+${health.worstModeDb.toStringAsFixed(1)}dB)', theme.secondary),
                  ],
                ),
              ),
            Expanded(
              child: RtaPlot(
                theme: theme,
                settings: engine.settings,
                fastDb: engine.fastDb,
                slowDb: engine.slowDb,
                peakHoldDb: engine.peakHoldDb,
                sampleRate: AudioEngine.sampleRate,
                dominantPeak: engine.dominantPeak,
                topPeaks: engine.topPeaks,
                savedCurves: engine.savedCurves,
                showCurves: false,
                sweepOnlyMode: true,
                cursorMode: _cursorMode,
                diffCurveAId: engine.diffCurveAId,
                diffCurveBId: engine.diffCurveBId,
              ),
            ),
          ],
        );

      case AnalyzerMode.impulse:
        final irCurves = engine.savedCurves
            .where((c) => c.impulseResponse != null)
            .toList();
        return Column(
          children: [
            if (irCurves.length > 1)
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: theme.surface,
                  border: Border(bottom: BorderSide(color: theme.border)),
                ),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: irCurves.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final c = irCurves[i];
                    final selected = engine.activeImpulseCurve?.id == c.id;
                    return Center(
                      child: InkWell(
                        onTap: () => engine.selectImpulseCurve(c.id),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: selected ? c.color.withValues(alpha: 0.18) : theme.surfaceElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: selected ? c.color : theme.border),
                          ),
                          child: Text(
                            c.name,
                            style: TextStyle(
                              color: selected ? c.color : theme.textSecondary,
                              fontSize: 10.5,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            Expanded(
              child: ImpulsePlot(
                theme: theme,
                settings: engine.settings,
                curve: engine.activeImpulseCurve,
                displayMode: _impulseMode,
                cursorMode: _cursorMode,
              ),
            ),
          ],
        );

      case AnalyzerMode.meter:
        return MeterPanel(
          theme: theme,
          settings: engine.settings,
          splFast: engine.splFast,
          splSlow: engine.splSlow,
          splPeak: engine.splPeak,
          splPeakHold: engine.splPeakHold,
          splLaeq: engine.splLaeq,
          rmsDbfs: engine.instantRmsDb,
          crestFactorDb: engine.crestFactorDb,
          dominantPeak: engine.dominantPeak,
          topPeaks: engine.topPeaks,
          splHistory: engine.splHistory,
          splMinSession: engine.splMinSession,
          splMaxSession: engine.splMaxSession,
          onResetPeak: () {
            engine.resetPeakHold();
            _showSnack('Peak hold reset');
          },
          onResetLaeq: () {
            engine.resetLaeq();
            _showSnack('LAeq average reset');
          },
          onMatchTone: _matchToneAndOpen,
        );

      case AnalyzerMode.lab:
        return AcousticsLabPanel(
          engine: engine,
          logger: logger,
          theme: theme,
          isProUnlocked: billing.isPro || ads.isDayPassActive,
          onRequestUnlock: _openAdUnlock,
        );
    }
  }

  Widget _miniMetric(StudioThemePreset theme, String label, String value, Color color) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: theme.textMuted, fontSize: 8.8, fontWeight: FontWeight.w700, letterSpacing: 0.5),
          ),
          Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: AppThemes.monoStyle.copyWith(color: color, fontSize: 10.6, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildSweepBar(StudioThemePreset theme) {
    final running = engine.sweepRunning;
    final channel = engine.settings.sweepChannel;
    final dur = engine.settings.sweepDurationSec;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(top: BorderSide(color: theme.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (running)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: engine.sweepProgress,
                  minHeight: 4,
                  backgroundColor: theme.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation(theme.primary),
                ),
              ),
            ),
          Row(
            children: [
              for (final ch in OutputChannel.values) ...[
                InkWell(
                  onTap: running
                      ? null
                      : () => engine.updateSettings(engine.settings.copyWith(sweepChannel: ch)),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: channel == ch ? theme.primary.withValues(alpha: 0.16) : theme.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: channel == ch ? theme.primary : theme.border),
                    ),
                    child: Text(
                      ch.label,
                      style: AppThemes.monoStyle.copyWith(
                        color: channel == ch ? theme.primary : theme.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
              ],
              InkWell(
                onTap: running
                    ? null
                    : () {
                        final next = dur <= 1.0
                            ? 2.0
                            : (dur <= 2.0 ? 3.0 : (dur <= 3.0 ? 5.0 : (dur <= 5.0 ? 10.0 : 1.0)));
                        engine.updateSettings(engine.settings.copyWith(sweepDurationSec: next));
                      },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: theme.surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.border),
                  ),
                  child: Text(
                    '${dur.round()}s',
                    style: AppThemes.monoStyle.copyWith(
                      color: theme.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: running
                    ? null
                    : () async {
                        final curve = await engine.runSineSweep();
                        if (curve != null) {
                          _showSnack('Captured "${curve.name}" • RT60 ${curve.metrics?.rt60Ms.round() ?? 0}ms');
                          ReviewService.recordSuccessAction();
                        }
                      },
                icon: Icon(running ? Icons.hourglass_top_rounded : Icons.sensors_rounded, size: 16),
                label: Text(running ? 'Sweeping ${(engine.sweepProgress * 100).round()}%' : s.get('run_sweep')),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.primary,
                  foregroundColor: theme.isDark ? const Color(0xFF061014) : Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickToolbar(StudioThemePreset theme) {
    final peakMode = engine.settings.peakHoldMode;
    final visibleCount = engine.savedCurves.where((c) => c.visible).length;
    final style = engine.settings.rtaDisplayStyle;

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(top: BorderSide(color: theme.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _toolBtn(
              theme,
              icon: engine.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              label: engine.isPaused ? s.get('live') : s.get('freeze'),
              active: engine.isPaused,
              activeColor: theme.warning,
              onTap: () {
                HapticFeedback.selectionClick();
                engine.togglePause();
              },
            ),
            const SizedBox(width: 6),
            _toolBtn(
              theme,
              icon: Icons.open_with_rounded,
              label: s.get('cursor'),
              active: _cursorMode,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _cursorMode = !_cursorMode);
              },
            ),
            const SizedBox(width: 6),
            if (_mode == AnalyzerMode.rta) ...[
              _toolBtn(
                theme,
                icon: Icons.view_stream_rounded,
                label: s.get('split'),
                active: engine.settings.showSplitWaterfall,
                onTap: () => engine.updateSettings(
                  engine.settings.copyWith(showSplitWaterfall: !engine.settings.showSplitWaterfall),
                ),
              ),
              const SizedBox(width: 6),
              _toolBtn(
                theme,
                icon: Icons.equalizer_rounded,
                label: style.label,
                active: style != RtaDisplayStyle.line,
                onTap: () {
                  final next = switch (style) {
                    RtaDisplayStyle.line => RtaDisplayStyle.both,
                    RtaDisplayStyle.both => RtaDisplayStyle.bars,
                    RtaDisplayStyle.bars => RtaDisplayStyle.line,
                  };
                  engine.updateSettings(engine.settings.copyWith(rtaDisplayStyle: next));
                },
              ),
              const SizedBox(width: 6),
              _toolBtn(
                theme,
                icon: Icons.show_chart_rounded,
                label: 'Peak: ${peakMode == PeakHoldMode.off ? 'Off' : (peakMode == PeakHoldMode.manual ? 'Hold' : 'Auto')}',
                active: peakMode != PeakHoldMode.off,
                activeColor: theme.peakLine,
                onTap: () {
                  final next = switch (peakMode) {
                    PeakHoldMode.off => PeakHoldMode.manual,
                    PeakHoldMode.manual => PeakHoldMode.autoDecay,
                    PeakHoldMode.autoDecay => PeakHoldMode.off,
                  };
                  engine.updateSettings(engine.settings.copyWith(peakHoldMode: next));
                },
              ),
              if (peakMode != PeakHoldMode.off) ...[
                const SizedBox(width: 6),
                _toolBtn(
                  theme,
                  icon: Icons.refresh_rounded,
                  label: s.get('reset'),
                  onTap: () {
                    engine.resetPeakHold();
                    _showSnack('Peak hold curve reset');
                  },
                ),
              ],
              const SizedBox(width: 6),
              _toolBtn(
                theme,
                icon: _showLiveCurves ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                label: _showLiveCurves ? s.get('live') : 'Hidden',
                active: !_showLiveCurves,
                onTap: () => setState(() => _showLiveCurves = !_showLiveCurves),
              ),
              const SizedBox(width: 6),
            ],
            if (_mode == AnalyzerMode.spectrogram) ...[
              _toolBtn(
                theme,
                icon: Icons.grid_on_rounded,
                label: engine.settings.spectrogramLinear ? 'Linear' : 'Log',
                active: engine.settings.spectrogramLinear,
                onTap: () => engine.updateSettings(
                  engine.settings.copyWith(spectrogramLinear: !engine.settings.spectrogramLinear),
                ),
              ),
              const SizedBox(width: 6),
              _toolBtn(
                theme,
                icon: Icons.cleaning_services_rounded,
                label: 'Clear',
                onTap: engine.clearSpectrogram,
              ),
              const SizedBox(width: 6),
            ],
            if (_mode == AnalyzerMode.impulse) ...[
              _toolBtn(
                theme,
                icon: Icons.waves_rounded,
                label: _impulseMode == ImpulseDisplayMode.etcDb ? 'ETC+EDC' : 'Linear',
                active: true,
                onTap: () => setState(
                  () => _impulseMode = _impulseMode == ImpulseDisplayMode.etcDb
                      ? ImpulseDisplayMode.linear
                      : ImpulseDisplayMode.etcDb,
                ),
              ),
              const SizedBox(width: 6),
            ],
            _toolBtn(
              theme,
              icon: Icons.layers_rounded,
              label: visibleCount > 0 ? '${s.get('curves')} ($visibleCount)' : s.get('curves'),
              active: visibleCount > 0,
              onTap: _openCurves,
            ),
            const SizedBox(width: 6),
            PopupMenuButton<String>(
              tooltip: 'Export PNG / CSV / FRD',
              onSelected: _handleExport,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'png', child: Text('Export Plot as PNG')),
                PopupMenuItem(value: 'csv', child: Text('Export Spectrum as CSV')),
                PopupMenuItem(value: 'frd', child: Text('Export Curve as FRD')),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: theme.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.ios_share_rounded, size: 14, color: theme.textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      s.get('export'),
                      style: TextStyle(color: theme.textSecondary, fontSize: 11.2, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolBtn(
    StudioThemePreset theme, {
    required IconData icon,
    required String label,
    bool active = false,
    Color? activeColor,
    required VoidCallback onTap,
  }) {
    final color = active ? (activeColor ?? theme.primary) : theme.textSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5.5),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.14) : theme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? color.withValues(alpha: 0.7) : theme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 11, fontWeight: active ? FontWeight.w700 : FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNav(StudioThemePreset theme) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 5, 4, 7),
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(top: BorderSide(color: theme.border)),
      ),
      child: Row(
        children: [
          for (final mode in AnalyzerMode.values)
            Expanded(
              child: InkWell(
                onTap: () => _setMode(mode),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: _mode == mode ? theme.primary.withValues(alpha: 0.14) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(mode.icon, size: 18, color: _mode == mode ? theme.primary : theme.textMuted),
                      const SizedBox(height: 1.5),
                      Text(
                        _modeLabel(mode),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _mode == mode ? theme.primary : theme.textMuted,
                          fontSize: 9.0,
                          fontWeight: _mode == mode ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSideRail(StudioThemePreset theme) {
    return NavigationRail(
      backgroundColor: theme.surface,
      selectedIndex: _mode.index,
      onDestinationSelected: (i) => _setMode(AnalyzerMode.values[i]),
      labelType: NavigationRailLabelType.all,
      indicatorColor: theme.primary.withValues(alpha: 0.18),
      selectedIconTheme: IconThemeData(color: theme.primary),
      unselectedIconTheme: IconThemeData(color: theme.textMuted),
      selectedLabelTextStyle: TextStyle(color: theme.primary, fontSize: 10, fontWeight: FontWeight.w700),
      unselectedLabelTextStyle: TextStyle(color: theme.textMuted, fontSize: 10),
      destinations: [
        for (final m in AnalyzerMode.values)
          NavigationRailDestination(
            icon: Icon(m.icon),
            label: Text(_modeLabel(m)),
          ),
      ],
    );
  }
}
