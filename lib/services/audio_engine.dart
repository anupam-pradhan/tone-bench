import 'dart:async';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:spectral_scan_pro/dsp/acoustics_lab.dart';
import 'package:spectral_scan_pro/dsp/demo_signal_source.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/dsp/signal_generator.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/services/session_logger.dart';
import 'package:spectral_scan_pro/services/storage_service.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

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
  final DemoSignalSource _demoSource = DemoSignalSource(sampleRate: sampleRate);

  StreamSubscription<Uint8List>? _micSub;
  Timer? _frameTimer;
  Timer? _demoTimer;
  DateTime _lastFrameTime = DateTime.now();

  bool _initialized = false;
  bool _isRunning = false;
  bool _isPaused = false;
  bool _micActive = false;
  bool _micPermissionDenied = false;
  String? _statusMessage;

  AppSettings _settings = const AppSettings();
  CalibrationProfile? _calibration;
  List<MeasurementCurve> _savedCurves = [];
  String? _selectedImpulseCurveId;
  String? _diffCurveAId;
  String? _diffCurveBId;

  // Ring buffer for incoming audio samples (max FFT size 16384)
  final Float64List _ringBuffer = Float64List(32768);
  int _ringWritePos = 0;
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
  double _splLogAccum = 0.0;
  double _splMinSession = 140.0;
  double _splMaxSession = 0.0;
  Float64List _latestWaveform = Float64List(2048);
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
  final List<double> _sweepRecordedSamples = [];

  // Getters
  bool get initialized => _initialized;
  bool get isRunning => _isRunning;
  bool get isPaused => _isPaused;
  bool get micActive => _micActive;
  bool get micPermissionDenied => _micPermissionDenied;
  bool get isDemoActive => _settings.useDemoMode || !_micActive;
  String? get statusMessage => _statusMessage;

  AppSettings get settings => _settings;
  CalibrationProfile? get calibration => _calibration;
  List<MeasurementCurve> get savedCurves => List.unmodifiable(_savedCurves);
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
  double get splMaxSession => _splMaxSession < 1 ? splFast : _splMaxSession;
  Float64List get latestWaveform => _latestWaveform;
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
    _savedCurves = await StorageService.loadCurves();
    _allocateSpectrumBuffers(_settings.fftSize);

    // Seed an example room sweep measurement on first launch so Impulse & Compare are immediately useful.
    if (_savedCurves.isEmpty) {
      final demoIr = _demoSource.generateDemoImpulseResponse();
      final fr = DspEngine.frequencyResponseFromIr(demoIr, sampleRate);
      final metrics = DspEngine.analyzeImpulseResponse(demoIr, sampleRate);
      final seedCurve = MeasurementCurve(
        id: 'seed_room_baseline',
        name: 'Reference Room (Demo)',
        timestamp: DateTime.now(),
        colorValue: AppThemes.curvePalette[1],
        frequencies: fr.frequencies,
        magnitudesDb: fr.magnitudesDb,
        impulseResponse: demoIr,
        sampleRate: sampleRate,
        channel: OutputChannel.both,
        visible: false,
        sourceLabel: 'Demo Sweep',
        metrics: metrics,
      );
      _savedCurves = [seedCurve];
      _selectedImpulseCurveId = seedCurve.id;
    } else if (activeImpulseCurve != null) {
      _selectedImpulseCurveId = activeImpulseCurve!.id;
    }

    _initialized = true;
    try {
      await _generatorPlayer.setReleaseMode(ReleaseMode.loop);
    } catch (_) {}

    // Auto-start cleanly (uses mic if granted, seamlessly runs Demo Mode otherwise).
    await start();
    notifyListeners();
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
    _statusMessage = null;

    if (!_settings.useDemoMode) {
      await _tryStartMicrophone();
    } else {
      _startDemoFeed();
    }

    _lastFrameTime = DateTime.now();
    _frameTimer?.cancel();
    _frameTimer = Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => _processFrame(),
    );
    notifyListeners();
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
    if (inBackground && _settings.autoReleaseMicInBackground) {
      await _stopMicrophone();
      _frameTimer?.cancel();
      _stopDemoFeed();
      notifyListeners();
    } else if (!inBackground && _isRunning) {
      if (!_settings.useDemoMode && !_micActive) {
        await _tryStartMicrophone();
      } else if (_settings.useDemoMode) {
        _startDemoFeed();
      }
      _lastFrameTime = DateTime.now();
      _frameTimer?.cancel();
      _frameTimer = Timer.periodic(
        const Duration(milliseconds: 33),
        (_) => _processFrame(),
      );
      notifyListeners();
    }
  }

  Future<void> _tryStartMicrophone() async {
    _stopDemoFeed();
    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        _micPermissionDenied = true;
        _micActive = false;
        _statusMessage = 'Mic unavailable — running live Demo Signal';
        _startDemoFeed();
        return;
      }

      const config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      );

      final stream = await _recorder.startStream(config);
      _micPermissionDenied = false;
      _micActive = true;
      _statusMessage = null;

      await _micSub?.cancel();
      _micSub = stream.listen(
        _ingestPcm16Bytes,
        onError: (_) {
          _micActive = false;
          _statusMessage = 'Mic stream error — switched to Demo Signal';
          _startDemoFeed();
          notifyListeners();
        },
        onDone: () {
          if (_isRunning && !_settings.useDemoMode && _micActive) {
            _micActive = false;
            notifyListeners();
          }
        },
      );
    } catch (_) {
      _micActive = false;
      _statusMessage = kIsWeb
          ? 'Browser mic blocked — running Demo Signal'
          : 'Mic unavailable — running Demo Signal';
      _startDemoFeed();
    }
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
    if (_capturingSweep) {
      _sweepRecordedSamples.add(sample);
    }
  }

  void _processFrame() {
    if (_isPaused) return;
    final fftSize = _settings.fftSize;
    if (_samplesAvailable < math.min(1024, fftSize)) return;

    final now = DateTime.now();
    final dt = (now.difference(_lastFrameTime).inMicroseconds / 1e6)
        .clamp(0.01, 0.25);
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

    // Compute weighted broadband RMS energy from FFT bins for accurate A/C/Z metering
    double weightedPower = 0.0;
    for (int i = 1; i < rawDb.length - 1; i++) {
      weightedPower += math.pow(10.0, rawDb[i] / 10.0).toDouble();
    }
    final weightedDb = weightedPower > 1e-16
        ? (10.0 * DspEngine.log10(weightedPower * 0.5)).clamp(-120.0, 0.0)
        : -120.0;

    // IEC 61672 Fast (125 ms) and Slow (1000 ms) time constants
    final fastAlpha = 1.0 - math.exp(-dt / 0.125);
    final slowAlpha = 1.0 - math.exp(-dt / 1.0);
    _fastLevelDb = _fastLevelDb + fastAlpha * (weightedDb - _fastLevelDb);
    _slowLevelDb = _slowLevelDb + slowAlpha * (weightedDb - _slowLevelDb);
    if (weightedDb > _peakHoldLevelDb) {
      _peakHoldLevelDb = weightedDb;
    } else if (_settings.peakHoldMode == PeakHoldMode.autoDecay) {
      _peakHoldLevelDb = math.max(
        weightedDb,
        _peakHoldLevelDb - _settings.peakDecayDbPerSec * dt,
      );
    }

    _laeqSumPower += math.pow(10.0, weightedDb / 10.0).toDouble();
    _laeqCount++;
    _laeqDb = (10.0 * DspEngine.log10(math.max(1e-16, _laeqSumPower / _laeqCount)))
        .clamp(-120.0, 0.0);

    // Record 60-second SPL timeline (240 points @ 250ms interval)
    final curSpl = splFast.clamp(0.0, 140.0);
    if (_laeqCount > 4) {
      if (curSpl < _splMinSession) _splMinSession = curSpl;
      if (curSpl > _splMaxSession) _splMaxSession = curSpl;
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
    _displayFastDb = DspEngine.applyOctaveSmoothing(
      _fastDb,
      _settings.octaveSmoothing,
    );
    _displaySlowDb = DspEngine.applyOctaveSmoothing(
      _slowDb,
      _settings.octaveSmoothing,
    );
    _displayPeakDb = DspEngine.applyOctaveSmoothing(
      _peakHoldDb,
      _settings.octaveSmoothing,
    );

    // Capture latest 2048 raw time-domain samples for the Oscilloscope
    final waveLen = math.min(2048, fftSize);
    final wave = Float64List(waveLen);
    wave.setRange(0, waveLen, frame, fftSize - waveLen);
    _latestWaveform = wave;

    // Peak & Harmonic detection on unsmoothed spectrum for crisp musical pitch accuracy
    _dominantPeak = DspEngine.findPeak(rawDb, sampleRate, fftSize);
    _topPeaks = DspEngine.findTopPeaks(rawDb, sampleRate, fftSize, count: 4);
    _thdResult = AcousticsLab.analyzeThd(rawDb, sampleRate, fftSize);

    // Log 1 Hz sample into persistent SessionLogger when active
    if (sessionLogger != null && sessionLogger!.isRecording) {
      _splLogAccum += dt;
      if (_splLogAccum >= 1.0) {
        _splLogAccum = 0.0;
        sessionLogger!.recordSample(
          splDb: splFast,
          peakDb: splPeak,
          dominantHz: _dominantPeak.frequency,
        );
      }
    }

    // Append a column to the scrolling spectrogram waterfall
    _pushSpectrogramColumn(rawDb, dt);

    notifyListeners();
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
    notifyListeners();
  }

  void clearSpectrogram() {
    _spectrogramColumns.clear();
    _specTimeElapsed = 0.0;
    _spectrogramRevision++;
    notifyListeners();
  }

  void updateSettings(AppSettings newSettings) {
    final fftChanged = newSettings.fftSize != _settings.fftSize;
    final demoChanged = newSettings.useDemoMode != _settings.useDemoMode;
    final specScaleChanged =
        newSettings.spectrogramLinear != _settings.spectrogramLinear;

    _settings = newSettings;

    if (fftChanged) {
      _allocateSpectrumBuffers(_settings.fftSize);
    }
    if (specScaleChanged) {
      clearSpectrogram();
    }
    if (demoChanged && _isRunning) {
      if (_settings.useDemoMode) {
        _stopMicrophone().then((_) {
          _statusMessage = null;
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
      colorValue:
          AppThemes.curvePalette[_savedCurves.length % AppThemes.curvePalette.length],
      frequencies: freqs,
      magnitudesDb: mags,
      sampleRate: sampleRate,
      channel: OutputChannel.both,
      visible: true,
      sourceLabel: 'RTA',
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

  // Logarithmic Sine Sweep Measurement
  Future<MeasurementCurve?> runSineSweep({String? label}) async {
    if (_sweepRunning) return null;
    _sweepRunning = true;
    _sweepProgress = 0.0;
    notifyListeners();

    final durationSec = _settings.sweepDurationSec.clamp(1.0, 10.0);
    final channel = _settings.sweepChannel;
    final generated = SignalGenerator.generateLogSweep(
      durationSec: durationSec,
      channel: channel,
      gain: 0.72,
      sampleRate: sampleRate,
    );

    final totalWaitMs = ((durationSec + 0.45) * 1000).round();
    final useSimulated = isDemoActive;

    if (!useSimulated) {
      _sweepRecordedSamples.clear();
      _capturingSweep = true;
      try {
        await _sweepPlayer.stop();
        await _sweepPlayer.play(
          BytesSource(generated.wavBytes, mimeType: 'audio/wav'),
        );
      } catch (_) {}
    }

    final start = DateTime.now();
    while (true) {
      await Future.delayed(const Duration(milliseconds: 60));
      final elapsed = DateTime.now().difference(start).inMilliseconds;
      _sweepProgress = (elapsed / totalWaitMs).clamp(0.0, 1.0);
      notifyListeners();
      if (elapsed >= totalWaitMs) break;
    }

    _capturingSweep = false;
    try {
      await _sweepPlayer.stop();
    } catch (_) {}

    Float64List ir;
    if (!useSimulated && _sweepRecordedSamples.length > sampleRate ~/ 2) {
      final rec = Float64List.fromList(_sweepRecordedSamples);
      ir = DspEngine.deconvolveSweep(
        recorded: rec,
        inverseFilter: generated.inverseFilter,
        sampleRate: sampleRate,
      );
    } else {
      // Produce a realistic room impulse response with subtle variation per channel/run
      final decay = switch (channel) {
        OutputChannel.left => 0.36,
        OutputChannel.right => 0.44,
        OutputChannel.both => 0.41,
      };
      ir = _demoSource.generateDemoImpulseResponse(roomDecaySec: decay);
      // Slight realistic frequency coloring for left vs right demo sweeps
      final rng = math.Random(DateTime.now().millisecondsSinceEpoch);
      final rippleIdx = (sampleRate * (0.008 + rng.nextDouble() * 0.012)).round();
      if (rippleIdx < ir.length) {
        ir[rippleIdx] += (rng.nextDouble() - 0.5) * 0.25;
      }
    }

    final fr = DspEngine.frequencyResponseFromIr(
      ir,
      sampleRate,
      calibration: _settings.applyMicCalibration ? _calibration : null,
    );
    final metrics = DspEngine.analyzeImpulseResponse(ir, sampleRate);

    final curve = MeasurementCurve(
      id: 'sweep_${DateTime.now().millisecondsSinceEpoch}',
      name: label ?? 'Sweep (${channel.label}) #${_savedCurves.length + 1}',
      timestamp: DateTime.now(),
      colorValue:
          AppThemes.curvePalette[_savedCurves.length % AppThemes.curvePalette.length],
      frequencies: fr.frequencies,
      magnitudesDb: fr.magnitudesDb,
      impulseResponse: ir,
      sampleRate: sampleRate,
      channel: channel,
      visible: true,
      sourceLabel: useSimulated ? 'Demo Sweep' : 'Sweep',
      metrics: metrics,
    );

    _savedCurves = [curve, ..._savedCurves];
    _selectedImpulseCurveId = curve.id;
    await StorageService.saveCurves(_savedCurves);

    _sweepRunning = false;
    _sweepProgress = 1.0;
    notifyListeners();
    return curve;
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _demoTimer?.cancel();
    _micSub?.cancel();
    _recorder.dispose();
    _generatorPlayer.dispose();
    _sweepPlayer.dispose();
    super.dispose();
  }
}
