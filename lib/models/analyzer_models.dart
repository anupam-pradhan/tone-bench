import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

enum AnalyzerMode {
  rta('RTA', Icons.show_chart_rounded),
  spectrogram('Waterfall', Icons.waves_rounded),
  scope('Scope', Icons.ssid_chart_rounded),
  sweep('Sweep', Icons.graphic_eq_rounded),
  impulse('Impulse', Icons.timeline_rounded),
  meter('Meter', Icons.speed_rounded),
  lab('Lab', Icons.science_rounded);

  const AnalyzerMode(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum WindowType {
  hann('Hann'),
  hamming('Hamming'),
  blackmanHarris('Blackman-Harris'),
  flatTop('Flat-Top'),
  rectangular('Rect');

  const WindowType(this.label);
  final String label;
}

enum FrequencyWeighting {
  z('Z (Flat)'),
  a('A-Weighted'),
  c('C-Weighted');

  const FrequencyWeighting(this.label);
  final String label;
}

enum FrequencyScale {
  logarithmic('Log'),
  linear('Lin');

  const FrequencyScale(this.label);
  final String label;
}

enum OctaveSmoothing {
  off('Off', 0),
  oct48('1/48', 48),
  oct24('1/24', 24),
  oct12('1/12', 12),
  oct6('1/6', 6),
  oct3('1/3', 3),
  oct2('1/2', 2),
  oct1('1/1', 1);

  const OctaveSmoothing(this.label, this.fraction);
  final String label;
  final int fraction;
}

enum PeakHoldMode {
  off('Off'),
  manual('Manual'),
  autoDecay('Auto Decay');

  const PeakHoldMode(this.label);
  final String label;
}

enum RtaDisplayStyle {
  line('Line'),
  bars('1/3 Oct'),
  both('Both');

  const RtaDisplayStyle(this.label);
  final String label;
}

enum ImpulseDisplayMode {
  etcDb('ETC (dB)'),
  linear('Linear');

  const ImpulseDisplayMode(this.label);
  final String label;
}

enum GeneratorSourceType {
  pinkNoise('Pink Noise'),
  whiteNoise('White Noise'),
  brownNoise('Brown Noise'),
  notchedNoise('Notched Noise'),
  polarityPulse('Polarity Pulse'),
  sineTone('Sine'),
  squareTone('Square'),
  triangleTone('Triangle'),
  sawtoothTone('Sawtooth');

  const GeneratorSourceType(this.label);
  final String label;

  bool get isNoise => this == pinkNoise || this == whiteNoise || this == brownNoise;
}

enum OutputChannel {
  both('L+R'),
  left('Left'),
  right('Right');

  const OutputChannel(this.label);
  final String label;
}

enum DemoPreset {
  musicMix('Music Mix', 'Rich broadband audio with bass & transients'),
  pinkNoise('Pink Noise', 'Equal energy per octave (-3 dB/oct)'),
  vocalAcoustic('Vocal + Guitar', 'Harmonics around 220–880 Hz'),
  hvacHum('60 Hz Hum', 'Electrical hum + 120/180 Hz harmonics'),
  testTone1k('1 kHz Tone', 'Clean 1000 Hz sine reference'),
  sweepDemo('Room Sweep', 'Realistic speaker response with room modes');

  const DemoPreset(this.label, this.description);
  final String label;
  final String description;
}

enum TargetCurveType {
  none('None'),
  flat('Flat (0 dB)'),
  harman('Harman Room'),
  xCurve('Cinema X-Curve'),
  custom('Your own');

  const TargetCurveType(this.label);
  final String label;
}

enum LegendPosition {
  topRight('Top Right'),
  topLeft('Top Left'),
  bottomRight('Bottom Right'),
  bottomLeft('Bottom Left'),
  hidden('Hidden');

  const LegendPosition(this.label);
  final String label;
}

class PeakInfo {
  const PeakInfo({
    required this.frequency,
    required this.magnitudeDb,
    required this.noteName,
    required this.octave,
    required this.centsOffset,
  });

  final double frequency;
  final double magnitudeDb;
  final String noteName;
  final int octave;
  final double centsOffset;

  String get noteLabel => frequency >= 16 ? '$noteName$octave' : '--';
  String get formattedFreq => frequency >= 1000
      ? '${(frequency / 1000).toStringAsFixed(2)} kHz'
      : '${frequency.toStringAsFixed(1)} Hz';
}

class AcousticMetrics {
  const AcousticMetrics({
    required this.rt60Ms,
    required this.edtMs,
    required this.c50Db,
    required this.c80Db,
    required this.peakTimeMs,
    required this.peakToFloorDb,
  });

  final double rt60Ms;
  final double edtMs;
  final double c50Db;
  final double c80Db;
  final double peakTimeMs;
  final double peakToFloorDb;
}

class CalibrationProfile {
  CalibrationProfile({
    required this.name,
    required this.frequencies,
    required this.offsetsDb,
    this.sensitivityOffsetDb = 0.0,
  });

  final String name;
  final Float64List frequencies;
  final Float64List offsetsDb;
  final double sensitivityOffsetDb;

  bool get isEmpty => frequencies.isEmpty;

  Map<String, dynamic> toJson() => {
    'name': name,
    'frequencies': frequencies.toList(),
    'offsetsDb': offsetsDb.toList(),
    'sensitivityOffsetDb': sensitivityOffsetDb,
  };

  factory CalibrationProfile.fromJson(Map<String, dynamic> json) {
    return CalibrationProfile(
      name: json['name'] as String? ?? 'Custom',
      frequencies: Float64List.fromList(
        ((json['frequencies'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList(),
      ),
      offsetsDb: Float64List.fromList(
        ((json['offsetsDb'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList(),
      ),
      sensitivityOffsetDb: (json['sensitivityOffsetDb'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// How far a sweep recording can be trusted.
enum SweepQuality {
  good,
  noisy,
  clipped;

  static SweepQuality? byName(String? name) {
    for (final q in values) {
      if (q.name == name) return q;
    }
    return null;
  }
}

/// A group of measurements for one room or speaker.
class MeasurementProject {
  const MeasurementProject({
    required this.id,
    required this.name,
    this.notes = '',
    required this.createdAt,
  });

  final String id;
  final String name;
  final String notes;
  final DateTime createdAt;

  MeasurementProject copyWith({String? name, String? notes}) => MeasurementProject(
    id: id,
    name: name ?? this.name,
    notes: notes ?? this.notes,
    createdAt: createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
  };

  factory MeasurementProject.fromJson(Map<String, dynamic> json) => MeasurementProject(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
  );
}

class MeasurementCurve {
  MeasurementCurve({
    required this.id,
    required this.name,
    required this.timestamp,
    required this.colorValue,
    required this.frequencies,
    required this.magnitudesDb,
    this.impulseResponse,
    this.sampleRate = 48000,
    this.channel = OutputChannel.both,
    this.visible = true,
    this.sourceLabel = sourceSweep,
    this.metrics,
    this.projectId,
    this.quality,
    this.snrDb,
  });

  static const sourceSweep = 'Sweep';
  static const sourceDemo = 'Demo Sweep';
  static const sourceRta = 'RTA';
  static const sourceAverage = 'Average';

  final String id;
  String name;
  final DateTime timestamp;
  int colorValue;
  final Float64List frequencies;
  final Float64List magnitudesDb;
  final Float64List? impulseResponse;
  final int sampleRate;
  final OutputChannel channel;
  bool visible;
  final String sourceLabel;
  final AcousticMetrics? metrics;
  String? projectId;
  final SweepQuality? quality;

  /// How far the sweep stood above the room noise at each frequency, if known.
  final Float64List? snrDb;

  /// Below this the room noise can move the result by more than about 3 dB.
  static const reliableSnrDb = 10.0;

  bool isReliableAt(int point) => snrDb == null || snrDb![point] >= reliableSnrDb;

  Color get color => Color(colorValue);
  bool get isDemo => sourceLabel == sourceDemo;

  /// Sweeps and averages of sweeps share a level reference. Live snapshots do not.
  bool get isResponse => sourceLabel != sourceRta;

  static String _packFloats(Float64List values) {
    final f = Float32List.fromList(values);
    return base64Encode(f.buffer.asUint8List());
  }

  static Float64List _unpackFloats(String packed) {
    final bytes = Uint8List.fromList(base64Decode(packed));
    return Float64List.fromList(bytes.buffer.asFloat32List());
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'timestamp': timestamp.toIso8601String(),
    'colorValue': colorValue,
    'frequencies': frequencies.toList(),
    'magnitudesDb': magnitudesDb.toList(),
    'irPacked': impulseResponse == null ? null : _packFloats(impulseResponse!),
    'projectId': projectId,
    'quality': quality?.name,
    'snrPacked': snrDb == null ? null : _packFloats(snrDb!),
    'sampleRate': sampleRate,
    'channel': channel.name,
    'visible': visible,
    'sourceLabel': sourceLabel,
    'metrics': metrics == null
        ? null
        : {
            'rt60Ms': metrics!.rt60Ms,
            'edtMs': metrics!.edtMs,
            'c50Db': metrics!.c50Db,
            'c80Db': metrics!.c80Db,
            'peakTimeMs': metrics!.peakTimeMs,
            'peakToFloorDb': metrics!.peakToFloorDb,
          },
  };

  factory MeasurementCurve.fromJson(Map<String, dynamic> json) {
    final m = json['metrics'] as Map<String, dynamic>?;
    final irPacked = json['irPacked'] as String?;
    final snrPacked = json['snrPacked'] as String?;
    return MeasurementCurve(
      id: json['id'] as String,
      name: json['name'] as String,
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      colorValue: json['colorValue'] as int? ?? 0xFF00E5FF,
      frequencies: Float64List.fromList(
        (json['frequencies'] as List).map((e) => (e as num).toDouble()).toList(),
      ),
      magnitudesDb: Float64List.fromList(
        (json['magnitudesDb'] as List).map((e) => (e as num).toDouble()).toList(),
      ),
      impulseResponse: irPacked == null ? null : _unpackFloats(irPacked),
      projectId: json['projectId'] as String?,
      quality: SweepQuality.byName(json['quality'] as String?),
      snrDb: snrPacked == null ? null : _unpackFloats(snrPacked),
      sampleRate: json['sampleRate'] as int? ?? 48000,
      channel: OutputChannel.values.firstWhere(
        (c) => c.name == json['channel'],
        orElse: () => OutputChannel.both,
      ),
      visible: json['visible'] as bool? ?? true,
      sourceLabel: json['sourceLabel'] as String? ?? 'Sweep',
      metrics: m == null
          ? null
          : AcousticMetrics(
              rt60Ms: (m['rt60Ms'] as num).toDouble(),
              edtMs: (m['edtMs'] as num).toDouble(),
              c50Db: (m['c50Db'] as num).toDouble(),
              c80Db: (m['c80Db'] as num).toDouble(),
              peakTimeMs: (m['peakTimeMs'] as num).toDouble(),
              peakToFloorDb: (m['peakToFloorDb'] as num).toDouble(),
            ),
    );
  }

  static String encodeList(List<MeasurementCurve> curves) =>
      jsonEncode(curves.map((c) => c.toJson()).toList());

  static List<MeasurementCurve> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded.map((e) => MeasurementCurve.fromJson(e as Map<String, dynamic>)).toList();
  }
}

class AppSettings {
  const AppSettings({
    this.themeId = 'workbench',
    this.colormapId = 'inferno',
    this.fftSize = 4096,
    this.windowType = WindowType.hann,
    this.octaveSmoothing = OctaveSmoothing.oct12,
    this.weighting = FrequencyWeighting.a,
    this.frequencyScale = FrequencyScale.logarithmic,
    this.spectrogramLinear = false,
    this.minDb = -120.0,
    this.maxDb = 0.0,
    this.fastSmoothing = 0.38,
    this.slowSmoothing = 0.90,
    this.showFastLine = true,
    this.showSlowLine = true,
    this.showFill = true,
    this.peakHoldMode = PeakHoldMode.manual,
    this.peakDecayDbPerSec = 6.0,
    this.showSubgrid = true,
    this.showHarmonics = true,
    this.showHumMarkers = false,
    this.labelScale = 1.0,
    this.splCalibrationOffset = 94.0,
    this.autoReleaseMicInBackground = true,
    this.spectrogramAutoDb = true,
    this.spectrogramFloorDb = -100.0,
    this.spectrogramCeilDb = -10.0,
    this.legendPosition = LegendPosition.topRight,
    this.targetCurve = TargetCurveType.none,
    this.sweepDurationSec = 3.0,
    this.sweepChannel = OutputChannel.both,
    this.useDemoMode = false,
    this.demoPreset = DemoPreset.musicMix,
    this.applyMicCalibration = true,
    this.rtaDisplayStyle = RtaDisplayStyle.line,
    this.showSplitWaterfall = true,
    this.hasSeenOnboarding = false,
    this.languageCode = 'en',
    this.roomLengthM = 5.2,
    this.roomWidthM = 4.1,
    this.roomHeightM = 2.7,
    this.showRoomModeOverlay = false,
    this.keepScreenOn = true,
    this.upsideDown = false,
    this.inputDeviceId = '',
    this.activeProjectId = '',
    this.rawMicrophone = true,
    this.legendX,
    this.legendY,
    this.shadeUnreliable = true,
  });

  final String themeId;
  final String colormapId;
  final int fftSize;
  final WindowType windowType;
  final OctaveSmoothing octaveSmoothing;
  final FrequencyWeighting weighting;
  final FrequencyScale frequencyScale;
  final bool spectrogramLinear;
  final double minDb;
  final double maxDb;
  final double fastSmoothing;
  final double slowSmoothing;
  final bool showFastLine;
  final bool showSlowLine;
  final bool showFill;
  final PeakHoldMode peakHoldMode;
  final double peakDecayDbPerSec;
  final bool showSubgrid;
  final bool showHarmonics;
  final bool showHumMarkers;
  final double labelScale;
  final double splCalibrationOffset;
  final bool autoReleaseMicInBackground;
  final bool spectrogramAutoDb;
  final double spectrogramFloorDb;
  final double spectrogramCeilDb;
  final LegendPosition legendPosition;
  final TargetCurveType targetCurve;
  final double sweepDurationSec;
  final OutputChannel sweepChannel;
  final bool useDemoMode;
  final DemoPreset demoPreset;
  final bool applyMicCalibration;
  final RtaDisplayStyle rtaDisplayStyle;
  final bool showSplitWaterfall;
  final bool hasSeenOnboarding;
  final String languageCode;
  final double roomLengthM;
  final double roomWidthM;
  final double roomHeightM;
  final bool showRoomModeOverlay;
  final bool keepScreenOn;

  /// Shows the app turned over, so the microphone can point at the sound.
  final bool upsideDown;

  /// Empty means the phone chooses the microphone.
  final String inputDeviceId;

  /// Empty means new sweeps are not added to a project.
  final String activeProjectId;

  /// Asks Android for sound without gain control or noise reduction.
  final bool rawMicrophone;

  /// Where the chart labels were dragged to, from 0 to 1. Null means the corner
  /// in [legendPosition].
  final double? legendX;
  final double? legendY;

  /// Shades the parts of a sweep that the room noise makes uncertain.
  final bool shadeUnreliable;

  /// Puts the chart labels back in a corner.
  AppSettings withLegendCorner(LegendPosition position) => AppSettings.fromJson(
    toJson()
      ..['legendPosition'] = position.name
      ..['legendX'] = null
      ..['legendY'] = null,
  );

  AppSettings copyWith({
    String? themeId,
    String? colormapId,
    int? fftSize,
    WindowType? windowType,
    OctaveSmoothing? octaveSmoothing,
    FrequencyWeighting? weighting,
    FrequencyScale? frequencyScale,
    bool? spectrogramLinear,
    double? minDb,
    double? maxDb,
    double? fastSmoothing,
    double? slowSmoothing,
    bool? showFastLine,
    bool? showSlowLine,
    bool? showFill,
    PeakHoldMode? peakHoldMode,
    double? peakDecayDbPerSec,
    bool? showSubgrid,
    bool? showHarmonics,
    bool? showHumMarkers,
    double? labelScale,
    double? splCalibrationOffset,
    bool? autoReleaseMicInBackground,
    bool? spectrogramAutoDb,
    double? spectrogramFloorDb,
    double? spectrogramCeilDb,
    LegendPosition? legendPosition,
    TargetCurveType? targetCurve,
    double? sweepDurationSec,
    OutputChannel? sweepChannel,
    bool? useDemoMode,
    DemoPreset? demoPreset,
    bool? applyMicCalibration,
    RtaDisplayStyle? rtaDisplayStyle,
    bool? showSplitWaterfall,
    bool? hasSeenOnboarding,
    String? languageCode,
    double? roomLengthM,
    double? roomWidthM,
    double? roomHeightM,
    bool? showRoomModeOverlay,
    bool? keepScreenOn,
    bool? upsideDown,
    String? inputDeviceId,
    String? activeProjectId,
    bool? rawMicrophone,
    double? legendX,
    double? legendY,
    bool? shadeUnreliable,
  }) {
    return AppSettings(
      themeId: themeId ?? this.themeId,
      colormapId: colormapId ?? this.colormapId,
      fftSize: fftSize ?? this.fftSize,
      windowType: windowType ?? this.windowType,
      octaveSmoothing: octaveSmoothing ?? this.octaveSmoothing,
      weighting: weighting ?? this.weighting,
      frequencyScale: frequencyScale ?? this.frequencyScale,
      spectrogramLinear: spectrogramLinear ?? this.spectrogramLinear,
      minDb: minDb ?? this.minDb,
      maxDb: maxDb ?? this.maxDb,
      fastSmoothing: fastSmoothing ?? this.fastSmoothing,
      slowSmoothing: slowSmoothing ?? this.slowSmoothing,
      showFastLine: showFastLine ?? this.showFastLine,
      showSlowLine: showSlowLine ?? this.showSlowLine,
      showFill: showFill ?? this.showFill,
      peakHoldMode: peakHoldMode ?? this.peakHoldMode,
      peakDecayDbPerSec: peakDecayDbPerSec ?? this.peakDecayDbPerSec,
      showSubgrid: showSubgrid ?? this.showSubgrid,
      showHarmonics: showHarmonics ?? this.showHarmonics,
      showHumMarkers: showHumMarkers ?? this.showHumMarkers,
      labelScale: labelScale ?? this.labelScale,
      splCalibrationOffset: splCalibrationOffset ?? this.splCalibrationOffset,
      autoReleaseMicInBackground: autoReleaseMicInBackground ?? this.autoReleaseMicInBackground,
      spectrogramAutoDb: spectrogramAutoDb ?? this.spectrogramAutoDb,
      spectrogramFloorDb: spectrogramFloorDb ?? this.spectrogramFloorDb,
      spectrogramCeilDb: spectrogramCeilDb ?? this.spectrogramCeilDb,
      legendPosition: legendPosition ?? this.legendPosition,
      targetCurve: targetCurve ?? this.targetCurve,
      sweepDurationSec: sweepDurationSec ?? this.sweepDurationSec,
      sweepChannel: sweepChannel ?? this.sweepChannel,
      useDemoMode: useDemoMode ?? this.useDemoMode,
      demoPreset: demoPreset ?? this.demoPreset,
      applyMicCalibration: applyMicCalibration ?? this.applyMicCalibration,
      rtaDisplayStyle: rtaDisplayStyle ?? this.rtaDisplayStyle,
      showSplitWaterfall: showSplitWaterfall ?? this.showSplitWaterfall,
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
      languageCode: languageCode ?? this.languageCode,
      roomLengthM: roomLengthM ?? this.roomLengthM,
      roomWidthM: roomWidthM ?? this.roomWidthM,
      roomHeightM: roomHeightM ?? this.roomHeightM,
      showRoomModeOverlay: showRoomModeOverlay ?? this.showRoomModeOverlay,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      upsideDown: upsideDown ?? this.upsideDown,
      inputDeviceId: inputDeviceId ?? this.inputDeviceId,
      activeProjectId: activeProjectId ?? this.activeProjectId,
      rawMicrophone: rawMicrophone ?? this.rawMicrophone,
      legendX: legendX ?? this.legendX,
      legendY: legendY ?? this.legendY,
      shadeUnreliable: shadeUnreliable ?? this.shadeUnreliable,
    );
  }

  Map<String, dynamic> toJson() => {
    'themeId': themeId,
    'colormapId': colormapId,
    'fftSize': fftSize,
    'windowType': windowType.name,
    'octaveSmoothing': octaveSmoothing.name,
    'weighting': weighting.name,
    'frequencyScale': frequencyScale.name,
    'spectrogramLinear': spectrogramLinear,
    'minDb': minDb,
    'maxDb': maxDb,
    'fastSmoothing': fastSmoothing,
    'slowSmoothing': slowSmoothing,
    'showFastLine': showFastLine,
    'showSlowLine': showSlowLine,
    'showFill': showFill,
    'peakHoldMode': peakHoldMode.name,
    'peakDecayDbPerSec': peakDecayDbPerSec,
    'showSubgrid': showSubgrid,
    'showHarmonics': showHarmonics,
    'showHumMarkers': showHumMarkers,
    'labelScale': labelScale,
    'splCalibrationOffset': splCalibrationOffset,
    'autoReleaseMicInBackground': autoReleaseMicInBackground,
    'spectrogramAutoDb': spectrogramAutoDb,
    'spectrogramFloorDb': spectrogramFloorDb,
    'spectrogramCeilDb': spectrogramCeilDb,
    'legendPosition': legendPosition.name,
    'targetCurve': targetCurve.name,
    'sweepDurationSec': sweepDurationSec,
    'sweepChannel': sweepChannel.name,
    'useDemoMode': useDemoMode,
    'demoPreset': demoPreset.name,
    'applyMicCalibration': applyMicCalibration,
    'rtaDisplayStyle': rtaDisplayStyle.name,
    'showSplitWaterfall': showSplitWaterfall,
    'hasSeenOnboarding': hasSeenOnboarding,
    'languageCode': languageCode,
    'roomLengthM': roomLengthM,
    'roomWidthM': roomWidthM,
    'roomHeightM': roomHeightM,
    'showRoomModeOverlay': showRoomModeOverlay,
    'keepScreenOn': keepScreenOn,
    'upsideDown': upsideDown,
    'inputDeviceId': inputDeviceId,
    'activeProjectId': activeProjectId,
    'rawMicrophone': rawMicrophone,
    'legendX': legendX,
    'legendY': legendY,
    'shadeUnreliable': shadeUnreliable,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      themeId: json['themeId'] as String? ?? 'workbench',
      colormapId: json['colormapId'] as String? ?? 'inferno',
      fftSize: json['fftSize'] as int? ?? 4096,
      windowType: WindowType.values.firstWhere(
        (e) => e.name == json['windowType'],
        orElse: () => WindowType.hann,
      ),
      octaveSmoothing: OctaveSmoothing.values.firstWhere(
        (e) => e.name == json['octaveSmoothing'],
        orElse: () => OctaveSmoothing.oct12,
      ),
      weighting: FrequencyWeighting.values.firstWhere(
        (e) => e.name == json['weighting'],
        orElse: () => FrequencyWeighting.a,
      ),
      frequencyScale: FrequencyScale.values.firstWhere(
        (e) => e.name == json['frequencyScale'],
        orElse: () => FrequencyScale.logarithmic,
      ),
      spectrogramLinear: json['spectrogramLinear'] as bool? ?? false,
      minDb: (json['minDb'] as num?)?.toDouble() ?? -120.0,
      maxDb: (json['maxDb'] as num?)?.toDouble() ?? 0.0,
      fastSmoothing: (json['fastSmoothing'] as num?)?.toDouble() ?? 0.38,
      slowSmoothing: (json['slowSmoothing'] as num?)?.toDouble() ?? 0.90,
      showFastLine: json['showFastLine'] as bool? ?? true,
      showSlowLine: json['showSlowLine'] as bool? ?? true,
      showFill: json['showFill'] as bool? ?? true,
      peakHoldMode: PeakHoldMode.values.firstWhere(
        (e) => e.name == json['peakHoldMode'],
        orElse: () => PeakHoldMode.manual,
      ),
      peakDecayDbPerSec: (json['peakDecayDbPerSec'] as num?)?.toDouble() ?? 6.0,
      showSubgrid: json['showSubgrid'] as bool? ?? true,
      showHarmonics: json['showHarmonics'] as bool? ?? true,
      showHumMarkers: json['showHumMarkers'] as bool? ?? false,
      labelScale: (json['labelScale'] as num?)?.toDouble() ?? 1.0,
      splCalibrationOffset: (json['splCalibrationOffset'] as num?)?.toDouble() ?? 94.0,
      autoReleaseMicInBackground: json['autoReleaseMicInBackground'] as bool? ?? true,
      spectrogramAutoDb: json['spectrogramAutoDb'] as bool? ?? true,
      spectrogramFloorDb: (json['spectrogramFloorDb'] as num?)?.toDouble() ?? -100.0,
      spectrogramCeilDb: (json['spectrogramCeilDb'] as num?)?.toDouble() ?? -10.0,
      legendPosition: LegendPosition.values.firstWhere(
        (e) => e.name == json['legendPosition'],
        orElse: () => LegendPosition.topRight,
      ),
      targetCurve: TargetCurveType.values.firstWhere(
        (e) => e.name == json['targetCurve'],
        orElse: () => TargetCurveType.none,
      ),
      sweepDurationSec: (json['sweepDurationSec'] as num?)?.toDouble() ?? 3.0,
      sweepChannel: OutputChannel.values.firstWhere(
        (e) => e.name == json['sweepChannel'],
        orElse: () => OutputChannel.both,
      ),
      useDemoMode: json['useDemoMode'] as bool? ?? false,
      demoPreset: DemoPreset.values.firstWhere(
        (e) => e.name == json['demoPreset'],
        orElse: () => DemoPreset.musicMix,
      ),
      applyMicCalibration: json['applyMicCalibration'] as bool? ?? true,
      rtaDisplayStyle: RtaDisplayStyle.values.firstWhere(
        (e) => e.name == json['rtaDisplayStyle'],
        orElse: () => RtaDisplayStyle.line,
      ),
      showSplitWaterfall: json['showSplitWaterfall'] as bool? ?? true,
      hasSeenOnboarding: json['hasSeenOnboarding'] as bool? ?? false,
      languageCode: json['languageCode'] as String? ?? 'en',
      roomLengthM: (json['roomLengthM'] as num?)?.toDouble() ?? 5.2,
      roomWidthM: (json['roomWidthM'] as num?)?.toDouble() ?? 4.1,
      roomHeightM: (json['roomHeightM'] as num?)?.toDouble() ?? 2.7,
      showRoomModeOverlay: json['showRoomModeOverlay'] as bool? ?? false,
      keepScreenOn: json['keepScreenOn'] as bool? ?? true,
      upsideDown: json['upsideDown'] as bool? ?? false,
      inputDeviceId: json['inputDeviceId'] as String? ?? '',
      activeProjectId: json['activeProjectId'] as String? ?? '',
      rawMicrophone: json['rawMicrophone'] as bool? ?? true,
      legendX: (json['legendX'] as num?)?.toDouble(),
      legendY: (json['legendY'] as num?)?.toDouble(),
      shadeUnreliable: json['shadeUnreliable'] as bool? ?? true,
    );
  }
}
