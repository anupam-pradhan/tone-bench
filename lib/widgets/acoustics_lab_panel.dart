import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spectral_scan_pro/dsp/acoustics_lab.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/dsp/peq_optimizer.dart';
import 'package:spectral_scan_pro/dsp/wav_decoder.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/services/session_logger.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class AcousticsLabPanel extends StatefulWidget {
  const AcousticsLabPanel({
    super.key,
    required this.engine,
    required this.logger,
    required this.theme,
    required this.isProUnlocked,
    required this.onRequestUnlock,
  });

  final AudioEngine engine;
  final SessionLogger logger;
  final StudioThemePreset theme;
  final bool isProUnlocked;
  final VoidCallback onRequestUnlock;

  @override
  State<AcousticsLabPanel> createState() => _AcousticsLabPanelState();
}

class _AcousticsLabPanelState extends State<AcousticsLabPanel> {
  int _tab = 0; // 0=Modes, 1=Auto-PEQ, 2=THD, 3=1/3-Oct, 4=Noise Log, 5=WAV
  bool _useFeet = false;

  // WAV analyzer state
  String? _wavName;
  DecodedWav? _wavData;
  PeakInfo? _wavPeak;
  double _wavRmsDb = -120;
  String? _wavError;

  AudioEngine get engine => widget.engine;
  SessionLogger get logger => widget.logger;
  StudioThemePreset get t => widget.theme;

