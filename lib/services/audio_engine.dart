import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:tonebench/dsp/acoustics_lab.dart';
import 'package:tonebench/dsp/audio_clip.dart';
import 'package:tonebench/dsp/demo_signal_source.dart';
import 'package:tonebench/dsp/curve_math.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/dsp/signal_generator.dart';
import 'package:tonebench/dsp/sweep_check.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/services/device_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/services/storage_service.dart';
import 'package:tonebench/theme/app_themes.dart';

/// Why the live signal is not coming from the microphone.
enum MicProblem { denied, unavailable, streamError }

/// The result of one sweep: a saved measurement, or the reason there is none.
class SweepOutcome {
  const SweepOutcome.saved(MeasurementCurve this.curve) : failure = null;
  const SweepOutcome.failed(SweepFailure this.failure) : curve = null;

  final MeasurementCurve? curve;
  final SweepFailure? failure;
}

class AudioEngine extends ChangeNotifier {
  AudioEngine() {
    _allocateSpectrumBuffers(_settings.fftSize);
  }

  static const int sampleRate = 48000;
  static const int spectrogramBins = 220;
  static const int spectrogramMaxCols = 180;

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _generatorPlayer = AudioPlayer();
  final AudioPlayer _sweepPlayer = AudioPlayer();
  final AudioPlayer _replayPlayer = AudioPlayer();
  final DemoSignalSource _demoSource = DemoSignalSource(sampleRate: sampleRate);

  StreamSubscription<Uint8List>? _micSub;
  Timer? _frameTimer;
  Timer? _demoTimer;
  DateTime _lastFrameTime = DateTime.now();

  bool _initialized = false;
  bool _isRunning = false;
  bool _isPaused = false;
  bool _micActive = false;
  MicProblem? _micProblem;
  bool _disposed = false;

  AppSettings _settings = const AppSettings();
  CalibrationProfile? _calibration;
  List<MeasurementCurve> _savedCurves = [];
  List<MeasurementProject> _projects = [];
  String? _selectedImpulseCurveId;
  String? _diffCurveAId;
  String? _diffCurveBId;

  // Ring buffer for incoming audio samples (max FFT size 16384)
  final Float64List _ringBuffer = Float64List(32768);
  int _ringWritePos = 0;

  /// Samples that arrived since the last frame was measured.
  int _unmetered = 0;
  int _samplesAvailable = 0;

  // Spectrum buffers
  late Float64List _fastDb;
  late Float64List _slowDb;
  late Float64List _peakHoldDb;
  late Float64List _displayFastDb;
  late Float64List _displaySlowDb;
  late Float64List _displayPeakDb;

  // Spectrogram rolling history: each column is Float32List(spectrogramBins)
  final List<Float32List> _spectrogramColumns = [];
  int _spectrogramRevision = 0;
  double _specTimeElapsed = 0.0;
  double _specAutoFloor = -95.0;
  double _specAutoCeil = -18.0;

  // Live meter & pitch metrics
  double _instantRmsDb = -90.0;
  double _fastLevelDb = -90.0;
  double _slowLevelDb = -90.0;
  double _peakLevelDb = -90.0;
  double _peakHoldLevelDb = -90.0;
  double _laeqSumPower = 0.0;
  int _laeqCount = 0;
  double _laeqDb = -90.0;
  double _crestFactorDb = 0.0;
  final List<double> _splHistory = [];
  double _splHistoryAccum = 0.0;
  double _logSec = 0.0;
  double _logEnergy = 0.0;
  double _logHighest = 0.0;
  DateTime _lastMicRetry = DateTime.now();
  bool _inBackground = false;
  bool _backgroundLog = false;
  bool _alertOnLoud = false;
  DateTime? _lastAlert;
  static const _alertPause = Duration(minutes: 1);
  double _splMinSession = 140.0;
  Float64List _latestWaveform = Float64List(2048);
  Float64List _liveSpectrum = Float64List(2049)..fillRange(0, 2049, -140);
  ThdResult _thdResult = const ThdResult(
    fundamentalHz: 0,
    fundamentalDb: -120,
    thdPercent: 0,
    thdDb: -100,
    sinadDb: 0,
    noiseFloorDb: -120,
    harmonicLevelsDb: [-90, -90, -90, -90, -90],
  );
  SessionLogger? sessionLogger;

  PeakInfo _dominantPeak = const PeakInfo(
    frequency: 0,
    magnitudeDb: -120,
    noteName: '--',
    octave: 0,
    centsOffset: 0,
  );
  List<PeakInfo> _topPeaks = const [];

  // Generator state
  bool _generatorPlaying = false;
  GeneratorSourceType _generatorSource = GeneratorSourceType.pinkNoise;
  double _generatorFreqHz = 440.0;
  double _generatorGain = 0.45;
  OutputChannel _generatorChannel = OutputChannel.both;

  // Sweep measurement state
  bool _sweepRunning = false;
  double _sweepProgress = 0.0;
  bool _capturingSweep = false;
  bool _sweepAborted = false;
  SweepOutcome? _lastSweep;
  final List<double> _sweepRecordedSamples = [];

  // Recording and replay
  AudioClip? _clip;
  bool _replaying = false;
  Timer? _replayTimer;
  final Stopwatch _replayClock = Stopwatch();
  int _replayPos = 0;
  int _replayStart = 0;
  bool _recordingClip = false;
  final List<Float32List> _clipBlocks = [];
  int _clipLength = 0;

  // Getters
  bool get initialized => _initialized;
  bool get isRunning => _isRunning;
  bool get isPaused => _isPaused;
  bool get micActive => _micActive;
  MicProblem? get micProblem => _micProblem;

  /// True whenever the screen shows a made-up signal instead of real sound.
  bool get isDemoActive => !_replaying && (_settings.useDemoMode || !_micActive);

  AppSettings get settings => _settings;
  CalibrationProfile? get calibration => _calibration;
  List<MeasurementCurve> get savedCurves => List.unmodifiable(_savedCurves);
  List<MeasurementProject> get projects => List.unmodifiable(_projects);
  MeasurementProject? get activeProject {
    for (final p in _projects) {
      if (p.id == _settings.activeProjectId) return p;
    }
    return null;
  }

  /// Saved curves in the active project, or all of them when none is active.
  List<MeasurementCurve> get projectCurves => activeProject == null
      ? savedCurves
      : _savedCurves.where((c) => c.projectId == activeProject!.id).toList();
  String? get selectedImpulseCurveId => _selectedImpulseCurveId;
  String? get diffCurveAId => _diffCurveAId;
  String? get diffCurveBId => _diffCurveBId;

