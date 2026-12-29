import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/dsp/sweep_check.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/echo_bands_page.dart';
import 'package:tonebench/screens/pro_page.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/review_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/impulse_plot.dart';
import 'package:tonebench/widgets/rta_plot.dart';
import 'package:tonebench/widgets/ui_kit.dart';
import 'package:tonebench/widgets/motion.dart';

String channelLabel(OutputChannel c) => switch (c) {
  OutputChannel.both => tr('Both'),
  OutputChannel.left => tr('Left'),
  OutputChannel.right => tr('Right'),
};

String sweepFailureText(SweepFailure f) => switch (f) {
  SweepFailure.noMicrophone => tr(
    'Nothing was measured, because the microphone is off. Allow it and try again.',
  ),
  SweepFailure.playback => tr(
    'The sweep could not be played. Check your speaker connection and try again.',
  ),
  SweepFailure.interrupted => tr('The sweep was stopped. Nothing was saved.'),
  SweepFailure.tooShort => tr('The recording stopped early. Nothing was saved. Please try again.'),
  SweepFailure.tooQuiet => tr(
    'The sweep was too quiet to measure. Turn up the speaker or move closer, then try again.',
  ),
  SweepFailure.notDetected => tr(
    'The sweep was not heard clearly. Reduce other noise and try again.',
  ),
};

/// Measures how a room and speaker respond, and shows how sound dies away.
class RoomPanel extends StatefulWidget {
  const RoomPanel({
    super.key,
    required this.engine,
    required this.theme,
    required this.billing,
    required this.onOpenMeasurements,
    required this.onUseMicrophone,
    required this.fullChart,
    required this.onFullChart,
  });

  final AudioEngine engine;
  final StudioThemePreset theme;
  final BillingService billing;
  final VoidCallback onOpenMeasurements;
  final Future<void> Function() onUseMicrophone;

  /// Shows only the chart, once there is a measurement.
  final bool fullChart;
  final VoidCallback onFullChart;

  @override
  State<RoomPanel> createState() => _RoomPanelState();
}

class _RoomPanelState extends State<RoomPanel> {
  bool _echoes = false;
  bool _cursor = false;
  ImpulseDisplayMode _mode = ImpulseDisplayMode.etcDb;

  AudioEngine get engine => widget.engine;
  StudioThemePreset get t => widget.theme;

  Future<void> _toggleShading() async {
    if (!widget.billing.isPro) {
      await requirePro(context, widget.billing, engine);
      return;
    }
    final on = !engine.settings.shadeUnreliable;
    engine.updateSettings(engine.settings.copyWith(shadeUnreliable: on));
    if (on && engine.activeImpulseCurve?.snrDb == null) {
      showMessage(context, tr('This measurement has no noise information. Play a new sweep.'));
    } else if (on) {
      showMessage(
        context,
        tr(
          'Shaded parts were close to the room noise. Sounds that started during the sweep are not detected.',
        ),
      );
    }
  }

  Future<void> _measure() async {
    final outcome = await engine.runSineSweep();
    if (outcome.curve != null && !outcome.curve!.isDemo) {
      ReviewService.recordSuccessAction();
    }
  }

