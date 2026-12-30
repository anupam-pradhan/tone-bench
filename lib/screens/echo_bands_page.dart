import 'package:material_ui/material_ui.dart';
import 'package:tonebench/dsp/echo_bands.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

/// How long echoes last at each pitch, from a saved sweep.
class EchoBandsPage extends StatefulWidget {
  const EchoBandsPage({super.key, required this.theme, required this.curve});

  final StudioThemePreset theme;
  final MeasurementCurve curve;

  @override
  State<EchoBandsPage> createState() => _EchoBandsPageState();
}

class _EchoBandsPageState extends State<EchoBandsPage> {
  late final List<EchoBand> _bands = EchoBands.analyze(
    widget.curve.impulseResponse!,
    widget.curve.sampleRate,
  );

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final longest = _bands.fold(0.5, (m, b) => (b.seconds ?? 0) > m ? b.seconds! : m);
    return AppPage(
      theme: t,
      title: tr('Echo time by pitch'),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            tr('How long sound takes to fade by 60 dB (RT60) in {name}.', {
              'name': widget.curve.name,
            }),
            style: TextStyle(color: t.textSecondary, fontSize: 15, height: 1.4),
          ),
          if (widget.curve.isDemo) ...[
            const SizedBox(height: 8),
            Text(
              tr('Includes demo data that does not describe a real room.'),
              style: TextStyle(color: t.warning, fontSize: 14),
            ),
          ],
          const SizedBox(height: 18),
          for (final b in _bands)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: MergeSemantics(
                child: Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(
                        b.centerHz >= 1000 ? '${b.centerHz ~/ 1000} kHz' : '${b.centerHz} Hz',
                        style: AppThemes.monoStyle.copyWith(color: t.textPrimary, fontSize: 14),
                      ),
                    ),
                    Expanded(
                      child: ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: (b.seconds ?? 0) / longest,
                            minHeight: 18,
                            backgroundColor: t.surfaceElevated,
                            valueColor: AlwaysStoppedAnimation(t.primary),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 72,
                      child: Text(
                        b.seconds == null ? tr('unclear') : '${b.seconds!.toStringAsFixed(2)} s',
                        textAlign: TextAlign.right,
                        style: AppThemes.monoStyle.copyWith(
                          color: b.seconds == null ? t.textMuted : t.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            tr(
              'A long bar in the bass means a boomy room. Rugs, curtains and soft furniture shorten the high tones. Bass needs thick absorbers.',
            ),
            style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.45),
          ),
          if (_bands.any((b) => b.seconds == null)) ...[
            const SizedBox(height: 12),
            Text(
              tr(
                'Unclear means room noise hid the echo. A louder sweep can fix it. Phone speakers are too weak below about 300 Hz.',
              ),
              style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.45),
            ),
          ],
        ],
      ),
    );
  }
}
