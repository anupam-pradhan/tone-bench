import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/dsp/dsp_engine.dart';
import 'package:spectral_scan_pro/models/analyzer_models.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/services/export_service.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class CurvesSheet extends StatelessWidget {
  const CurvesSheet({
    super.key,
    required this.engine,
    required this.theme,
  });

  final AudioEngine engine;
  final StudioThemePreset theme;

  Future<void> _importCalFile(BuildContext context) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'cal', 'csv'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      final content = utf8.decode(bytes, allowMalformed: true);
      final parsed = DspEngine.parseCalibrationFile(file.name, content);
      if (!context.mounted) return;
      if (parsed == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not parse calibration file. Expected "freq_hz offset_db" rows.')),
        );
        return;
      }
      await engine.importCalibration(parsed);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Loaded calibration "${parsed.name}" (${parsed.frequencies.length} pts)')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Calibration file import cancelled or unsupported on this device.')),
      );
    }
  }

  Future<void> _renameDialog(BuildContext context, MeasurementCurve curve) async {
    final ctrl = TextEditingController(text: curve.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Measurement'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Measurement name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      engine.renameCurve(curve.id, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: engine,
      builder: (context, _) {
        final curves = engine.savedCurves;
        final cal = engine.calibration;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.78,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.layers_rounded, color: theme.primary, size: 21),
                      const SizedBox(width: 8),
                      Text(
                        'Measurements (${curves.length})',
                        style: TextStyle(
                          color: theme.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          await engine.snapshotCurrentRta();
                        },
                        icon: const Icon(Icons.add_chart_rounded, size: 16),
                        label: const Text('Snap RTA'),
                        style: TextButton.styleFrom(
                          foregroundColor: theme.primary,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Target Curve overlay strip
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text(
                          'TARGET: ',
                          style: TextStyle(
                            color: theme.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                        for (final target in TargetCurveType.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(target.label, style: const TextStyle(fontSize: 11)),
                              selected: engine.settings.targetCurve == target,
                              onSelected: (_) => engine.updateSettings(
                                engine.settings.copyWith(targetCurve: target),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Mic Calibration card
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: theme.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.mic_external_on_rounded,
                          size: 18,
                          color: cal != null ? theme.success : theme.textMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cal != null ? 'Mic Cal: ${cal.name}' : 'No Calibration File',
                                style: TextStyle(
                                  color: theme.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                cal != null
                                    ? '${cal.frequencies.length} points loaded (REW .cal/.txt/.csv)'
                                    : 'Load UMIK-1 / Dayton EMM-6 .txt or .cal',
                                style: TextStyle(color: theme.textMuted, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        if (cal != null)
                          IconButton(
                            tooltip: 'Remove calibration',
                            icon: Icon(Icons.close_rounded, size: 17, color: theme.textSecondary),
                            onPressed: () => engine.importCalibration(null),
                          ),
                        FilledButton.tonal(
                          onPressed: () => _importCalFile(context),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text('Import', style: TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // A - B Diff selector when >= 2 curves exist
                  if (curves.length >= 2)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: theme.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: theme.border),
                      ),
                      child: Row(
                        children: [
                          Text(
                            'A−B',
                            style: AppThemes.monoStyle.copyWith(
                              color: const Color(0xFFF43F5E),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String?>(
                                isExpanded: true,
                                value: engine.diffCurveAId,
                                hint: Text('Curve A', style: TextStyle(fontSize: 11.5, color: theme.textMuted)),
                                items: [
                                  const DropdownMenuItem(value: null, child: Text('Off', style: TextStyle(fontSize: 11.5))),
                                  for (final c in curves)
                                    DropdownMenuItem(
                                      value: c.id,
                                      child: Text(c.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                                    ),
                                ],
                                onChanged: (v) => engine.setDiffCurves(v, engine.diffCurveBId),
                              ),
                            ),
                          ),
                          const Text(' − '),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String?>(
                                isExpanded: true,
                                value: engine.diffCurveBId,
                                hint: Text('Curve B', style: TextStyle(fontSize: 11.5, color: theme.textMuted)),
                                items: [
                                  const DropdownMenuItem(value: null, child: Text('Off', style: TextStyle(fontSize: 11.5))),
                                  for (final c in curves)
                                    DropdownMenuItem(
                                      value: c.id,
                                      child: Text(c.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                                    ),
                                ],
                                onChanged: (v) => engine.setDiffCurves(engine.diffCurveAId, v),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Saved curves list
                  Flexible(
                    child: curves.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'No saved curves yet. Tap "Snap RTA" or run a Sine Sweep.',
                                style: TextStyle(color: theme.textSecondary),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: curves.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (ctx, i) {
                              final c = curves[i];
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: theme.surfaceElevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: c.visible
                                        ? c.color.withValues(alpha: 0.45)
                                        : theme.border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      onPressed: () => engine.toggleCurveVisibility(c.id),
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        c.visible
                                            ? Icons.visibility_rounded
                                            : Icons.visibility_off_rounded,
                                        color: c.visible ? c.color : theme.textMuted,
                                        size: 19,
                                      ),
                                    ),
                                    Expanded(
                                      child: InkWell(
                                        onTap: () => _renameDialog(ctx, c),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              c.name,
                                              style: TextStyle(
                                                color: theme.textPrimary,
                                                fontSize: 12.8,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              '${c.sourceLabel} • ${c.channel.label}'
                                              '${c.metrics != null ? ' • RT60 ${c.metrics!.rt60Ms.round()}ms' : ''}',
                                              style: AppThemes.monoStyle.copyWith(
                                                color: theme.textMuted,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      icon: Icon(Icons.more_vert_rounded, size: 18, color: theme.textSecondary),
                                      onSelected: (action) async {
                                        if (action == 'csv') {
                                          await ExportService.exportCurveCsv(c);
                                        } else if (action == 'frd') {
                                          await ExportService.exportCurveFrd(c);
                                        } else if (action == 'ir') {
                                          engine.selectImpulseCurve(c.id);
                                          if (ctx.mounted) Navigator.pop(ctx);
                                        } else if (action == 'rename') {
                                          await _renameDialog(ctx, c);
                                        } else if (action == 'delete') {
                                          engine.deleteCurve(c.id);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        const PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                                        const PopupMenuItem(value: 'frd', child: Text('Export FRD (Crossover)')),
                                        if (c.impulseResponse != null)
                                          const PopupMenuItem(value: 'ir', child: Text('View Impulse Response')),
                                        const PopupMenuItem(value: 'rename', child: Text('Rename')),
                                        const PopupMenuItem(value: 'delete', child: Text('Delete')),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
