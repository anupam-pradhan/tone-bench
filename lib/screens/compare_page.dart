import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/curve_math.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/settings_page.dart' show chooseFrom;
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/response_chart.dart';
import 'package:tonebench/widgets/ui_kit.dart';

/// Puts two sweeps side by side and shows what changed.
class ComparePage extends StatefulWidget {
  const ComparePage({super.key, required this.engine});
  final AudioEngine engine;

  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  late final List<MeasurementCurve> _curves = widget.engine.projectCurves
      .where((c) => c.isResponse)
      .toList();
  late MeasurementCurve _before = _curves[1];
  late MeasurementCurve _after = _curves[0];

  @override
  Widget build(BuildContext context) {
    final t = AppThemes.byId(widget.engine.settings.themeId);
    final lines = [
      ChartLine(_before.frequencies, _before.magnitudesDb, t.slowLine),
      ChartLine(_after.frequencies, _after.magnitudesDb, t.fastLine),
    ];
    final (lo, hi) = ResponseChartPainter.rangeFor(lines);
    final change = [ChartLine(_before.frequencies, CurveMath.change(_before, _after), t.secondary)];
    final (dLo, dHi) = ResponseChartPainter.rangeFor(change, minSpan: 20);
    final a = DspEngine.analyzeRoomResponse(_before);
    final b = DspEngine.analyzeRoomResponse(_after);
    final better = a.flatnessDb - b.flatnessDb;

    return AppPage(
      theme: t,
      title: tr('Before and after'),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          _picker(t, tr('Before'), _before, t.slowLine, (c) => _before = c),
          const SizedBox(height: 8),
          _picker(t, tr('After'), _after, t.fastLine, (c) => _after = c),
          const SizedBox(height: 18),
          Text(
            better.abs() < 0.5
                ? tr('About as even as before')
                : (better > 0
                      ? tr('More even by {n} dB', {'n': better.toStringAsFixed(1)})
                      : tr('Less even by {n} dB', {'n': (-better).toStringAsFixed(1)})),
            style: TextStyle(color: t.textPrimary, fontSize: 22, fontWeight: FontWeight.w700),
          ),
          if (_before.isDemo || _after.isDemo)
            Text(
              tr('Includes demo data that does not describe a real room.'),
              style: TextStyle(color: t.warning, fontSize: 14),
            ),
          const SizedBox(height: 12),
          _chart(tr('Response chart'), lines, t, lo, hi, 230),
          SectionTitle(tr('Change'), theme: t),
          _chart(tr('Change chart'), change, t, dLo, dHi.clamp(10, 80), 170, zero: true),
          const SizedBox(height: 16),
          for (final (label, x, y) in [
            (
              tr('Evenness'),
              '±${a.flatnessDb.toStringAsFixed(1)} dB',
              '±${b.flatnessDb.toStringAsFixed(1)} dB',
            ),
            (tr('Bass down to'), '${a.lowExtHz.round()} Hz', '${b.lowExtHz.round()} Hz'),
            (
              tr('Bass peak'),
              '${a.worstModeDb.toStringAsFixed(1)} dB',
              '${b.worstModeDb.toStringAsFixed(1)} dB',
            ),
            if (_before.metrics != null && _after.metrics != null)
              (
                tr('Echo time'),
                '${(_before.metrics!.rt60Ms / 1000).toStringAsFixed(2)} s',
                '${(_after.metrics!.rt60Ms / 1000).toStringAsFixed(2)} s',
              ),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label, style: TextStyle(color: t.textSecondary, fontSize: 14)),
                  ),
                  Text(x, style: AppThemes.monoStyle.copyWith(color: t.slowLine, fontSize: 14)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward_rounded, size: 16, color: t.textMuted),
                  ),
                  Text(y, style: AppThemes.monoStyle.copyWith(color: t.fastLine, fontSize: 14)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _chart(
    String label,
    List<ChartLine> lines,
    StudioThemePreset t,
    double lo,
    double hi,
    double height, {
    bool zero = false,
  }) => Semantics(
    label: label,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: ResponseChartPainter(
          lines: lines,
          colors: ChartColors.of(t),
          minDb: lo,
          maxDb: hi,
          markZero: zero,
        ),
      ),
    ),
  );

  Widget _picker(
    StudioThemePreset t,
    String title,
    MeasurementCurve value,
    Color color,
    ValueChanged<MeasurementCurve> set,
  ) => AppCard(
    theme: t,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    onTap: () async {
      final c = await chooseFrom<MeasurementCurve>(
        context,
        t,
        title: title,
        values: _curves,
        selected: value,
        label: (c) => c.name,
      );
      if (c != null) setState(() => set(c));
    },
    child: Row(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Text(title, style: TextStyle(color: t.textSecondary, fontSize: 14)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value.name,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: t.textPrimary, fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        const Icon(Icons.unfold_more_rounded),
      ],
    ),
  );
}