  Float64List get fastDb => _displayFastDb;
  Float64List get slowDb => _displaySlowDb;
  Float64List get peakHoldDb => _displayPeakDb;

  List<Float32List> get spectrogramColumns => _spectrogramColumns;
  int get spectrogramRevision => _spectrogramRevision;
  double get specTimeElapsed => _specTimeElapsed;
  double get effectiveSpecFloorDb =>
      _settings.spectrogramAutoDb ? _specAutoFloor : _settings.spectrogramFloorDb;
  double get effectiveSpecCeilDb =>
      _settings.spectrogramAutoDb ? _specAutoCeil : _settings.spectrogramCeilDb;

  double get instantRmsDb => _instantRmsDb;
  double get fastLevelDb => _fastLevelDb;
  double get slowLevelDb => _slowLevelDb;
  double get peakLevelDb => _peakLevelDb;
  double get peakHoldLevelDb => _peakHoldLevelDb;
  double get laeqDb => _laeqDb;
  double get crestFactorDb => _crestFactorDb;
  double get splFast => _fastLevelDb + _settings.splCalibrationOffset;
  double get splSlow => _slowLevelDb + _settings.splCalibrationOffset;
  double get splPeak => _peakLevelDb + _settings.splCalibrationOffset;
  double get splPeakHold => _peakHoldLevelDb + _settings.splCalibrationOffset;
  double get splLaeq => _laeqDb + _settings.splCalibrationOffset;
  List<double> get splHistory => List.unmodifiable(_splHistory);
  double get splMinSession => _splMinSession > 130 ? splFast : _splMinSession;
  Float64List get latestWaveform => _latestWaveform;

  /// The newest spectrum without any smoothing.
  Float64List get liveSpectrum => _liveSpectrum;
  ThdResult get thdResult => _thdResult;

  PeakInfo get dominantPeak => _dominantPeak;
  List<PeakInfo> get topPeaks => _topPeaks;

  bool get generatorPlaying => _generatorPlaying;
  GeneratorSourceType get generatorSource => _generatorSource;
  double get generatorFreqHz => _generatorFreqHz;
  double get generatorGain => _generatorGain;
  OutputChannel get generatorChannel => _generatorChannel;

  bool get sweepRunning => _sweepRunning;
  double get sweepProgress => _sweepProgress;
  SweepOutcome? get lastSweep => _lastSweep;

