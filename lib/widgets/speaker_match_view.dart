import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/noise_stats.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

/// What to change so that both speakers are equally loud.
class SpeakerMatch {
  const SpeakerMatch({required this.leftDb, required this.rightDb});

  final double leftDb;
  final double rightDb;

  static const double equalWithinDb = 0.5;

  double get difference => (leftDb - rightDb).abs();
  bool get equal => difference < equalWithinDb;
  bool get leftIsLouder => leftDb > rightDb;

  /// A speaker must stand this far above the room to be measured.
  static const double neededAboveRoomDb = 10;
  static bool loudEnough(double speakerDb, double roomDb) =>
      speakerDb - roomDb >= neededAboveRoomDb;
}

/// Plays noise from each speaker in turn and compares how loud they are.
class SpeakerMatchView extends StatefulWidget {
  const SpeakerMatchView({super.key, required this.engine, required this.theme});

  final AudioEngine engine;
  final StudioThemePreset theme;

  @override
  State<SpeakerMatchView> createState() => _SpeakerMatchViewState();
}

enum _Stage { room, left, right }

class _SpeakerMatchViewState extends State<SpeakerMatchView> {
  static const _settle = Duration(milliseconds: 1200);
  static const _roomTime = Duration(seconds: 2);
  static const _speakerTime = Duration(seconds: 4);
  static const _sample = Duration(milliseconds: 100);

  _Stage? _stage;
  double? _left;
  double? _right;
  String? _problem;
  int _run = 0;

  AudioEngine get engine => widget.engine;

  /// What the generator was set to before this tool used it.
  (GeneratorSourceType, OutputChannel)? _before;

  @override
  void dispose() {
    _run++;
    unawaited(_giveBack());
    super.dispose();
  }

  /// Silences the noise and puts the generator back as it was.
  Future<void> _giveBack() async {
    final before = _before;
    if (before == null) return;
    if (engine.generatorPlaying) await engine.toggleGenerator();
    await engine.setGeneratorConfig(source: before.$1, channel: before.$2);
    _before = null;
  }

  bool _current(int run) => mounted && run == _run;

  /// The average level for [time], or null when the run was stopped.
  Future<double?> _listen(int run, Duration time) async {
    final spans = <LevelSpan>[];
    final watch = Stopwatch()..start();
    while (watch.elapsed < time) {
      await Future<void>.delayed(_sample);
      if (!_current(run)) return null;
      spans.add(LevelSpan(startSec: 0, seconds: 1, db: engine.splFast));
    }
    return NoiseStats.of(spans).leqDb;
  }

  Future<double?> _speaker(int run, OutputChannel channel) async {
    await engine.setGeneratorConfig(source: GeneratorSourceType.pinkNoise, channel: channel);
    if (!_current(run)) return null;
    if (!engine.generatorPlaying) await engine.toggleGenerator();
    if (!_current(run)) {
      // Stopped while the noise was starting: it must not play on.
      if ((!mounted || _stage == null) && engine.generatorPlaying) await engine.toggleGenerator();
      return null;
    }
    await Future<void>.delayed(_settle);
    return _current(run) ? _listen(run, _speakerTime) : null;
  }

  Future<void> _measure() async {
    if (engine.isDemoActive) {
      showMessage(context, tr('Turn on the microphone to record.'));
      return;
    }
    final run = ++_run;
    await _giveBack();
    if (engine.generatorPlaying) await engine.toggleGenerator();
    if (!_current(run)) return;
    _before = (engine.generatorSource, engine.generatorChannel);
    setState(() {
      _stage = _Stage.room;
      _left = _right = null;
      _problem = null;
    });
    await Future<void>.delayed(_settle);
    final room = _current(run) ? await _listen(run, _roomTime) : null;
    if (_current(run)) setState(() => _stage = _Stage.left);
    final left = room == null ? null : await _speaker(run, OutputChannel.left);
    if (_current(run)) setState(() => _stage = _Stage.right);
    final right = left == null ? null : await _speaker(run, OutputChannel.right);
    if (!_current(run)) return;
    await _giveBack();
    if (!_current(run)) return;
    setState(() {
      _stage = null;
      if (room == null || left == null || right == null) return;
      if (!SpeakerMatch.loudEnough(math.min(left, right), room)) {
        _problem = tr('The speakers were too quiet to compare. Turn them up and try again.');
        return;
      }
      _left = left;
      _right = right;
    });
  }

  Future<void> _stop() async {
    _run++;
    setState(() => _stage = null);
    await _giveBack();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final left = _left, right = _right;
    final match = left == null || right == null ? null : SpeakerMatch(leftDb: left, rightDb: right);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          tr(
            'Put the phone where you listen. Each speaker plays noise in turn, and ToneBench tells you which one to turn down.',
          ),
          style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 14),
        AppCard(
          theme: t,
          accent: match != null && match.equal ? t.success : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _side(t, tr('Left'), _left, _stage == _Stage.left)),
                  const SizedBox(width: 12),
                  Expanded(child: _side(t, tr('Right'), _right, _stage == _Stage.right)),
                ],
              ),
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  _message(match),
                  style: TextStyle(
                    color: _problem != null ? t.warning : t.textPrimary,
                    fontSize: 17,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _stage != null ? _stop : (engine.sweepRunning ? null : _measure),
                  icon: Icon(_stage != null ? Icons.stop_rounded : Icons.play_arrow_rounded),
                  label: Text(_stage != null ? tr('Stop') : tr('Compare speakers')),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          tr('Some Bluetooth speakers play both sides together. They cannot be compared this way.'),
          style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.4),
        ),
      ],
    );
  }

  String _message(SpeakerMatch? m) {
    if (_problem != null) return _problem!;
    return switch (_stage) {
      _Stage.room => tr('Listening to the room…'),
      _Stage.left => tr('Playing the left speaker…'),
      _Stage.right => tr('Playing the right speaker…'),
      null when m == null => tr('Start at a low volume, and keep the room quiet.'),
      null when m!.equal => tr('Both speakers are equally loud.'),
      null when m!.leftIsLouder => tr('Turn the left speaker down by {n} dB.', {
        'n': m.difference.toStringAsFixed(1),
      }),
      null => tr('Turn the right speaker down by {n} dB.', {'n': m!.difference.toStringAsFixed(1)}),
    };
  }

  Widget _side(StudioThemePreset t, String name, double? db, bool playing) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: t.plotBackground,
      borderRadius: BorderRadius.circular(AppRadius.control),
      border: Border.all(color: playing ? t.primary : Colors.transparent, width: 2),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.speaker_rounded, color: playing ? t.primary : t.textSecondary, size: 30),
        const SizedBox(height: 10),
        Text(name, style: TextStyle(color: t.textSecondary, fontSize: 14)),
        FittedBox(
          child: Text(
            db == null ? '–' : '${db.toStringAsFixed(1)} dB',
            style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 26),
          ),
        ),
      ],
    ),
  );
}
