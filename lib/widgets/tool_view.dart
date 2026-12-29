import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tonebench/dsp/acoustics_lab.dart';
import 'package:tonebench/dsp/audio_clip.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/dsp/peq_optimizer.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/measurements_page.dart' show targetLabel;
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/clip_service.dart';
import 'package:tonebench/services/export_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/response_chart.dart';
import 'package:tonebench/widgets/ui_kit.dart';

enum LabTool {
  roomModes(
    'Room resonances',
    'Find the bass tones your room exaggerates',
    Icons.meeting_room_outlined,
  ),
  rpm('Engine and fan speed', 'Estimate RPM from the sound', Icons.cyclone_rounded),
  distortion('Distortion', 'See overtones a speaker adds to a test tone', Icons.blur_on_rounded),
  bands('31 bands', 'Read the level of each third of an octave', Icons.table_rows_outlined),
  noiseLog('Noise log', 'Record loudness over time', Icons.history_rounded),
  autoEq('Automatic EQ', 'Turn a sweep into filter settings', Icons.auto_fix_high_rounded),
  audioFile('Audio file', 'Check a recording or a song', Icons.audio_file_outlined);

  const LabTool(this.title, this.description, this.icon);
  final String title;
  final String description;
  final IconData icon;

  bool get needsPro => this == autoEq || this == audioFile;
  bool get usesLiveSound => this == rpm || this == distortion || this == bands || this == noiseLog;
}

class ToolView extends StatelessWidget {
  const ToolView({
    super.key,
    required this.engine,
    required this.logger,
    required this.theme,
    required this.tool,
  });

  final AudioEngine engine;
  final SessionLogger logger;
  final StudioThemePreset theme;
  final LabTool tool;

  @override
  Widget build(BuildContext context) => switch (tool) {
    LabTool.roomModes => _RoomModes(engine, theme),
    LabTool.rpm => _Rpm(engine, theme),
    LabTool.distortion => _Distortion(engine, theme),
    LabTool.bands => _Bands(engine, theme),
    LabTool.noiseLog => _NoiseLog(logger, theme),
    LabTool.autoEq => _AutoEq(engine, theme),
    LabTool.audioFile => _AudioFile(engine, theme),
  };
}

TextStyle _body(StudioThemePreset t) =>
    TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4);

TextStyle _number(StudioThemePreset t, {Color? color, double size = 14}) => AppThemes.monoStyle
    .copyWith(color: color ?? t.textPrimary, fontSize: size, fontWeight: FontWeight.w700);

Future<void> _share(BuildContext context, Future<bool> sharing) async {
  if (!await sharing && context.mounted) {
    showMessage(context, tr('The file could not be shared. Please try again.'));
  }
}

class _RoomModes extends StatefulWidget {
  const _RoomModes(this.engine, this.t);
  final AudioEngine engine;
  final StudioThemePreset t;

  @override
  State<_RoomModes> createState() => _RoomModesState();
}

