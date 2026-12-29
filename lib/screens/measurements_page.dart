import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:tonebench/dsp/dsp_engine.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/models/analyzer_models.dart';
import 'package:tonebench/screens/compare_page.dart';
import 'package:tonebench/screens/pro_page.dart';
import 'package:tonebench/screens/room_panel.dart' show channelLabel;
import 'package:tonebench/screens/settings_page.dart' show chooseFrom;
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/export_service.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/report_service.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/ui_kit.dart';

String targetLabel(TargetCurveType v) => switch (v) {
  TargetCurveType.none => tr('Off'),
  TargetCurveType.flat => tr('Flat'),
  TargetCurveType.harman => tr('Living room'),
  TargetCurveType.xCurve => tr('Cinema'),
  TargetCurveType.custom => tr('Your own'),
};

String curveKind(MeasurementCurve c) => switch (c.sourceLabel) {
  MeasurementCurve.sourceDemo => tr('Demo'),
  MeasurementCurve.sourceRta => tr('Snapshot'),
  MeasurementCurve.sourceAverage => tr('Average'),
  _ => tr('Sweep'),
};

/// Saved sweeps and snapshots: show, name, group, combine and share them.
class MeasurementsPage extends StatefulWidget {
  const MeasurementsPage({super.key, required this.engine, required this.billing});

  final AudioEngine engine;
  final BillingService billing;

  @override
  State<MeasurementsPage> createState() => _MeasurementsPageState();
}

class _MeasurementsPageState extends State<MeasurementsPage> {
  AudioEngine get engine => widget.engine;
  BillingService get billing => widget.billing;
  StudioThemePreset get t => AppThemes.byId(engine.settings.themeId);

  Future<bool> _pro() => requirePro(context, billing, engine);

  void _afterShare(bool ok) {
    if (!ok && mounted) {
      showMessage(context, tr('The file could not be shared. Please try again.'));
    }
  }

  Future<void> _average() async {
    if (!await _pro() || !mounted) return;
    final options = engine.projectCurves
        .where((c) => c.isResponse && c.sourceLabel != MeasurementCurve.sourceAverage)
        .toList();
    if (options.length < 2) {
      showMessage(context, tr('Measure at least two positions first.'));
      return;
    }
    final ids = await pickCurves(
      context,
      t,
      title: tr('Average which sweeps?'),
      action: tr('Average'),
      curves: options,
      min: 2,
    );
    if (ids == null) return;
    await engine.saveAverage(ids, tr('Average of {n}', {'n': ids.length}));
  }

  Future<void> _compare() async {
    if (!await _pro() || !mounted) return;
    if (engine.projectCurves.where((c) => c.isResponse).length < 2) {
      showMessage(context, tr('You need two sweeps: one before and one after the change.'));
      return;
    }
    await openPage<void>(context, ComparePage(engine: engine));
  }

  Future<void> _report() async {
    if (!await _pro() || !mounted) return;
    final options = engine.projectCurves.where((c) => c.isResponse).toList();
    if (options.isEmpty) {
      showMessage(context, tr('Measure your room first, then make a report.'));
      return;
    }
    final ids = await pickCurves(
      context,
      t,
      title: tr('What should the report show?'),
      action: tr('Make report'),
      curves: options,
      min: 1,
      max: ReportService.maxCurves,
    );
    if (ids == null) return;
    bool ok = false;
    try {
      final bytes = await ReportService.build(
        curves: options.where((c) => ids.contains(c.id)).toList(),
        project: engine.activeProject,
        target: engine.settings.targetCurve,
      );
      ok = await ExportService.shareBytes(bytes, 'tonebench_report.pdf', 'application/pdf');
    } catch (_) {
      ok = false;
    }
    _afterShare(ok);
  }