  Future<void> _pickAndAnalyzeWav() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['wav'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      final decoded = WavDecoder.decode(bytes);
      if (decoded == null) {
        setState(() => _wavError = 'Unsupported WAV format (use 8/16/24-bit PCM or 32-bit float).');
        return;
      }

      // Analyze center chunk with 4096-pt FFT
      const fftSize = 4096;
      final mags = DspEngine.computeMagnitudeDb(
        samples: decoded.monoSamples,
        fftSize: fftSize,
        sampleRate: decoded.sampleRate,
        windowType: WindowType.hann,
        weighting: FrequencyWeighting.z,
      );
      final peak = DspEngine.findPeak(mags, decoded.sampleRate, fftSize);
      double sumSq = 0;
      for (int i = 0; i < decoded.monoSamples.length; i++) {
        sumSq += decoded.monoSamples[i] * decoded.monoSamples[i];
      }
      final rms = math.sqrt(sumSq / decoded.monoSamples.length);

      setState(() {
        _wavName = file.name;
        _wavData = decoded;
        _wavPeak = peak;
        _wavRmsDb = rms > 1e-8 ? 20.0 * DspEngine.log10(rms) : -120.0;
        _wavError = null;
      });
    } catch (_) {
      setState(() => _wavError = 'Could not read WAV file.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _subTab(0, Icons.meeting_room_rounded, 'Room Modes'),
                const SizedBox(width: 6),
                _subTab(1, Icons.auto_fix_high_rounded, 'Auto-PEQ', locked: !widget.isProUnlocked),
                const SizedBox(width: 6),
                _subTab(2, Icons.blur_on_rounded, 'THD & SINAD'),
                const SizedBox(width: 6),
                _subTab(3, Icons.table_chart_rounded, '1/3-Oct Table'),
                const SizedBox(width: 6),
                _subTab(4, Icons.history_rounded, 'Noise Log'),
                const SizedBox(width: 6),
                _subTab(5, Icons.audio_file_rounded, 'WAV Analyzer', locked: !widget.isProUnlocked),
              ],
            ),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: KeyedSubtree(
              key: ValueKey('${_tab}_${widget.isProUnlocked}'),
              child: switch (_tab) {
                0 => _buildRoomModesTab(),
                1 => widget.isProUnlocked ? _buildAutoPeqTab() : _buildLockedCard('Auto-PEQ Room Correction', 'Automatically compute parametric EQ cuts for Equalizer APO, MiniDSP & WiiM from your sweep curve.'),
                2 => _buildThdTab(),
                3 => _buildOctaveTableTab(),
                4 => _buildLoggerTab(),
                _ => widget.isProUnlocked ? _buildWavAnalyzerTab() : _buildLockedCard('Offline WAV File Analyzer', 'Import 8/16/24-bit PCM or 32-bit Float .WAV files to inspect peak Hz, note, RMS, and FFT metrics.'),
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLockedCard(String title, String description) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: t.secondary.withValues(alpha: 0.45)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_open_rounded, size: 36, color: t.secondary),
              const SizedBox(height: 10),
              Text(title, style: TextStyle(color: t.textPrimary, fontSize: 16, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(description, style: TextStyle(color: t.textSecondary, fontSize: 12.2, height: 1.4), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.onRequestUnlock,
                icon: const Icon(Icons.ondemand_video_rounded, size: 18),
                label: const Text('Unlock Free (3 Videos) or Pro'),
                style: FilledButton.styleFrom(
                  backgroundColor: t.secondary,
                  foregroundColor: const Color(0xFF140D04),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _subTab(int idx, IconData icon, String label, {bool locked = false}) {
    final active = _tab == idx;
    return InkWell(
      onTap: () => setState(() => _tab = idx),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? t.primary.withValues(alpha: 0.16) : t.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? t.primary : t.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(locked ? Icons.lock_rounded : icon, size: 13.5, color: active ? t.primary : (locked ? t.secondary : t.textSecondary)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active ? t.primary : t.textSecondary,
                fontSize: 11.1,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoPeqTab() {
    final curve = engine.activeImpulseCurve ?? (engine.savedCurves.isNotEmpty ? engine.savedCurves.first : null);
    if (curve == null) {
      return Center(
        child: Text(
          'Run a Sine Sweep first to calculate room Auto-PEQ filters.',
          style: TextStyle(color: t.textSecondary, fontSize: 13),
        ),
      );
    }

    final bands = PeqOptimizer.computeAutoPeq(curve: curve);
    final configText = PeqOptimizer.formatEqualizerApoConfig(curve.name, bands);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_fix_high_rounded, color: t.primary, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Auto-PEQ (${curve.name})',
                        style: TextStyle(color: t.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: configText));
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied Equalizer APO config to clipboard!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Copy', style: TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
                Text(
                  'Parametric filters compatible with Equalizer APO, MiniDSP, WiiM & AVR PEQ (30–600 Hz modal range).',
                  style: TextStyle(color: t.textSecondary, fontSize: 11.2),
                ),
                const SizedBox(height: 10),
                for (final b in bands)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: t.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: t.border),
                    ),
                    child: Row(
                      children: [
                        Text('PK #${b.index}', style: AppThemes.monoStyle.copyWith(color: t.textMuted, fontSize: 10.5, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 10),
                        Text('${b.frequencyHz.toStringAsFixed(1)} Hz', style: AppThemes.monoStyle.copyWith(color: t.primary, fontSize: 12, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text(
                          '${b.gainDb >= 0 ? '+' : ''}${b.gainDb.toStringAsFixed(1)} dB',
                          style: AppThemes.monoStyle.copyWith(color: b.gainDb < 0 ? t.danger : t.success, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 12),
                        Text('Q ${b.q.toStringAsFixed(1)}', style: AppThemes.monoStyle.copyWith(color: t.secondary, fontSize: 11)),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      final bytes = Uint8List.fromList(utf8.encode(configText));
                      await SharePlus.instance.share(
                        ShareParams(
                          files: [
                            XFile.fromData(
                              bytes,
                              mimeType: 'text/plain',
                              name: 'spectralscan_autopeq.txt',
                            ),
                          ],
                          text: 'SpectralScan Pro Equalizer APO PEQ',
                        ),
                      );
                    },
                    icon: const Icon(Icons.ios_share_rounded, size: 16),
                    label: const Text('Export Equalizer APO (.txt)'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWavAnalyzerTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: t.border),
            ),
            child: Column(
              children: [
                Icon(Icons.audio_file_rounded, size: 36, color: t.primary),
                const SizedBox(height: 8),
                Text(
                  _wavName ?? 'Import & Analyze WAV File',
                  style: TextStyle(color: t.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Decodes 8/16/24-bit PCM & 32-bit IEEE Float WAV files offline in pure Dart.',
                  style: TextStyle(color: t.textSecondary, fontSize: 11.4),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _pickAndAnalyzeWav,
                  icon: const Icon(Icons.folder_open_rounded, size: 17),
                  label: const Text('Select .WAV File'),
                ),
                if (_wavError != null) ...[
                  const SizedBox(height: 10),
                  Text(_wavError!, style: TextStyle(color: t.danger, fontSize: 11.5)),
                ],
                if (_wavData != null && _wavPeak != null) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _kpi('RATE', '${_wavData!.sampleRate ~/ 1000} kHz', t.primary),
                      const SizedBox(width: 6),
                      _kpi('BIT', '${_wavData!.bitsPerSample}-bit', t.secondary),
                      const SizedBox(width: 6),
                      _kpi('LEN', '${_wavData!.durationSec.toStringAsFixed(1)}s', t.slowLine),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _kpi('PEAK HZ', _wavPeak!.formattedFreq, t.primary),
                      const SizedBox(width: 6),
                      _kpi('NOTE', _wavPeak!.noteLabel, t.secondary),
                      const SizedBox(width: 6),
                      _kpi('RMS', '${_wavRmsDb.toStringAsFixed(1)} dB', t.success),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomModesTab() {
    final s = engine.settings;
    final modes = AcousticsLab.computeRoomModes(
      lengthM: s.roomLengthM,
      widthM: s.roomWidthM,
      heightM: s.roomHeightM,
      maxFreqHz: 250,
    );
    final schroeder = AcousticsLab.schroederFrequencyHz(
      lengthM: s.roomLengthM,
      widthM: s.roomWidthM,
      heightM: s.roomHeightM,
    );
    final unit = _useFeet ? 'ft' : 'm';
    final mult = _useFeet ? 3.28084 : 1.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Room Dimensions', style: TextStyle(color: t.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('m')),
                        ButtonSegment(value: true, label: Text('ft')),
                      ],
                      selected: {_useFeet},
                      onSelectionChanged: (v) => setState(() => _useFeet = v.first),
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        textStyle: WidgetStatePropertyAll(AppThemes.monoStyle.copyWith(fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _dimSlider('Length', '${(s.roomLengthM * mult).toStringAsFixed(1)} $unit', s.roomLengthM, 2.0, 15.0,
                    (v) => engine.updateSettings(s.copyWith(roomLengthM: v))),
                _dimSlider('Width', '${(s.roomWidthM * mult).toStringAsFixed(1)} $unit', s.roomWidthM, 2.0, 12.0,
                    (v) => engine.updateSettings(s.copyWith(roomWidthM: v))),
                _dimSlider('Height', '${(s.roomHeightM * mult).toStringAsFixed(1)} $unit', s.roomHeightM, 2.0, 6.0,
                    (v) => engine.updateSettings(s.copyWith(roomHeightM: v))),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _badge('Vol ${(s.roomLengthM * s.roomWidthM * s.roomHeightM).toStringAsFixed(0)} m³', t.primary),
                    const SizedBox(width: 8),
                    _badge('Schroeder ~${schroeder.round()} Hz', t.secondary),
                  ],
                ),
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Overlay Axial Modes on RTA & Sweep', style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w600)),
                    subtitle: Text('Shows predicted standing waves directly on your graphs', style: TextStyle(color: t.textSecondary, fontSize: 10.8)),
                    value: s.showRoomModeOverlay,
                    onChanged: (v) => engine.updateSettings(s.copyWith(showRoomModeOverlay: v)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: t.border)),
            child: Row(
              children: [
                Icon(Icons.chair_rounded, color: t.success, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sweet-spot tip (38% rule): place listening chair ${(s.roomLengthM * 0.38 * mult).toStringAsFixed(2)} $unit from the front or back wall to reduce bass nulls.',
                    style: TextStyle(color: t.textSecondary, fontSize: 11.4, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text('PREDICTED STANDING WAVES (${modes.length} BELOW 250 HZ)', style: TextStyle(color: t.textMuted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: modes.take(18).length,
              separatorBuilder: (_, _) => Divider(color: t.border, height: 1),
              itemBuilder: (_, i) {
                final m = modes[i];
                final col = switch (m.type) {
                  RoomModeType.axial => t.danger,
                  RoomModeType.tangential => t.warning,
                  RoomModeType.oblique => t.primary,
                };
                final trap = AcousticsLab.acousticsForFrequency(m.frequencyHz);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 68,
                        child: Text('${m.frequencyHz.toStringAsFixed(1)} Hz', style: AppThemes.monoStyle.copyWith(color: col, fontSize: 12.2, fontWeight: FontWeight.w700)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(5)),
                        child: Text(m.dimensionLabel, style: TextStyle(color: col, fontSize: 9.8, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 8),
                      Text(m.indexLabel, style: AppThemes.monoStyle.copyWith(color: t.textMuted, fontSize: 10.5)),
                      const Spacer(),
                      Text('¼λ ${trap.quarterWaveCm.round()}cm', style: AppThemes.monoStyle.copyWith(color: t.textSecondary, fontSize: 10.2)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThdTab() {
    final thd = engine.thdResult;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: t.border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.blur_on_rounded, size: 18, color: t.primary),
                const SizedBox(width: 6),
                Text('Real-Time Harmonic Distortion (THD)', style: TextStyle(color: t.textPrimary, fontSize: 13.8, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _kpi('THD %', '${thd.thdPercent.toStringAsFixed(2)}%', t.secondary),
                const SizedBox(width: 8),
                _kpi('THD dB', '${thd.thdDb.toStringAsFixed(1)} dB', t.primary),
                const SizedBox(width: 8),
                _kpi('SINAD', '${thd.sinadDb.toStringAsFixed(1)} dB', t.success),
                const SizedBox(width: 8),
                _kpi('FLOOR', '${thd.noiseFloorDb.toStringAsFixed(0)} dB', t.textSecondary),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'FUNDAMENTAL: ${thd.fundamentalHz >= 20 ? '${thd.fundamentalHz.toStringAsFixed(1)} Hz (${thd.fundamentalDb.toStringAsFixed(1)} dBFS)' : '--'}',
              style: AppThemes.monoStyle.copyWith(color: t.textMuted, fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < thd.harmonicLevelsDb.length; i++) ...[
              _harmonicBar('H${i + 2}', thd.fundamentalHz * (i + 2), thd.harmonicLevelsDb[i]),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 6),
            Text('Tip: Play a clean 1 kHz Sine tone into a speaker or amp to measure distortion & harmonic coloration.', style: TextStyle(color: t.textMuted, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildOctaveTableTab() {
    final fftSize = (engine.fastDb.length - 1) * 2;
    final bands = DspEngine.computeThirdOctaveBands(engine.fastDb, AudioEngine.sampleRate, fftSize);
    final centers = DspEngine.thirdOctaveCenters;

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: centers.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (_, i) {
        final fc = centers[i];
        final db = bands[i];
        final norm = ((db + 110.0) / 110.0).clamp(0.0, 1.0);
        final freqLabel = fc >= 1000
            ? '${(fc / 1000).toStringAsFixed(fc % 1000 == 0 ? 0 : 1)} kHz'
            : '${fc.toStringAsFixed(fc % 1 == 0 ? 0 : 1)} Hz';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(9), border: Border.all(color: t.border)),
          child: Row(
            children: [
              SizedBox(width: 58, child: Text(freqLabel, style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 10.8, fontWeight: FontWeight.w700))),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: norm, minHeight: 8, backgroundColor: t.surfaceElevated, valueColor: AlwaysStoppedAnimation(db > -18 ? t.warning : t.primary)),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 54, child: Text('${db.toStringAsFixed(1)} dB', textAlign: TextAlign.right, style: AppThemes.monoStyle.copyWith(color: t.secondary, fontSize: 10.5, fontWeight: FontWeight.w700))),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoggerTab() {
    return ListenableBuilder(
      listenable: logger,
      builder: (context, _) {
        final rec = logger.isRecording;
        final sessions = logger.sessions;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: rec ? t.danger.withValues(alpha: 0.6) : t.border),
                ),
                child: Row(
                  children: [
                    Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: rec ? t.danger : t.textMuted)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(rec ? 'Logging Noise Session…' : 'SPL Exposure Session Logger', style: TextStyle(color: t.textPrimary, fontSize: 13.8, fontWeight: FontWeight.w700)),
                          Text(
                            rec ? '${logger.activeSampleCount} samples • ${logger.activeDurationSec.toStringAsFixed(0)}s elapsed (1 Hz)' : 'Record dB/LAeq logs for concerts, workplaces or noise complaints',
                            style: TextStyle(color: t.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () async {
                        if (rec) {
                          await logger.stopAndSave();
                        } else {
                          logger.startSession();
                        }
                      },
                      icon: Icon(rec ? Icons.stop_rounded : Icons.fiber_manual_record_rounded, size: 16),
                      label: Text(rec ? 'Save' : 'Log'),
                      style: FilledButton.styleFrom(
                        backgroundColor: rec ? t.danger : t.primary,
                        foregroundColor: rec ? Colors.white : (t.isDark ? const Color(0xFF061014) : Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('SAVED SESSIONS (${sessions.length})', style: TextStyle(color: t.textMuted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
              const SizedBox(height: 8),
              if (sessions.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: t.border)),
                  child: Text('No logged sessions yet. Tap "Log" above to start recording timestamped SPL exposure data.', style: TextStyle(color: t.textSecondary, fontSize: 12), textAlign: TextAlign.center),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final s = sessions[i];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: t.border)),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.name, style: TextStyle(color: t.textPrimary, fontSize: 13, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  '${s.durationSec.toStringAsFixed(0)}s • MIN ${s.minDb.toStringAsFixed(1)} • LAeq ${s.laeqDb.toStringAsFixed(1)} • MAX ${s.maxDb.toStringAsFixed(1)} dB',
                                  style: AppThemes.monoStyle.copyWith(color: t.textSecondary, fontSize: 10.2),
                                ),
                              ],
                            ),
                          ),
                          IconButton(tooltip: 'Export CSV', onPressed: () => logger.exportSessionCsv(s), icon: Icon(Icons.download_rounded, color: t.primary, size: 19)),
                          IconButton(tooltip: 'Delete', onPressed: () => logger.deleteSession(s.id), icon: Icon(Icons.delete_outline_rounded, color: t.textMuted, size: 19)),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _dimSlider(String label, String val, double current, double min, double max, ValueChanged<double> onChanged) =>
      Row(
        children: [
          SizedBox(width: 52, child: Text(label, style: TextStyle(color: t.textSecondary, fontSize: 12))),
          Expanded(child: Slider(value: current.clamp(min, max), min: min, max: max, onChanged: onChanged)),
          SizedBox(width: 52, child: Text(val, textAlign: TextAlign.right, style: AppThemes.monoStyle.copyWith(color: t.primary, fontSize: 11.5, fontWeight: FontWeight.w700))),
        ],
      );

  Widget _badge(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8), border: Border.all(color: color.withValues(alpha: 0.4))),
        child: Text(text, style: AppThemes.monoStyle.copyWith(color: color, fontSize: 10.2, fontWeight: FontWeight.w700)),
      );

  Widget _kpi(String label, String val, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(color: t.surfaceElevated, borderRadius: BorderRadius.circular(11), border: Border.all(color: t.border)),
          child: Column(
            children: [
              Text(label, style: TextStyle(color: t.textMuted, fontSize: 9, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(val, style: AppThemes.monoStyle.copyWith(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      );

  Widget _harmonicBar(String label, double hz, double dbc) {
    final norm = ((dbc + 90.0) / 90.0).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(width: 28, child: Text(label, style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 11, fontWeight: FontWeight.w700))),
        SizedBox(width: 58, child: Text(hz >= 20 ? '${hz >= 1000 ? '${(hz / 1000).toStringAsFixed(1)}k' : hz.round()}Hz' : '--', style: AppThemes.monoStyle.copyWith(color: t.textMuted, fontSize: 10))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: norm, minHeight: 8, backgroundColor: t.surfaceElevated, valueColor: AlwaysStoppedAnimation(dbc > -30 ? t.danger : t.secondary)),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 58, child: Text('${dbc.toStringAsFixed(1)} dBc', textAlign: TextAlign.right, style: AppThemes.monoStyle.copyWith(color: t.textSecondary, fontSize: 10.2))),
      ],
    );
  }
}