  @override
  Widget build(BuildContext context) {
    final curve = engine.activeImpulseCurve;
    if (widget.fullChart && curve != null) {
      return _echoes ? _impulse(curve) : _responseChart(curve);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: ChoiceRow<bool>(
            theme: t,
            values: const [false, true],
            selected: _echoes,
            label: (v) => v ? tr('Echoes') : tr('Response'),
            fill: true,
            onChanged: (v) => setState(() => _echoes = v),
          ),
        ),
        _resultNotice(),
        Expanded(
          child: Appear(
            key: ValueKey((curve?.id, _echoes)),
            rise: 0,
            child: curve == null ? _guide() : (_echoes ? _echoView(curve) : _responseView(curve)),
          ),
        ),
        _controls(),
      ],
    );
  }

  Widget _resultNotice() {
    final last = engine.lastSweep;
    if (engine.sweepRunning || last == null) return const SizedBox.shrink();
    if (last.failure != null) {
      final noMic = last.failure == SweepFailure.noMicrophone;
      return NoticeBar(
        theme: t,
        icon: Icons.error_outline_rounded,
        text: sweepFailureText(last.failure!),
        color: t.danger,
        actionLabel: noMic ? tr('Use mic') : null,
        onAction: noMic ? widget.onUseMicrophone : null,
        onClose: engine.clearLastSweep,
      );
    }
    final (text, color, icon) = switch (last.curve!.quality) {
      SweepQuality.good => (
        tr('Saved. The sweep was loud and clear.'),
        t.success,
        Icons.check_circle_outline_rounded,
      ),
      SweepQuality.noisy => (
        tr('Saved, but the room was noisy. A louder sweep will be more accurate.'),
        t.warning,
        Icons.warning_amber_rounded,
      ),
      SweepQuality.clipped => (
        tr('Saved, but the sound was too loud for the microphone. Lower the volume and repeat.'),
        t.warning,
        Icons.warning_amber_rounded,
      ),
      null => (
        tr('Saved a demo result. It does not describe your room.'),
        t.warning,
        Icons.info_outline_rounded,
      ),
    };
    return NoticeBar(
      theme: t,
      icon: icon,
      text: text,
      color: color,
      onClose: engine.clearLastSweep,
    );
  }

  Widget _guide() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
    children: [
      Text(
        tr('Measure your room'),
        style: TextStyle(color: t.textPrimary, fontSize: 22, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        tr('ToneBench plays a rising tone and listens to how your room and speakers change it.'),
        style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
      ),
      const SizedBox(height: 18),
      _step(
        1,
        tr('Connect your speaker'),
        tr('Use a cable or Bluetooth, and start at a low volume.'),
      ),
      _step(
        2,
        tr('Place the phone where you listen'),
        tr('Point the microphone at the speaker and keep the phone still.'),
      ),
      _step(
        3,
        tr('Keep the room quiet'),
        tr('Turn off fans and stop talking until the sweep ends.'),
      ),
    ],
  );

  Widget _step(int n, String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$n',
            style: TextStyle(color: t.primary, fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: t.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(text, style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.35)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _curveHeader(MeasurementCurve curve) => InkWell(
    onTap: widget.onOpenMeasurements,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: curve.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              curve.isDemo ? '${curve.name} · ${tr('Demo')}' : curve.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: t.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            tr('Measurements'),
            style: TextStyle(color: t.primary, fontSize: 13, fontWeight: FontWeight.w600),
          ),
          Icon(Icons.chevron_right_rounded, color: t.primary, size: 20),
        ],
      ),
    ),
  );

  /// Sideways phones have no room for the numbers below the chart.
  bool get _short => MediaQuery.sizeOf(context).height < 480;

  Widget _impulse(MeasurementCurve curve) =>
      ImpulsePlot(theme: t, curve: curve, displayMode: _mode, cursorMode: _cursor);

  Widget _responseChart(MeasurementCurve curve) => Semantics(
    label: tr('Room response chart'),
    child: RtaPlot(
      theme: t,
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
      cursorMode: _cursor,
      diffCurveAId: engine.diffCurveAId,
      diffCurveBId: engine.diffCurveBId,
      unreliableCurve: widget.billing.isPro && engine.settings.shadeUnreliable ? curve : null,
      onLegendMoved: (at) =>
          engine.updateSettings(engine.settings.copyWith(legendX: at.dx, legendY: at.dy)),
    ),
  );

  Widget _responseView(MeasurementCurve curve) {
    final r = DspEngine.analyzeRoomResponse(curve);
    return _chartWithNumbers(
      curve,
      _responseChart(curve),
      TileGrid(
        children: [
          ValueTile(
            theme: t,
            label: tr('Evenness'),
            value: '±${r.flatnessDb.toStringAsFixed(1)} dB',
            help: tr(
              'How far the level swings between 200 Hz and 10 kHz. Smaller is more even. Many untreated rooms are around ±6 to ±10 dB.',
            ),
          ),
          ValueTile(
            theme: t,
            label: tr('Bass down to'),
            value: '${r.lowExtHz.round()} Hz',
            help: tr(
              'The lowest tone that stays within 3 dB of the average level. A phone microphone hears deep bass poorly, so use a measurement microphone for bass.',
            ),
          ),
          ValueTile(
            theme: t,
            label: tr('Bass peak'),
            value:
                '${r.worstModeHz.round()} Hz ${r.worstModeDb >= 0 ? '+' : ''}${r.worstModeDb.round()}',
            help: tr(
              'The strongest bass tone between 30 and 300 Hz, and how far it is above the average in dB. Room walls often cause this. Moving the speaker or seat can reduce it.',
            ),
          ),
        ],
      ),
      74,
    );
  }

  Widget _echoView(MeasurementCurve curve) {
    if (_numbers?.curve != curve) _numbers = ImpulseNumbers(theme: t, curve: curve);
    return _chartWithNumbers(curve, _impulse(curve), _numbers!, 146);
  }

  /// Kept between live updates, because working out the first echo takes time.
  ImpulseNumbers? _numbers;

  /// The chart fills the space above the numbers. On a small phone the chart
  /// keeps a useful height and the page scrolls.
  Widget _chartWithNumbers(
    MeasurementCurve curve,
    Widget chart,
    Widget numbers,
    double numbersHeight,
  ) {
    if (_short) return chart;
    return LayoutBuilder(
      builder: (context, space) => SingleChildScrollView(
        child: Column(
          children: [
            _curveHeader(curve),
            SizedBox(height: math.max(190, space.maxHeight - numbersHeight - 62), child: chart),
            Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: numbers),
          ],
        ),
      ),
    );
  }

  Widget _controls() {
    final running = engine.sweepRunning;
    final s = engine.settings;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (running) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    engine.sweepProgress < 0.1
                        ? tr('Listening to the room…')
                        : tr('Playing the sweep. Keep quiet…'),
                    style: TextStyle(color: t.textPrimary, fontSize: 14),
                  ),
                ),
                TextButton(onPressed: engine.cancelSweep, child: Text(tr('Stop'))),
              ],
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: engine.sweepProgress,
                minHeight: 6,
                semanticsLabel: tr('Sweep progress'),
                backgroundColor: t.surfaceElevated,
                valueColor: AlwaysStoppedAnimation(t.primary),
              ),
            ),
            const SizedBox(height: 8),
          ] else ...[
            if (_short)
              Row(
                children: [
                  Expanded(child: _choices()),
                  const SizedBox(width: 8),
                  _measureButton(),
                ],
              )
            else ...[
              _choices(),
              const SizedBox(height: 4),
              _measureButton(),
            ],
          ],
        ],
      ),
    );
  }

  Widget _choices() {
    final s = engine.settings;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _menu<OutputChannel>(
            Icons.speaker_rounded,
            tr('Speaker'),
            OutputChannel.values,
            s.sweepChannel,
            channelLabel,
            (v) => engine.updateSettings(s.copyWith(sweepChannel: v)),
          ),
          const SizedBox(width: 6),
          _menu<double>(
            Icons.timer_outlined,
            tr('Length'),
            const [1, 2, 3, 5, 10],
            s.sweepDurationSec,
            (v) => '${v.round()} s',
            (v) => engine.updateSettings(s.copyWith(sweepDurationSec: v)),
          ),
          if (engine.activeImpulseCurve != null) ...[
            const SizedBox(width: 6),
            AppChip(
              theme: t,
              icon: Icons.fullscreen_rounded,
              label: tr('Full screen'),
              onTap: widget.onFullChart,
            ),
            const SizedBox(width: 6),
            AppChip(
              theme: t,
              icon: Icons.touch_app_rounded,
              label: tr('Read values'),
              selected: _cursor,
              onTap: () => setState(() => _cursor = !_cursor),
            ),
            if (!_echoes) ...[
              const SizedBox(width: 6),
              AppChip(
                theme: t,
                icon: widget.billing.isPro ? Icons.gradient_rounded : Icons.lock_outline_rounded,
                label: tr('Shade uncertain parts'),
                selected: widget.billing.isPro && s.shadeUnreliable,
                onTap: _toggleShading,
              ),
            ],
            if (_echoes) ...[
              const SizedBox(width: 6),
              AppChip(
                theme: t,
                icon: Icons.stacked_bar_chart_rounded,
                label: tr('Echo time by pitch'),
                onTap: () => openPage<void>(
                  context,
                  EchoBandsPage(theme: t, curve: engine.activeImpulseCurve!),
                ),
              ),
              const SizedBox(width: 6),
              AppChip(
                theme: t,
                icon: Icons.show_chart_rounded,
                label: tr('Waveform'),
                selected: _mode == ImpulseDisplayMode.linear,
                onTap: () => setState(
                  () => _mode = _mode == ImpulseDisplayMode.linear
                      ? ImpulseDisplayMode.etcDb
                      : ImpulseDisplayMode.linear,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _measureButton() => SizedBox(
    width: _short ? null : double.infinity,
    height: 50,
    child: FilledButton.icon(
      onPressed: _measure,
      icon: const Icon(Icons.play_arrow_rounded),
      label: Text(
        engine.settings.useDemoMode ? tr('Run a demo sweep') : tr('Play sweep and measure'),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );

  Widget _menu<T>(
    IconData icon,
    String title,
    List<T> values,
    T selected,
    String Function(T) label,
    ValueChanged<T> onSelected,
  ) => PopupMenuButton<T>(
    tooltip: title,
    initialValue: selected,
    onSelected: onSelected,
    itemBuilder: (_) => [for (final v in values) PopupMenuItem(value: v, child: Text(label(v)))],
    child: IgnorePointer(
      child: AppChip(theme: t, icon: icon, label: '$title: ${label(selected)}', onTap: () {}),
    ),
  );
}