class _RoomModesState extends State<_RoomModes> {
  bool _feet = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final engine = widget.engine;
    final s = engine.settings;
    final modes = AcousticsLab.computeRoomModes(
      lengthM: s.roomLengthM,
      widthM: s.roomWidthM,
      heightM: s.roomHeightM,
      maxFreqHz: 200,
    );
    String size(double m) =>
        _feet ? '${(m * 3.28084).toStringAsFixed(1)} ft' : '${m.toStringAsFixed(1)} m';
    Widget dimension(String label, double value, double max, ValueChanged<double> set) => Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: TextStyle(color: t.textPrimary, fontSize: 15)),
            ),
            Text(size(value), style: _number(t, color: t.primary)),
          ],
        ),
        Slider(
          value: value.clamp(2.0, max),
          min: 2,
          max: max,
          semanticFormatterCallback: (v) => '$label ${size(v)}',
          onChanged: set,
        ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          tr(
            'Walls make some bass tones louder in one spot and weaker in another. Enter your room size to see which ones.',
          ),
          style: _body(t),
        ),
        const SizedBox(height: 14),
        AppCard(
          theme: t,
          child: Column(
            children: [
              ChoiceRow<bool>(
                theme: t,
                values: const [false, true],
                selected: _feet,
                label: (v) => v ? tr('Feet') : tr('Metres'),
                fill: true,
                onChanged: (v) => setState(() => _feet = v),
              ),
              const SizedBox(height: 10),
              dimension(
                tr('Length'),
                s.roomLengthM,
                15,
                (v) => engine.updateSettings(s.copyWith(roomLengthM: v)),
              ),
              dimension(
                tr('Width'),
                s.roomWidthM,
                12,
                (v) => engine.updateSettings(s.copyWith(roomWidthM: v)),
              ),
              dimension(
                tr('Height'),
                s.roomHeightM,
                6,
                (v) => engine.updateSettings(s.copyWith(roomHeightM: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Mark them on the charts')),
                value: s.showRoomModeOverlay,
                onChanged: (v) => engine.updateSettings(s.copyWith(showRoomModeOverlay: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppCard(
          theme: t,
          child: Text(
            tr(
              'Try placing your seat about {distance} from the front or back wall. It is a common starting point for even bass.',
              {'distance': size(s.roomLengthM * 0.38)},
            ),
            style: _body(t),
          ),
        ),
        SectionTitle(tr('Bass tones to watch'), theme: t),
        for (final m in modes.take(16))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text('${m.frequencyHz.toStringAsFixed(1)} Hz', style: _number(t)),
                ),
                Expanded(
                  child: Text(
                    switch (m.type) {
                      RoomModeType.axial => switch ((m.nx > 0, m.ny > 0)) {
                        (true, _) => tr('Strong, along the length'),
                        (_, true) => tr('Strong, across the width'),
                        _ => tr('Strong, floor to ceiling'),
                      },
                      RoomModeType.tangential => tr('Medium'),
                      RoomModeType.oblique => tr('Weak'),
                    },
                    style: TextStyle(
                      color: m.type == RoomModeType.axial ? t.warning : t.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Sound pulses in one turn of the shaft, for the most common machines.
class _Machine {
  const _Machine(this.pulsesPerTurn, this.cylinders);
  final double pulsesPerTurn;
  final int? cylinders;
}

class _Rpm extends StatefulWidget {
  const _Rpm(this.engine, this.t);
  final AudioEngine engine;
  final StudioThemePreset t;

  @override
  State<_Rpm> createState() => _RpmState();
}

class _RpmState extends State<_Rpm> {
  bool _fourStroke = true;
  int _count = 4;

  /// A four-stroke cylinder fires once every two turns.
  _Machine get _machine => _Machine(_fourStroke ? _count / 2 : _count.toDouble(), _count);

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final hz = widget.engine.dominantPeak.frequency;
    final rpm = hz * 60 / _machine.pulsesPerTurn;
    final steady = hz >= 20 && widget.engine.dominantPeak.magnitudeDb > -90;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          theme: t,
          child: Column(
            children: [
              FittedBox(
                child: Text(
                  steady ? '${rpm.round()}' : '–',
                  style: _number(t, color: t.primary, size: 60),
                ),
              ),
              Text(tr('turns per minute (RPM)'), style: _body(t)),
              const SizedBox(height: 6),
              Text(
                steady
                    ? tr('From the strongest tone, {hz}', {
                        'hz': widget.engine.dominantPeak.formattedFreq,
                      })
                    : tr('Hold the phone near the machine'),
                style: _body(t),
              ),
            ],
          ),
        ),
        SectionTitle(tr('What are you measuring?'), theme: t),
        ChoiceRow<bool>(
          theme: t,
          values: const [true, false],
          selected: _fourStroke,
          label: (v) => v ? tr('Four-stroke engine') : tr('Fan or motor'),
          onChanged: (v) => setState(() {
            _fourStroke = v;
            _count = v ? 4 : 3;
          }),
        ),
        SectionTitle(
          _fourStroke ? tr('Cylinders') : tr('Fan blades (1 for a plain motor)'),
          theme: t,
        ),
        ChoiceRow<int>(
          theme: t,
          values: _fourStroke ? const [1, 2, 3, 4, 5, 6, 8] : const [1, 2, 3, 4, 5, 6, 7, 9],
          selected: _count,
          label: (n) => '$n',
          onChanged: (n) => setState(() => _count = n),
        ),
        const SizedBox(height: 16),
        Text(
          tr(
            'This is an estimate. If it is exactly two or three times too high or too low, the strongest tone is an overtone. Do not rely on it for safety, and keep clear of moving parts.',
          ),
          style: _body(t),
        ),
      ],
    );
  }
}

class _Distortion extends StatelessWidget {
  const _Distortion(this.engine, this.t);
  final AudioEngine engine;
  final StudioThemePreset t;

  @override
  Widget build(BuildContext context) {
    final thd = engine.thdResult;
    final heard = thd.fundamentalHz >= 20;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          tr(
            'Play a sine tone from the Generator through your speaker. The overtones below are what the speaker, the room and the phone add.',
          ),
          style: _body(t),
        ),
        const SizedBox(height: 14),
        TileGrid(
          children: [
            ValueTile(
              theme: t,
              label: tr('Distortion'),
              value: heard ? '${thd.thdPercent.toStringAsFixed(2)}%' : '–',
              help: tr(
                'THD: how strong the overtones are compared with the tone. Under 1% is hard to hear. The phone microphone also adds some of its own.',
              ),
            ),
            ValueTile(
              theme: t,
              label: tr('Tone'),
              value: heard ? '${thd.fundamentalHz.toStringAsFixed(1)} Hz' : '–',
            ),
            ValueTile(
              theme: t,
              label: tr('Clean range'),
              value: heard ? '${thd.sinadDb.toStringAsFixed(0)} dB' : '–',
              help: tr(
                'SINAD: how far the tone stands above its overtones and the noise together. Higher is cleaner.',
              ),
            ),
          ],
        ),
        SectionTitle(tr('Overtones'), theme: t),
        for (int i = 0; i < thd.harmonicLevelsDb.length; i++)
          _LevelRow(
            theme: t,
            label: heard ? '${(thd.fundamentalHz * (i + 2)).round()} Hz' : '×${i + 2}',
            value: '${thd.harmonicLevelsDb[i].toStringAsFixed(0)} dB',
            fraction: (thd.harmonicLevelsDb[i] + 90) / 90,
          ),
      ],
    );
  }
}

class _Bands extends StatelessWidget {
  const _Bands(this.engine, this.t);
  final AudioEngine engine;
  final StudioThemePreset t;

  @override
  Widget build(BuildContext context) {
    final fftSize = (engine.slowDb.length - 1) * 2;
    final bands = DspEngine.computeThirdOctaveBands(engine.slowDb, AudioEngine.sampleRate, fftSize);
    final centers = DspEngine.thirdOctaveCenters;
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: centers.length,
      itemBuilder: (_, i) {
        final f = centers[i];
        return _LevelRow(
          theme: t,
          label: f >= 1000
              ? '${(f / 1000).toStringAsFixed(f % 1000 == 0 ? 0 : 2).replaceFirst(RegExp(r'0$'), f % 1000 == 0 ? '0' : '')} kHz'
              : '${f % 1 == 0 ? f.round() : f} Hz',
          value: '${bands[i].toStringAsFixed(0)} dB',
          fraction: (bands[i] + 110) / 110,
        );
      },
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({
    required this.theme,
    required this.label,
    required this.value,
    required this.fraction,
  });

  final StudioThemePreset theme;
  final String label;
  final String value;
  final double fraction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: MergeSemantics(
      child: Row(
        children: [
          SizedBox(width: 76, child: Text(label, style: _number(theme, size: 13))),
          Expanded(
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction.clamp(0.0, 1.0),
                  minHeight: 12,
                  backgroundColor: theme.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation(theme.primary),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 68,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: _number(theme, color: theme.textSecondary, size: 13),
            ),
          ),
        ],
      ),
    ),
  );
}

class _NoiseLog extends StatelessWidget {
  const _NoiseLog(this.logger, this.t);
  final SessionLogger logger;
  final StudioThemePreset t;

  static String _length(double sec) {
    final s = sec.round();
    return s >= 3600
        ? '${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}'
        : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: logger,
    builder: (context, _) {
      final on = logger.isRecording;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            tr(
              'Saves the loudness once a second. Only numbers are saved, not the sound. Keep ToneBench open while it runs.',
            ),
            style: _body(t),
          ),
          const SizedBox(height: 14),
          AppCard(
            theme: t,
            accent: on ? t.danger : null,
            child: Column(
              children: [
                if (on)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(_length(logger.activeDurationSec), style: _number(t, size: 34)),
                  ),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: on ? logger.stopAndSave : logger.startSession,
                    icon: Icon(on ? Icons.stop_rounded : Icons.fiber_manual_record_rounded),
                    label: Text(on ? tr('Stop and save') : tr('Start noise log')),
                  ),
                ),
              ],
            ),
          ),
          SectionTitle(tr('Saved logs'), theme: t),
          if (logger.sessions.isEmpty) Text(tr('Nothing saved here yet'), style: _body(t)),
          for (final s in logger.sessions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                theme: t,
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: TextStyle(
                              color: t.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            tr('{time} long. Average {avg} dB, highest {max} dB', {
                              'time': _length(s.durationSec),
                              'avg': s.laeqDb.round(),
                              'max': s.maxDb.round(),
                            }),
                            style: _body(t),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Share values (CSV)'),
                      onPressed: () => _share(context, logger.exportSessionCsv(s)),
                      icon: Icon(Icons.ios_share_rounded, color: t.primary),
                    ),
                    IconButton(
                      tooltip: tr('Delete'),
                      onPressed: () => logger.deleteSession(s.id),
                      icon: Icon(Icons.delete_outline_rounded, color: t.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _AutoEq extends StatelessWidget {
  const _AutoEq(this.engine, this.t);
  final AudioEngine engine;
  final StudioThemePreset t;

  Future<void> _shareConvolution(BuildContext context, List<PeqFilterBand> bands) async {
    final rate = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  tr('Choose the sample rate of your music. Most music is 44.1 kHz.'),
                  style: _body(t),
                ),
              ),
              for (final (hz, label) in [(44100, '44.1 kHz'), (48000, '48 kHz'), (96000, '96 kHz')])
                ListTile(title: Text(label), onTap: () => Navigator.pop(ctx, hz)),
            ],
          ),
        ),
      ),
    );
    if (rate == null || !context.mounted) return;
    await _share(
      context,
      ExportService.shareBytes(
        PeqOptimizer.convolutionWav(bands, sampleRate: rate),
        'tonebench_filter_$rate.wav',
        'audio/wav',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final curve = engine.activeImpulseCurve;
    if (curve == null) {
      return EmptyState(
        theme: t,
        icon: Icons.speaker_rounded,
        title: tr('Measure your room first'),
        message: tr('Play a sweep in Room, then come back here.'),
      );
    }
    final target = engine.settings.targetCurve;
    final bands = PeqOptimizer.computeAutoPeq(curve: curve, target: target);
    final text = PeqOptimizer.formatEqualizerApoConfig(curve.name, bands);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (curve.isDemo) ...[
          Text(
            tr('Includes demo data that does not describe a real room.'),
            style: TextStyle(color: t.warning, fontSize: 14),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          tr('Enter these in your equalizer to even out {name} between 30 and 600 Hz.', {
            'name': curve.name,
          }),
          style: _body(t),
        ),
        const SizedBox(height: 4),
        Text(
          tr('Target line: {name}', {
            'name': target == TargetCurveType.none
                ? targetLabel(TargetCurveType.flat)
                : targetLabel(target),
          }),
          style: _body(t),
        ),
        const SizedBox(height: 14),
        if (bands.isEmpty)
          Text(
            tr('No correction needed. The bass is already even.'),
            style: TextStyle(color: t.textPrimary, fontSize: 16, fontWeight: FontWeight.w600),
          )
        else ...[
          AppCard(
            theme: t,
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  children: [
                    for (final h in [tr('Frequency'), tr('Change'), tr('Q (width)')])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(h, style: TextStyle(color: t.textSecondary, fontSize: 13)),
                      ),
                  ],
                ),
                for (final b in bands)
                  TableRow(
                    children: [
                      for (final v in [
                        '${b.frequencyHz.round()} Hz',
                        '${b.gainDb >= 0 ? '+' : ''}${b.gainDb.toStringAsFixed(1)} dB',
                        b.q.toStringAsFixed(1),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(v, style: _number(t)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              AppChip(
                theme: t,
                icon: Icons.copy_rounded,
                label: tr('Copy'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) showMessage(context, tr('Copied.'));
                },
              ),
              AppChip(
                theme: t,
                icon: Icons.ios_share_rounded,
                label: tr('Share for Equalizer APO'),
                onTap: () => _share(
                  context,
                  ExportService.shareBytes(
                    Uint8List.fromList(utf8.encode(text)),
                    'tonebench_eq.txt',
                    'text/plain',
                  ),
                ),
              ),
              AppChip(
                theme: t,
                icon: Icons.waves_rounded,
                label: tr('Share for convolution players'),
                onTap: () => _shareConvolution(context, bands),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Text(
          tr(
            'Parts of the sweep that were close to the room noise are left alone. Measure again afterwards to check the result.',
          ),
          style: _body(t),
        ),
      ],
    );
  }
}

class _AudioFile extends StatefulWidget {
  const _AudioFile(this.engine, this.t);
  final AudioEngine engine;
  final StudioThemePreset t;

  @override
  State<_AudioFile> createState() => _AudioFileState();
}

class _AudioFileState extends State<_AudioFile> {
  AudioClip? _clip;
  ClipSummary? _summary;
  bool _busy = false;
  bool _failed = false;

  Future<void> _open() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final clip = await ClipService.pick();
      if (clip != null) {
        _summary = clip.summarize();
        _clip = clip;
      }
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _replay() async {
    Navigator.of(context).popUntil((r) => r.isFirst);
    await widget.engine.openClip(_clip!);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final clip = _clip;
    final info = _summary;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          tr(
            'Open an MP3, M4A, FLAC, OGG or WAV file. Up to {n} minutes are read, and the file stays on your phone.',
            {'n': ClipService.maxSeconds ~/ 60},
          ),
          style: _body(t),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            onPressed: _busy ? null : _open,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open_rounded),
            label: Text(clip == null ? tr('Choose a file') : tr('Choose another file')),
          ),
        ),
        if (_failed) ...[
          const SizedBox(height: 12),
          Text(
            tr(
              'This file could not be read. It may be damaged, protected or in a format your phone does not support.',
            ),
            style: TextStyle(color: t.danger, fontSize: 14, height: 1.4),
          ),
        ],
        if (clip != null && info != null) ...[
          SectionTitle(clip.name, theme: t),
          TileGrid(
            children: [
              ValueTile(
                theme: t,
                label: tr('Length'),
                value:
                    '${clip.durationSec ~/ 60}:'
                    '${(clip.durationSec % 60).floor().toString().padLeft(2, '0')}',
              ),
              ValueTile(
                theme: t,
                label: tr('Average level'),
                value: '${info.levelDb.toStringAsFixed(1)} dB',
                help: tr('0 dB is the loudest a file can hold, so levels are below zero.'),
              ),
              ValueTile(
                theme: t,
                label: tr('Peak'),
                value: '${info.peakDb.toStringAsFixed(1)} dB',
                color: info.peakDb > -0.1 ? t.warning : null,
                help: tr('Close to 0 dB can mean the recording was too loud and is distorted.'),
              ),
              ValueTile(theme: t, label: tr('Strongest tone'), value: info.strongest.formattedFreq),
              ValueTile(theme: t, label: tr('Note'), value: info.strongest.noteLabel),
            ],
          ),
          SectionTitle(tr('Average spectrum'), theme: t),
          _chart(t, info),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _replay,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(tr('Play it on the live charts')),
            ),
          ),
        ],
      ],
    );
  }

  Widget _chart(StudioThemePreset t, ClipSummary info) {
    final line = ChartLine(info.frequencies, info.spectrumDb, t.fastLine);
    final (lo, hi) = ResponseChartPainter.rangeFor([line]);
    return Semantics(
      label: tr('Average spectrum'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CustomPaint(
          size: Size(double.infinity, math.min(240, MediaQuery.sizeOf(context).width * 0.6)),
          painter: ResponseChartPainter(
            lines: [line],
            colors: ChartColors.of(t),
            minDb: lo,
            maxDb: hi,
          ),
        ),
      ),
    );
  }
}