  MeasurementCurve? get activeImpulseCurve {
    if (_savedCurves.isEmpty) return null;
    if (_selectedImpulseCurveId != null) {
      for (final c in _savedCurves) {
        if (c.id == _selectedImpulseCurveId && c.impulseResponse != null) {
          return c;
        }
      }
    }
    for (final c in _savedCurves) {
      if (c.impulseResponse != null) return c;
    }
    return null;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _settings = await StorageService.loadSettings();
    _calibration = await StorageService.loadCalibration();
    DspEngine.customTarget = await StorageService.loadTarget();
    _savedCurves = await StorageService.loadCurves();
    _allocateSpectrumBuffers(_settings.fftSize);

    _projects = await StorageService.loadProjects();
    _selectedImpulseCurveId = activeImpulseCurve?.id;

    _initialized = true;
    try {
      await _generatorPlayer.setReleaseMode(ReleaseMode.loop);
    } catch (_) {}

    DeviceService.setKeepScreenOn(_settings.keepScreenOn);
    if (_settings.upsideDown) _applyOrientation();
    // The microphone question waits until onboarding has explained it.
    if (_settings.hasSeenOnboarding) await start();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void _allocateSpectrumBuffers(int fftSize) {
    final len = (fftSize >> 1) + 1;
    _fastDb = Float64List(len)..fillRange(0, len, -140.0);
    _slowDb = Float64List(len)..fillRange(0, len, -140.0);
    _peakHoldDb = Float64List(len)..fillRange(0, len, -140.0);
    _displayFastDb = Float64List(len)..fillRange(0, len, -140.0);
    _displaySlowDb = Float64List(len)..fillRange(0, len, -140.0);
    _displayPeakDb = Float64List(len)..fillRange(0, len, -140.0);
  }

  Future<void> start() async {
    if (_isRunning) return;
    _isRunning = true;
    _isPaused = false;

    if (!_settings.useDemoMode) {
      await _tryStartMicrophone();
    } else {
      _startDemoFeed();
    }

    _startFrameTimer(const Duration(milliseconds: 33));
    notifyListeners();
  }

  /// Turned over, the microphone at the bottom of the phone faces the sound.
  void _applyOrientation() => unawaited(
    SystemChrome.setPreferredOrientations(
      _settings.upsideDown ? const [DeviceOrientation.portraitDown] : const [],
    ),
  );

  void _startFrameTimer(Duration step) {
    _lastFrameTime = DateTime.now();
    _frameTimer?.cancel();
    _frameTimer = Timer.periodic(step, (_) => _processFrame());
  }

  Future<void> stop() async {
    _isRunning = false;
    _frameTimer?.cancel();
    _frameTimer = null;
    await _stopMicrophone();
    _stopDemoFeed();
    notifyListeners();
  }

  Future<void> handleLifecycleChange(bool inBackground) async {
    _inBackground = inBackground;
    if (inBackground && isLoggingNoise) {
      if (_recordingClip) _finishRecording();
      // Slower steps save battery while nobody is looking at the charts.
      _startFrameTimer(const Duration(milliseconds: 80));
      return;
    }
    if (inBackground && _sweepRunning) _sweepAborted = true;
    if (inBackground && _replaying) pauseReplay();
    if (inBackground && _settings.autoReleaseMicInBackground) _finishRecording();
    if (inBackground && _settings.autoReleaseMicInBackground) {
      await _stopMicrophone();
      _frameTimer?.cancel();
      _stopDemoFeed();
      notifyListeners();
    } else if (!inBackground && _isRunning) {
      if (_replaying) {
        // Stay on the clip.
      } else if (!_settings.useDemoMode && !_micActive) {
        await _tryStartMicrophone();
      } else if (_settings.useDemoMode) {
        _startDemoFeed();
      }
      _startFrameTimer(const Duration(milliseconds: 33));
      notifyListeners();
    }
  }

  Future<void> _tryStartMicrophone() async {
    _stopDemoFeed();
    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        _micProblem = MicProblem.denied;
        _micActive = false;
        _startDemoFeed();
        return;
      }

      final config = RecordConfig(
        device: await _chosenInputDevice(),
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
        // Keep listening while something plays. The default pauses the
        // microphone for good as soon as our own sweep or tone starts.
        audioInterruption: AudioInterruptionMode.none,
        androidConfig: AndroidRecordConfig(
          audioSource: await _chosenAudioSource(),
          // The phone-call link of a headset would cut everything above 8 kHz
          // and take a Bluetooth speaker out of music mode.
          manageBluetooth: false,
        ),
      );

      final stream = await _recorder.startStream(config);
      _micProblem = null;
      _micActive = true;

      await _micSub?.cancel();
      _micSub = stream.listen(
        _ingestPcm16Bytes,
        onError: (_) {
          _micActive = false;
          _micProblem = MicProblem.streamError;
          _sweepAborted = true;
          _startDemoFeed();
          notifyListeners();
        },
        onDone: () {
          if (_isRunning && !_settings.useDemoMode && _micActive) {
            _micActive = false;
            _micProblem = MicProblem.streamError;
            _sweepAborted = true;
            _startDemoFeed();
            notifyListeners();
          }
        },
      );
    } catch (_) {
      _micActive = false;
      _micProblem = MicProblem.unavailable;
      _startDemoFeed();
    }
  }

  /// Android phones often adjust the level or remove noise by default.
  Future<AndroidAudioSource> _chosenAudioSource() async {
    if (!_settings.rawMicrophone) return AndroidAudioSource.defaultSource;
    // Without raw sound, the speech recognition source is the least processed.
    return await DeviceService.supportsRawMicrophone() == false
        ? AndroidAudioSource.voiceRecognition
        : AndroidAudioSource.unprocessed;
  }

  Future<InputDevice?> _chosenInputDevice() async {
    if (_settings.inputDeviceId.isEmpty) return null;
    for (final d in await listInputDevices()) {
      if (d.id == _settings.inputDeviceId) return d;
    }
    return null; // Unplugged: let the phone choose until it is back.
  }

  Future<List<InputDevice>> listInputDevices() async {
    try {
      return await _recorder.listInputDevices();
    } catch (_) {
      return const [];
    }
  }

  /// Switches microphone. An empty [id] lets the phone choose.
  Future<void> selectInputDevice(String id) async {
    updateSettings(_settings.copyWith(inputDeviceId: id));
    if (_isRunning && !_settings.useDemoMode) await retryMicrophone();
  }

  Future<void> setRawMicrophone(bool on) async {
    updateSettings(_settings.copyWith(rawMicrophone: on));
    if (_isRunning && !_settings.useDemoMode && !_replaying) await retryMicrophone();
  }

  /// Asks for the microphone again after it was refused or lost.
  Future<void> retryMicrophone() async {
    if (_settings.useDemoMode) {
      updateSettings(_settings.copyWith(useDemoMode: false));
      return;
    }
    await _stopMicrophone();
    await _tryStartMicrophone();
    notifyListeners();
  }

  Future<void> _stopMicrophone() async {
    await _micSub?.cancel();
    _micSub = null;
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}
    _micActive = false;
  }

  void _startDemoFeed() {
    _demoTimer?.cancel();
    final block = Float64List(1024);
    _demoTimer = Timer.periodic(const Duration(milliseconds: 21), (_) {
      if (_isPaused) return;
      _demoSource.nextBlock(block, _settings.demoPreset);
      for (int i = 0; i < block.length; i++) {
        _pushSample(block[i]);
      }
    });
  }

  void _stopDemoFeed() {
    _demoTimer?.cancel();
    _demoTimer = null;
  }

  void _ingestPcm16Bytes(Uint8List bytes) {
    if (_isPaused && !_capturingSweep) return;
    final view = ByteData.sublistView(bytes);
    final sampleCount = bytes.lengthInBytes >> 1;
    for (int i = 0; i < sampleCount; i++) {
      final pcm = view.getInt16(i * 2, Endian.little);
      final normalized = pcm / 32768.0;
      _pushSample(normalized);
    }
  }

  void _pushSample(double sample) {
    _ringBuffer[_ringWritePos] = sample;
    _ringWritePos = (_ringWritePos + 1) & (_ringBuffer.length - 1);
    if (_samplesAvailable < _ringBuffer.length) _samplesAvailable++;
    _unmetered++;
    if (_capturingSweep) {
      _sweepRecordedSamples.add(sample);
    }
    if (_recordingClip) _recordSample(sample);
  }

  /// Loudness from the FFT bins, so that A, C and Z weighting count.
  double _weightedLevel(Float64List bins) {
    double power = 0.0;
    for (int i = 1; i < bins.length - 1; i++) {
      power += math.pow(10.0, bins[i] / 10.0).toDouble();
    }
    if (power <= 1e-16) return -120.0;
    final bandwidth = DspEngine.getWindowNoiseBandwidth(_settings.fftSize, _settings.windowType);
    return (10.0 * DspEngine.log10(power * 0.5 / bandwidth)).clamp(-120.0, 0.0);
  }

  /// The average level of all sound since the last frame. One short window
  /// would skip most of it when frames are far apart, and miss a bang.
  double _levelSinceLastFrame(double newestDb) {
    final size = _settings.fftSize;
    final fresh = math.min(_unmetered, _samplesAvailable);
    _unmetered = 0;
    if (fresh <= size) return newestDb;
    final hop = size ~/ 2;
    final mask = _ringBuffer.length - 1;
    double energy = math.pow(10.0, newestDb / 10.0).toDouble();
    int windows = 1;
    for (int back = hop; back + hop <= fresh && back + size <= _samplesAvailable; back += hop) {
      final frame = Float64List(size);
      final start = _ringWritePos - back - size;
      for (int i = 0; i < size; i++) {
        frame[i] = _ringBuffer[(start + i) & mask];
      }
      final bins = DspEngine.computeMagnitudeDb(
        samples: frame,
        fftSize: size,
        sampleRate: sampleRate,
        windowType: _settings.windowType,
        weighting: _settings.weighting,
        calibration: _settings.applyMicCalibration ? _calibration : null,
        floorDb: -160.0,
      );
      energy += math.pow(10.0, _weightedLevel(bins) / 10.0);
      windows++;
    }
    return (10.0 * DspEngine.log10(math.max(1e-16, energy / windows))).clamp(-120.0, 0.0);
  }

  void _processFrame() {
    if (_isPaused) return;
    final fftSize = _settings.fftSize;
    if (_samplesAvailable < math.min(1024, fftSize)) return;

    final now = DateTime.now();
    final dt = (now.difference(_lastFrameTime).inMicroseconds / 1e6).clamp(0.01, 0.25);
    _lastFrameTime = now;

    // Extract latest [fftSize] samples from ring buffer
    final frame = Float64List(fftSize);
    final mask = _ringBuffer.length - 1;
    final start = (_ringWritePos - fftSize) & mask;
    double sumSq = 0.0;
    double maxAbs = 0.0;
    for (int i = 0; i < fftSize; i++) {
      final s = _ringBuffer[(start + i) & mask];
      frame[i] = s;
      sumSq += s * s;
      final a = s.abs();
      if (a > maxAbs) maxAbs = a;
    }

    // Time-domain metering (RMS, Peak, Crest, Slow/Fast, LAeq)
    final rms = math.sqrt(sumSq / fftSize);
    _instantRmsDb = rms > 1e-8 ? (20.0 * DspEngine.log10(rms)).clamp(-120, 0) : -120.0;
    _peakLevelDb = maxAbs > 1e-8 ? (20.0 * DspEngine.log10(maxAbs)).clamp(-120, 0) : -120.0;
    _crestFactorDb = (_peakLevelDb - _instantRmsDb).clamp(0.0, 40.0);

    // Compute FFT magnitude spectrum (with weighting & optional calibration)
    final rawDb = DspEngine.computeMagnitudeDb(
      samples: frame,
      fftSize: fftSize,
      sampleRate: sampleRate,
      windowType: _settings.windowType,
      weighting: _settings.weighting,
      calibration: _settings.applyMicCalibration ? _calibration : null,
      floorDb: -160.0,
    );

    _liveSpectrum = rawDb;

    final weightedDb = _levelSinceLastFrame(_weightedLevel(rawDb));

    // IEC 61672 Fast (125 ms) and Slow (1000 ms) time constants
    final fastAlpha = 1.0 - math.exp(-dt / 0.125);
    final slowAlpha = 1.0 - math.exp(-dt / 1.0);
    _fastLevelDb = _fastLevelDb + fastAlpha * (weightedDb - _fastLevelDb);
    _slowLevelDb = _slowLevelDb + slowAlpha * (weightedDb - _slowLevelDb);
    if (weightedDb > _peakHoldLevelDb) {
      _peakHoldLevelDb = weightedDb;
    } else if (_settings.peakHoldMode == PeakHoldMode.autoDecay) {
      _peakHoldLevelDb = math.max(weightedDb, _peakHoldLevelDb - _settings.peakDecayDbPerSec * dt);
    }

    _laeqSumPower += math.pow(10.0, weightedDb / 10.0).toDouble();
    _laeqCount++;
    _laeqDb = (10.0 * DspEngine.log10(math.max(1e-16, _laeqSumPower / _laeqCount))).clamp(
      -120.0,
      0.0,
    );

    // Record 60-second SPL timeline (240 points @ 250ms interval)
    final curSpl = splFast.clamp(0.0, 140.0);
    if (_laeqCount > 4) {
      if (curSpl < _splMinSession) _splMinSession = curSpl;
    }
    _splHistoryAccum += dt;
    if (_splHistoryAccum >= 0.25) {
      _splHistoryAccum = 0.0;
      _splHistory.add(curSpl);
      if (_splHistory.length > 240) {
        _splHistory.removeAt(0);
      }
    }

    // Dual exponential time smoothing on spectrum lines
    final fSmooth = _settings.fastSmoothing.clamp(0.0, 0.96);
    final sSmooth = _settings.slowSmoothing.clamp(0.0, 0.985);
    final decay = _settings.peakDecayDbPerSec * dt;

    for (int i = 0; i < rawDb.length; i++) {
      final v = rawDb[i];
      _fastDb[i] = fSmooth * _fastDb[i] + (1.0 - fSmooth) * v;
      _slowDb[i] = sSmooth * _slowDb[i] + (1.0 - sSmooth) * v;

      if (_settings.peakHoldMode == PeakHoldMode.off) {
        _peakHoldDb[i] = v;
      } else if (v >= _peakHoldDb[i]) {
        _peakHoldDb[i] = v;
      } else if (_settings.peakHoldMode == PeakHoldMode.autoDecay) {
        _peakHoldDb[i] = math.max(v, _peakHoldDb[i] - decay);
      }
    }

    // Apply fractional-octave smoothing for visual display curves
    _displayFastDb = DspEngine.applyOctaveSmoothing(_fastDb, _settings.octaveSmoothing);
    _displaySlowDb = DspEngine.applyOctaveSmoothing(_slowDb, _settings.octaveSmoothing);
    _displayPeakDb = DspEngine.applyOctaveSmoothing(_peakHoldDb, _settings.octaveSmoothing);

    // Capture latest 2048 raw time-domain samples for the Oscilloscope
    final waveLen = math.min(2048, fftSize);
    final wave = Float64List(waveLen);
    wave.setRange(0, waveLen, frame, fftSize - waveLen);
    _latestWaveform = wave;

    // Peak & Harmonic detection on unsmoothed spectrum for crisp musical pitch accuracy
    _dominantPeak = DspEngine.findPeak(rawDb, sampleRate, fftSize);
    _topPeaks = DspEngine.findTopPeaks(rawDb, sampleRate, fftSize, count: 4);
    _thdResult = AcousticsLab.analyzeThd(rawDb, sampleRate, fftSize);

    _feedNoiseLog(weightedDb, dt);
    if (_inBackground) return;

    // Append a column to the scrolling spectrogram waterfall
    _pushSpectrogramColumn(rawDb, dt);

    notifyListeners();
  }

  bool get isLoggingNoise => sessionLogger?.isRecording ?? false;

  /// Starts a noise log that keeps running with the screen off. Returns false
  /// when there is no real microphone sound to log.
  Future<bool> startNoiseLog({required double limitDb, bool alert = false}) async {
    final logger = sessionLogger;
    if (logger == null || isLoggingNoise || isDemoActive || _replaying) return false;
    if (_recordingClip) _finishRecording();
    if (_isPaused) togglePause();
    _logSec = _logEnergy = _logHighest = 0;
    _alertOnLoud = alert;
    _lastAlert = null;
    logger.startSession(weighting: _settings.weighting.name.toUpperCase(), limitDb: limitDb);
    // Without this notification Android mutes the microphone in the background.
    _backgroundLog = await DeviceService.startNoiseLog(
      tr('Noise log is running'),
      tr('Only loudness numbers are saved, not the sound.'),
    );
    notifyListeners();
    return true;
  }

  /// False when the phone refused to keep the running log alive in the
  /// background, so that the app can say so.
  bool get noiseLogSurvivesBackground => _backgroundLog;

  Future<SplSessionRecord?> stopNoiseLog() async {
    final saved = await sessionLogger?.stopAndSave();
    await DeviceService.stopNoiseLog();
    _backgroundLog = false;
    notifyListeners();
    return saved;
  }

  Future<void> _restartMicrophone() async {
    await _stopMicrophone();
    await _tryStartMicrophone();
    notifyListeners();
  }

  /// Averages the energy of each second, so short bangs are not missed.
  void _feedNoiseLog(double weightedDb, double dt) {
    final logger = sessionLogger;
    if (logger == null || !logger.isRecording) return;
    if (isDemoActive || _replaying) {
      // A phone call can take the microphone away. Try to get it back.
      if (!_replaying && DateTime.now().difference(_lastMicRetry).inSeconds >= 10) {
        _lastMicRetry = DateTime.now();
        unawaited(_restartMicrophone());
      }
      return;
    }
    _logSec += dt;
    _logEnergy += dt * math.pow(10.0, weightedDb / 10.0);
    _logHighest = math.max(_logHighest, splFast);
    if (_logSec < 1.0) return;
    logger.recordSample(
      splDb:
          10 * DspEngine.log10(math.max(1e-16, _logEnergy / _logSec)) +
          _settings.splCalibrationOffset,
      peakDb: _logHighest,
      dominantHz: _dominantPeak.frequency,
      seconds: _logSec,
    );
    _alertIfLoud(_logHighest, logger.limitDb);
    _logSec = _logEnergy = _logHighest = 0;
  }

  void _alertIfLoud(double highest, double limit) {
    if (!_alertOnLoud || highest < limit) return;
    final now = DateTime.now();
    if (_lastAlert != null && now.difference(_lastAlert!) < _alertPause) return;
    _lastAlert = now;
    unawaited(
      DeviceService.noiseAlert(
        tr('Louder than {n} dB', {'n': limit.round()}),
        '${highest.round()} dB',
      ),
    );
  }

  /// The newest [count] samples, for tools that do their own analysis.
  Float64List recentSamples(int count) {
    final out = Float64List(count);
    final mask = _ringBuffer.length - 1;
    for (int i = 0; i < count; i++) {
      out[i] = _ringBuffer[(_ringWritePos - count + i) & mask];
    }
    return out;
  }

  void _pushSpectrogramColumn(Float64List rawDb, double dt) {
    final col = Float32List(spectrogramBins);
    final half = rawDb.length - 1;
    final binHz = sampleRate / _settings.fftSize;
    const minFreq = 20.0;
    const maxFreq = 20000.0;
    final logMin = DspEngine.log10(minFreq);
    final logMax = DspEngine.log10(maxFreq);

    double colMax = -160.0;
    double colSum = 0.0;

    for (int r = 0; r < spectrogramBins; r++) {
      final normY = r / (spectrogramBins - 1);
      final double freq = _settings.spectrogramLinear
          ? minFreq + normY * (maxFreq - minFreq)
          : math.pow(10.0, logMin + normY * (logMax - logMin)).toDouble();
      final exactBin = (freq / binHz).clamp(1.0, half - 1.0);
      final b0 = exactBin.floor();
      final frac = exactBin - b0;
      final val = rawDb[b0] * (1.0 - frac) + rawDb[b0 + 1] * frac;
      col[r] = val;
      if (val > colMax) colMax = val;
      colSum += val;
    }

    _spectrogramColumns.add(col);
    if (_spectrogramColumns.length > spectrogramMaxCols) {
      _spectrogramColumns.removeAt(0);
    }
    _specTimeElapsed += dt;
    _spectrogramRevision++;

    final colMean = colSum / spectrogramBins;
    _specAutoFloor = _specAutoFloor * 0.94 + (colMean - 8.0).clamp(-135.0, -50.0) * 0.06;
    _specAutoCeil = _specAutoCeil * 0.92 + (colMax + 4.0).clamp(-60.0, 0.0) * 0.08;
    if (_specAutoCeil < _specAutoFloor + 20.0) {
      _specAutoCeil = _specAutoFloor + 20.0;
    }
  }

  // Controls
  void togglePause() {
    if (_replaying) {
      _isPaused ? playReplay() : pauseReplay();
      return;
    }
    // A paused log would look complete with a hole in it.
    if (isLoggingNoise && !_isPaused) return;
    _isPaused = !_isPaused;
    notifyListeners();
  }

  void resetPeakHold() {
    _peakHoldDb = Float64List.fromList(_fastDb);
    _displayPeakDb = Float64List.fromList(_displayFastDb);
    _peakHoldLevelDb = _fastLevelDb;
    notifyListeners();
  }

  void resetLaeq() {
    _laeqSumPower = 0.0;
    _laeqCount = 0;
    _laeqDb = _fastLevelDb;
    _splMinSession = 140.0;
    notifyListeners();
  }

  void clearSpectrogram() {
    _spectrogramColumns.clear();
    _specTimeElapsed = 0.0;
    _spectrogramRevision++;
    notifyListeners();
  }

  void updateSettings(AppSettings requested) {
    // One log must not mix two ways of weighting sound, or real and demo sound.
    final newSettings = isLoggingNoise
        ? requested.copyWith(weighting: _settings.weighting, useDemoMode: _settings.useDemoMode)
        : requested;
    final fftChanged = newSettings.fftSize != _settings.fftSize;
    final demoChanged = newSettings.useDemoMode != _settings.useDemoMode;
    final keepOnChanged = newSettings.keepScreenOn != _settings.keepScreenOn;
    final specScaleChanged = newSettings.spectrogramLinear != _settings.spectrogramLinear;

    final wasUpsideDown = _settings.upsideDown;
    _settings = newSettings;

    if (newSettings.upsideDown != wasUpsideDown) _applyOrientation();
    if (keepOnChanged) DeviceService.setKeepScreenOn(newSettings.keepScreenOn);
    if (fftChanged) {
      _allocateSpectrumBuffers(_settings.fftSize);
    }
    if (specScaleChanged) {
      clearSpectrogram();
    }
    if (demoChanged && _isRunning && !_replaying) {
      if (_settings.useDemoMode) {
        _stopMicrophone().then((_) {
          _startDemoFeed();
          notifyListeners();
        });
      } else {
        _tryStartMicrophone().then((_) => notifyListeners());
      }
    }

    StorageService.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setDemoPreset(DemoPreset preset) async {
    _settings = _settings.copyWith(demoPreset: preset);
    await StorageService.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> importCalibration(CalibrationProfile? profile) async {
    _calibration = profile;
    await StorageService.saveCalibration(profile);
    notifyListeners();
  }

  /// Uses the target line in [target], or removes it.
  Future<void> setOwnTarget(CalibrationProfile? target) async {
    DspEngine.customTarget = target;
    await StorageService.saveTarget(target);
    updateSettings(
      _settings.copyWith(
        targetCurve: target == null ? TargetCurveType.none : TargetCurveType.custom,
      ),
    );
  }

  // Recording and replay
  static const maxRecordingSec = 180;

  AudioClip? get clip => _clip;
  bool get isReplaying => _replaying;
  bool get isRecordingClip => _recordingClip;
  double get recordingSec => _clipLength / sampleRate;
  double get replayPositionSec => _replayPos / sampleRate;

  void startRecording() {
    if (_recordingClip || _replaying || isDemoActive || isLoggingNoise) return;
    _clipBlocks.clear();
    _clipLength = 0;
    _isPaused = false;
    _recordingClip = true;
    notifyListeners();
  }

  void _recordSample(double sample) {
    final at = _clipLength % sampleRate;
    if (at == 0) _clipBlocks.add(Float32List(sampleRate));
    _clipBlocks.last[at] = sample;
    _clipLength++;
    if (_clipLength >= maxRecordingSec * sampleRate) scheduleMicrotask(stopRecording);
  }

  AudioClip? _finishRecording() {
    if (!_recordingClip) return null;
    _recordingClip = false;
    if (_clipLength == 0) return null;
    final samples = Float32List(_clipLength);
    for (int b = 0; b < _clipBlocks.length; b++) {
      final start = b * sampleRate;
      final count = math.min(sampleRate, _clipLength - start);
      samples.setRange(start, start + count, _clipBlocks[b]);
    }
    _clipBlocks.clear();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return _clip = AudioClip(
      name: '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}.${two(now.minute)}',
      samples: samples,
    );
  }

  /// Ends the recording and shows it, ready to replay.
  Future<void> stopRecording() async {
    final clip = _finishRecording();
    if (clip != null) await openClip(clip, play: false);
    notifyListeners();
  }

  /// Puts [clip] on the charts in place of the microphone.
  Future<void> openClip(AudioClip clip, {bool play = true}) async {
    // A clip takes the place of the microphone, which a noise log needs.
    if (_sweepRunning || isLoggingNoise) return;
    if (_generatorPlaying) await toggleGenerator();
    _recordingClip = false;
    _clip = clip;
    _replaying = true;
    _replayPos = 0;
    _isPaused = true;
    _stopDemoFeed();
    await _stopMicrophone();
    clearSpectrogram();
    resetPeakHold();
    resetLaeq();
    try {
      await _replayPlayer.setReleaseMode(ReleaseMode.stop);
      await _replayPlayer
          .setSource(BytesSource(clip.toWav(), mimeType: 'audio/wav'))
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // The charts still work when the phone cannot play the sound.
    }
    if (play) await playReplay();
    notifyListeners();
  }

  Future<void> playReplay() async {
    final clip = _clip;
    if (clip == null || !_replaying) return;
    if (_replayPos >= clip.samples.length) _replayPos = 0;
    _isPaused = false;
    notifyListeners();
    try {
      await _replayPlayer.seek(Duration(milliseconds: (replayPositionSec * 1000).round()));
      await _replayPlayer.resume();
    } catch (_) {}
    if (_isPaused || !_replaying) return;
    _replayStart = _replayPos;
    _replayClock
      ..reset()
      ..start();
    _replayTimer?.cancel();
    _replayTimer = Timer.periodic(const Duration(milliseconds: 20), (_) => _feedReplay());
  }

  void _feedReplay() {
    final samples = _clip!.samples;
    final end = math.min(
      samples.length,
      _replayStart + _replayClock.elapsedMicroseconds * sampleRate ~/ 1000000,
    );
    // After a long stall only the newest part matters to the charts.
    if (end - _replayPos > _ringBuffer.length) _replayPos = end - _ringBuffer.length;
    while (_replayPos < end) {
      _pushSample(samples[_replayPos++]);
    }
    if (end == samples.length) pauseReplay();
  }

  void pauseReplay() {
    _replayTimer?.cancel();
    _replayClock.stop();
    _isPaused = true;
    _replayPlayer.pause().catchError((_) {});
    notifyListeners();
  }

  /// Moves to a point in the clip, from 0 to 1.
  Future<void> seekReplay(double fraction) async {
    final clip = _clip;
    if (clip == null) return;
    final wasPlaying = !_isPaused;
    pauseReplay();
    _replayPos = (fraction.clamp(0.0, 1.0) * clip.samples.length).floor();
    if (wasPlaying) await playReplay();
    notifyListeners();
  }

  /// Closes the clip and listens to the microphone again.
  Future<void> closeReplay() async {
    if (!_replaying) return;
    pauseReplay();
    _replaying = false;
    _clip = null;
    _isPaused = false;
    clearSpectrogram();
    resetLaeq();
    try {
      await _replayPlayer.release();
    } catch (_) {}
    if (_isRunning) {
      if (_settings.useDemoMode) {
        _startDemoFeed();
      } else {
        await _tryStartMicrophone();
      }
    }
    resetPeakHold();
  }

  /// Captures the currently displayed RTA spectrum as a saved reference curve.
  Future<MeasurementCurve> snapshotCurrentRta({String? customName}) async {
    final numPts = 280;
    final freqs = Float64List(numPts);
    final mags = Float64List(numPts);
    final binHz = sampleRate / _settings.fftSize;
    final logMin = DspEngine.log10(20.0);
    final logMax = DspEngine.log10(20000.0);

    for (int i = 0; i < numPts; i++) {
      final f = math.pow(10.0, logMin + (i / (numPts - 1)) * (logMax - logMin)).toDouble();
      final exactBin = (f / binHz).clamp(1.0, _displayFastDb.length - 2.0);
      final b0 = exactBin.floor();
      final frac = exactBin - b0;
      freqs[i] = f;
      mags[i] = _displayFastDb[b0] * (1.0 - frac) + _displayFastDb[b0 + 1] * frac;
    }

    final curve = MeasurementCurve(
      id: 'rta_${DateTime.now().millisecondsSinceEpoch}',
      name: customName ?? 'RTA Snap #${_savedCurves.length + 1}',
      timestamp: DateTime.now(),
      colorValue: AppThemes.curvePalette[_savedCurves.length % AppThemes.curvePalette.length],
      frequencies: freqs,
      magnitudesDb: mags,
      sampleRate: sampleRate,
      channel: OutputChannel.both,
      visible: true,
      sourceLabel: MeasurementCurve.sourceRta,
      projectId: activeProject?.id,
    );
    _savedCurves = [curve, ..._savedCurves];
    await StorageService.saveCurves(_savedCurves);
    notifyListeners();
    return curve;
  }

  // Curves management
  void toggleCurveVisibility(String id) {
    for (final c in _savedCurves) {
      if (c.id == id) {
        c.visible = !c.visible;
        break;
      }
    }
    StorageService.saveCurves(_savedCurves);
    notifyListeners();
  }

  void setAllCurvesVisible(bool visible) {
    for (final c in _savedCurves) {
      c.visible = visible;
    }
    StorageService.saveCurves(_savedCurves);
    notifyListeners();
  }

  void renameCurve(String id, String name) {
    for (final c in _savedCurves) {
      if (c.id == id && name.trim().isNotEmpty) {
        c.name = name.trim();
        break;
      }
    }
    StorageService.saveCurves(_savedCurves);
    notifyListeners();
  }

  void deleteCurve(String id) {
    _savedCurves.removeWhere((c) => c.id == id);
    if (_selectedImpulseCurveId == id) {
      _selectedImpulseCurveId = activeImpulseCurve?.id;
    }
    if (_diffCurveAId == id) _diffCurveAId = null;
    if (_diffCurveBId == id) _diffCurveBId = null;
    StorageService.saveCurves(_savedCurves);
    notifyListeners();
  }

  // Projects
  Future<MeasurementProject> createProject(String name, {String notes = ''}) async {
    final project = MeasurementProject(
      id: 'project_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      notes: notes.trim(),
      createdAt: DateTime.now(),
    );
    _projects = [project, ..._projects];
    await StorageService.saveProjects(_projects);
    updateSettings(_settings.copyWith(activeProjectId: project.id));
    return project;
  }

  Future<void> updateProject(MeasurementProject project) async {
    _projects = [for (final p in _projects) p.id == project.id ? project : p];
    await StorageService.saveProjects(_projects);
    notifyListeners();
  }

  /// Removes the project. Its measurements stay in the full list.
  Future<void> deleteProject(String id) async {
    _projects = _projects.where((p) => p.id != id).toList();
    for (final c in _savedCurves) {
      if (c.projectId == id) c.projectId = null;
    }
    await StorageService.saveProjects(_projects);
    await StorageService.saveCurves(_savedCurves);
    if (_settings.activeProjectId == id) {
      updateSettings(_settings.copyWith(activeProjectId: ''));
    }
    notifyListeners();
  }

  void moveCurveToProject(String curveId, String? projectId) {
    for (final c in _savedCurves) {
      if (c.id == curveId) c.projectId = projectId;
    }
    StorageService.saveCurves(_savedCurves);
    notifyListeners();
  }

  /// Saves one response that combines several sweeps, or null for fewer than two.
  Future<MeasurementCurve?> saveAverage(List<String> curveIds, String name) async {
    final parts = _savedCurves.where((c) => curveIds.contains(c.id) && c.isResponse).toList();
    if (parts.length < 2) return null;
    final avg = CurveMath.average(parts);
    final curve = MeasurementCurve(
      id: 'avg_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      timestamp: DateTime.now(),
      colorValue: _nextColor(),
      frequencies: avg.frequencies,
      magnitudesDb: avg.magnitudesDb,
      sampleRate: sampleRate,
      sourceLabel: parts.any((c) => c.isDemo)
          ? MeasurementCurve.sourceDemo
          : MeasurementCurve.sourceAverage,
      projectId: activeProject?.id,
      snrDb: CurveMath.averageSnr(parts),
    );
    _savedCurves = [curve, ..._savedCurves];
    await StorageService.saveCurves(_savedCurves);
    notifyListeners();
    return curve;
  }

  int _nextColor() => AppThemes.curvePalette[_savedCurves.length % AppThemes.curvePalette.length];

  void selectImpulseCurve(String id) {
    _selectedImpulseCurveId = id;
    notifyListeners();
  }

  void setDiffCurves(String? idA, String? idB) {
    _diffCurveAId = idA;
    _diffCurveBId = idB;
    notifyListeners();
  }

  // Signal Generator (Noise + Tone)
  Future<void> setGeneratorConfig({
    GeneratorSourceType? source,
    double? frequencyHz,
    double? gain,
    OutputChannel? channel,
  }) async {
    _generatorSource = source ?? _generatorSource;
    _generatorFreqHz = (frequencyHz ?? _generatorFreqHz).clamp(20.0, 20000.0);
    _generatorGain = (gain ?? _generatorGain).clamp(0.0, 0.95);
    _generatorChannel = channel ?? _generatorChannel;
    notifyListeners();

    if (_generatorPlaying) {
      await _restartGeneratorPlayback();
    }
  }

  Future<void> toggleGenerator() async {
    if (_replaying) await closeReplay();
    if (_generatorPlaying) {
      _generatorPlaying = false;
      try {
        await _generatorPlayer.stop();
      } catch (_) {}
    } else {
      _generatorPlaying = true;
      await _restartGeneratorPlayback();
    }
    notifyListeners();
  }

  Future<void> _restartGeneratorPlayback() async {
    try {
      final wav = SignalGenerator.generateLoopWav(
        source: _generatorSource,
        frequencyHz: _generatorFreqHz,
        gain: _generatorGain,
        channel: _generatorChannel,
        sampleRate: sampleRate,
        durationSec: _generatorSource.isNoise ? 2.5 : 0.6,
      );
      await _generatorPlayer.stop();
      await _generatorPlayer.setReleaseMode(ReleaseMode.loop);
      await _generatorPlayer.play(BytesSource(wav, mimeType: 'audio/wav'));
    } catch (_) {
      // Gracefully keep UI state if platform audio output is unavailable
    }
  }

  // Sine sweep measurement
  static const _noiseCheckMs = 500;
  // Phones can take several hundred milliseconds to start playback.
  static const _tailMs = 1300;

  void clearLastSweep() {
    _lastSweep = null;
    notifyListeners();
  }

  void cancelSweep() {
    if (_sweepRunning) _sweepAborted = true;
  }

  /// Plays a sweep, records it, and saves the result only if it can be trusted.
  /// In demo mode it saves a built-in example that is marked as a demo.
  Future<SweepOutcome> runSineSweep({String? label}) async {
    if (_sweepRunning) return const SweepOutcome.failed(SweepFailure.interrupted);
    await closeReplay();
    _sweepRunning = true;
    _sweepAborted = false;
    _sweepProgress = 0.0;
    _lastSweep = null;
    notifyListeners();

    SweepOutcome outcome;
    try {
      if (!_settings.useDemoMode && !_micActive) await retryMicrophone();
      if (_settings.useDemoMode) {
        outcome = await _runDemoSweep(label);
      } else if (!_micActive) {
        outcome = const SweepOutcome.failed(SweepFailure.noMicrophone);
      } else {
        outcome = await _runRealSweep(label);
      }
    } catch (_) {
      outcome = const SweepOutcome.failed(SweepFailure.playback);
    }

    _capturingSweep = false;
    _sweepRecordedSamples.clear();
    _sweepRunning = false;
    _lastSweep = outcome;
    notifyListeners();
    return outcome;
  }

  Future<SweepOutcome> _runDemoSweep(String? label) async {
    final channel = _settings.sweepChannel;
    if (!await _waitForSweep((_settings.sweepDurationSec * 1000).round())) {
      return const SweepOutcome.failed(SweepFailure.interrupted);
    }
    final ir = _demoSource.generateDemoImpulseResponse(
      roomDecaySec: switch (channel) {
        OutputChannel.left => 0.36,
        OutputChannel.right => 0.44,
        OutputChannel.both => 0.41,
      },
    );
    return SweepOutcome.saved(await _saveSweep(ir, label: label, demo: true, quality: null));
  }

  Future<SweepOutcome> _runRealSweep(String? label) async {
    if (_generatorPlaying) await toggleGenerator();
    final durationSec = _settings.sweepDurationSec.clamp(1.0, 10.0);
    final generated = SignalGenerator.generateLogSweep(
      durationSec: durationSec,
      channel: _settings.sweepChannel,
      gain: 0.72,
      sampleRate: sampleRate,
    );
    final totalMs = _noiseCheckMs + (durationSec * 1000).round() + _tailMs;

    // Listen to the quiet room first, so the sweep can be compared with it.
    _sweepRecordedSamples.clear();
    _capturingSweep = true;
    if (!await _waitForSweep(_noiseCheckMs, totalMs: totalMs)) {
      return const SweepOutcome.failed(SweepFailure.interrupted);
    }
    final noise = Float64List.fromList(_sweepRecordedSamples);
    _sweepRecordedSamples.clear();

    await _sweepPlayer.stop();
    await _sweepPlayer.play(BytesSource(generated.wavBytes, mimeType: 'audio/wav'));
    final finished = await _waitForSweep(
      totalMs - _noiseCheckMs,
      offsetMs: _noiseCheckMs,
      totalMs: totalMs,
    );
    _capturingSweep = false;
    await _sweepPlayer.stop();
    if (!finished) return const SweepOutcome.failed(SweepFailure.interrupted);

    final recorded = Float64List.fromList(_sweepRecordedSamples);
    final level = SweepCheck.checkRecording(
      recorded: recorded,
      noise: noise,
      sampleRate: sampleRate,
      sweepSec: durationSec,
    );
    if (level.failure != null) return SweepOutcome.failed(level.failure!);

    final ir = DspEngine.deconvolveSweep(
      recorded: recorded,
      inverseFilter: generated.inverseFilter,
      sampleRate: sampleRate,
    );
    if (!SweepCheck.hasClearArrival(ir)) {
      return const SweepOutcome.failed(SweepFailure.notDetected);
    }
    return SweepOutcome.saved(
      await _saveSweep(
        ir,
        label: label,
        demo: false,
        quality: level.quality,
        recorded: recorded,
        noise: noise,
      ),
    );
  }

  /// Waits while updating progress. Returns false if the sweep was interrupted.
  Future<bool> _waitForSweep(int ms, {int offsetMs = 0, int? totalMs}) async {
    final watch = Stopwatch()..start();
    while (watch.elapsedMilliseconds < ms) {
      if (_sweepAborted || _disposed) return false;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      _sweepProgress = ((offsetMs + watch.elapsedMilliseconds) / (totalMs ?? ms)).clamp(0.0, 1.0);
      notifyListeners();
    }
    return !_sweepAborted;
  }

  Future<MeasurementCurve> _saveSweep(
    Float64List ir, {
    required String? label,
    required bool demo,
    required SweepQuality? quality,
    Float64List? recorded,
    Float64List? noise,
  }) async {
    final fr = DspEngine.frequencyResponseFromIr(
      ir,
      sampleRate,
      calibration: !demo && _settings.applyMicCalibration ? _calibration : null,
    );
    final channel = _settings.sweepChannel;
    final number = _savedCurves.where((c) => c.isResponse && c.impulseResponse != null).length + 1;
    final curve = MeasurementCurve(
      id: 'sweep_${DateTime.now().microsecondsSinceEpoch}',
      name: label ?? '${demo ? 'Demo' : 'Sweep'} $number (${channel.label})',
      timestamp: DateTime.now(),
      colorValue: _nextColor(),
      frequencies: fr.frequencies,
      magnitudesDb: fr.magnitudesDb,
      impulseResponse: ir,
      sampleRate: sampleRate,
      channel: channel,
      sourceLabel: demo ? MeasurementCurve.sourceDemo : MeasurementCurve.sourceSweep,
      metrics: DspEngine.analyzeImpulseResponse(ir, sampleRate),
      projectId: activeProject?.id,
      quality: quality,
      snrDb: recorded == null || noise == null || noise.isEmpty
          ? null
          : SweepCheck.signalToNoise(
              recorded: recorded,
              noise: noise,
              frequencies: fr.frequencies,
              sampleRate: sampleRate,
              irLength: ir.length,
            ),
    );
    _savedCurves = [curve, ..._savedCurves];
    _selectedImpulseCurveId = curve.id;
    await StorageService.saveCurves(_savedCurves);
    return curve;
  }

  @override
  void dispose() {
    _disposed = true;
    _sweepAborted = true;
    _frameTimer?.cancel();
    _demoTimer?.cancel();
    _micSub?.cancel();
    _recorder.dispose();
    _generatorPlayer.dispose();
    _sweepPlayer.dispose();
    _replayTimer?.cancel();
    _replayPlayer.dispose();
    super.dispose();
  }
}