  Future<void> _setTarget(TargetCurveType type) async {
    if (type != TargetCurveType.custom) {
      engine.updateSettings(engine.settings.copyWith(targetCurve: type));
      return;
    }
    if (!await _pro() || !mounted) return;
    // Tapping it again while it is on loads another file.
    if (DspEngine.customTarget != null && engine.settings.targetCurve != TargetCurveType.custom) {
      engine.updateSettings(engine.settings.copyWith(targetCurve: type));
      return;
    }
    CalibrationProfile? target;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'csv', 'frd'],
      );
      if (files.isEmpty) return;
      target = DspEngine.parseCalibrationFile(
        files.first.name,
        utf8.decode(await files.first.readAsBytes(), allowMalformed: true),
      );
    } catch (_) {
      target = null;
    }
    if (target != null) await engine.setOwnTarget(target);
    if (!mounted) return;
    showMessage(
      context,
      target == null
          ? tr('That file could not be read. Each line needs a frequency and a level.')
          : tr('Your target line is on the charts.'),
    );
  }

  Future<void> _editProject([MeasurementProject? project]) async {
    if (!await _pro() || !mounted) return;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _ProjectDialog(project: project),
    );
    if (result == null) return;
    final (name, notes) = result;
    if (project == null) {
      await engine.createProject(name, notes: notes);
    } else {
      await engine.updateProject(project.copyWith(name: name, notes: notes));
    }
  }

  Future<void> _chooseProject() async {
    const all = '';
    const create = '+';
    final names = {for (final p in engine.projects) p.id: p.name};
    final pick = await chooseFrom<String>(
      context,
      t,
      title: tr('Project'),
      values: [all, ...names.keys, create],
      selected: engine.activeProject?.id ?? all,
      label: (id) => switch (id) {
        all => tr('All measurements'),
        create => tr('New project…'),
        _ => names[id]!,
      },
      help: tr('New sweeps are added to the project you choose here.'),
    );
    if (pick == null) return;
    if (pick == create) {
      await _editProject();
    } else {
      engine.updateSettings(engine.settings.copyWith(activeProjectId: pick));
    }
  }

  Future<void> _deleteProject(MeasurementProject p) async {
    final ok = await confirm(
      context,
      title: tr('Delete this project?'),
      message: tr('Its measurements stay in your full list.'),
      action: tr('Delete'),
    );
    if (ok) await engine.deleteProject(p.id);
  }

  Future<void> _curveAction(String action, MeasurementCurve c) async {
    switch (action) {
      case 'csv':
        _afterShare(await ExportService.exportCurveCsv(c));
      case 'frd':
        if (await _pro()) _afterShare(await ExportService.exportCurveFrd(c));
      case 'rename':
        final name = await showDialog<String>(
          context: context,
          builder: (_) => _NameDialog(initial: c.name),
        );
        if (name != null) engine.renameCurve(c.id, name);
      case 'move':
        const none = '';
        final names = {for (final p in engine.projects) p.id: p.name};
        final pick = await chooseFrom<String>(
          context,
          t,
          title: tr('Move to project'),
          values: [none, ...names.keys],
          selected: c.projectId ?? none,
          label: (id) => names[id] ?? tr('No project'),
        );
        if (pick != null) engine.moveCurveToProject(c.id, pick.isEmpty ? null : pick);
      case 'delete':
        final ok = await confirm(
          context,
          title: tr('Delete "{name}"?', {'name': c.name}),
          message: tr('This cannot be undone.'),
          action: tr('Delete'),
        );
        if (ok) engine.deleteCurve(c.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([engine, billing]),
      builder: (context, _) {
        final curves = engine.projectCurves;
        final project = engine.activeProject;
        return AppPage(
          theme: t,
          title: tr('Measurements'),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            children: [
              AppCard(
                theme: t,
                padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                onTap: _chooseProject,
                child: Row(
                  children: [
                    Icon(Icons.folder_outlined, color: t.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              project?.name ?? tr('All measurements'),
                              style: TextStyle(
                                color: t.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              project == null
                                  ? tr('Tap to choose or create a project')
                                  : (project.notes.isEmpty ? tr('No notes yet') : project.notes),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.textSecondary, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (project == null)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.unfold_more_rounded),
                      )
                    else
                      PopupMenuButton<String>(
                        tooltip: tr('Project options'),
                        onSelected: (a) =>
                            a == 'edit' ? _editProject(project) : _deleteProject(project),
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'edit', child: Text(tr('Edit name and notes'))),
                          PopupMenuItem(value: 'delete', child: Text(tr('Delete project'))),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  _proChip(Icons.join_full_rounded, tr('Average'), _average),
                  _proChip(Icons.compare_rounded, tr('Before and after'), _compare),
                  _proChip(Icons.picture_as_pdf_outlined, tr('PDF report'), _report),
                  AppChip(
                    theme: t,
                    icon: Icons.add_chart_rounded,
                    label: tr('Save live spectrum'),
                    onTap: () async {
                      await engine.snapshotCurrentRta(
                        customName: tr('Snapshot {n}', {
                          'n': engine.savedCurves.where((c) => !c.isResponse).length + 1,
                        }),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (curves.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: EmptyState(
                    theme: t,
                    icon: Icons.layers_outlined,
                    title: tr('Nothing saved here yet'),
                    message: tr(
                      'Play a sweep in Room, or save the live spectrum with the button above.',
                    ),
                  ),
                )
              else
                for (final c in curves) _curveRow(c),
              SectionTitle(tr('Lines on the chart'), theme: t),
              Text(tr('Target line'), style: TextStyle(color: t.textSecondary, fontSize: 14)),
              ChoiceRow<TargetCurveType>(
                theme: t,
                values: TargetCurveType.values,
                selected: engine.settings.targetCurve,
                label: targetLabel,
                onChanged: _setTarget,
              ),
              if (engine.savedCurves.where((c) => c.isResponse).length > 1) ...[
                const SizedBox(height: 10),
                Text(tr('Difference line'), style: TextStyle(color: t.textSecondary, fontSize: 14)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: _diffPicker(
                        engine.diffCurveAId,
                        (v) => engine.setDiffCurves(v, engine.diffCurveBId),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text('−', style: TextStyle(fontSize: 18)),
                    ),
                    Expanded(
                      child: _diffPicker(
                        engine.diffCurveBId,
                        (v) => engine.setDiffCurves(engine.diffCurveAId, v),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _proChip(IconData icon, String label, VoidCallback onTap) => AppChip(
    theme: t,
    icon: billing.isPro ? icon : Icons.lock_outline_rounded,
    label: label,
    onTap: onTap,
  );

  Widget _diffPicker(String? value, ValueChanged<String?> onChanged) =>
      DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        items: [
          DropdownMenuItem(value: null, child: Text(tr('Off'))),
          for (final c in engine.savedCurves.where((c) => c.isResponse))
            DropdownMenuItem(
              value: c.id,
              child: Text(c.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
      );

  Widget _curveRow(MeasurementCurve c) {
    final details = [
      curveKind(c),
      if (c.sourceLabel == MeasurementCurve.sourceSweep || c.isDemo) channelLabel(c.channel),
      '${c.timestamp.day}/${c.timestamp.month} '
          '${c.timestamp.hour.toString().padLeft(2, '0')}:'
          '${c.timestamp.minute.toString().padLeft(2, '0')}',
      if (c.quality == SweepQuality.noisy) tr('noisy'),
      if (c.quality == SweepQuality.clipped) tr('too loud'),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        theme: t,
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        onTap: c.impulseResponse == null
            ? null
            : () {
                engine.selectImpulseCurve(c.id);
                Navigator.pop(context);
              },
        child: Row(
          children: [
            IconButton(
              tooltip: c.visible ? tr('Hide on chart') : tr('Show on chart'),
              onPressed: () => engine.toggleCurveVisibility(c.id),
              icon: Icon(
                c.visible ? Icons.visibility_rounded : Icons.visibility_off_outlined,
                color: c.visible ? c.color : t.textMuted,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(details, style: TextStyle(color: t.textSecondary, fontSize: 13)),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: tr('Options for {name}', {'name': c.name}),
              onSelected: (a) => _curveAction(a, c),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'rename', child: Text(tr('Rename'))),
                if (engine.projects.isNotEmpty)
                  PopupMenuItem(value: 'move', child: Text(tr('Move to project'))),
                PopupMenuItem(value: 'csv', child: Text(tr('Share values (CSV)'))),
                if (c.isResponse)
                  PopupMenuItem(
                    value: 'frd',
                    child: Text(
                      '${tr('Share for speaker design (FRD)')}${billing.isPro ? '' : ' · Pro'}',
                    ),
                  ),
                PopupMenuItem(value: 'delete', child: Text(tr('Delete'))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Lets the user tick several measurements. Returns null when cancelled.
Future<List<String>?> pickCurves(
  BuildContext context,
  StudioThemePreset t, {
  required String title,
  required String action,
  required List<MeasurementCurve> curves,
  required int min,
  int? max,
}) {
  final chosen = <String>{
    for (final c in curves.take(max ?? curves.length))
      if (c.visible || min == 1 && c == curves.first) c.id,
  };
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  title,
                  style: TextStyle(color: t.textPrimary, fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final c in curves)
                      CheckboxListTile(
                        value: chosen.contains(c.id),
                        onChanged: !chosen.contains(c.id) && max != null && chosen.length >= max
                            ? null
                            : (v) => setSheet(() => v! ? chosen.add(c.id) : chosen.remove(c.id)),
                        title: Text(c.name),
                        subtitle: Text(curveKind(c)),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: chosen.length < min
                        ? null
                        : () => Navigator.pop(ctx, chosen.toList()),
                    child: Text(action),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Rename')),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      decoration: InputDecoration(labelText: tr('Name')),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
      FilledButton(onPressed: () => Navigator.pop(context, _name.text), child: Text(tr('Save'))),
    ],
  );
}

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({this.project});
  final MeasurementProject? project;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  late final _name = TextEditingController(text: widget.project?.name);
  late final _notes = TextEditingController(text: widget.project?.notes);

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.project == null ? tr('New project') : tr('Edit project')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('Name'),
              hintText: tr('Living room, desk speakers…'),
            ),
          ),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: tr('Notes'),
              hintText: tr('Speaker, position, volume…'),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
      FilledButton(
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, (_name.text.trim(), _notes.text.trim())),
        child: Text(tr('Save')),
      ),
    ],
  );
}
