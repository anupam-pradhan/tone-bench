import 'package:material_ui/material_ui.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/screens/pro_page.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/tool_view.dart';
import 'package:tonebench/widgets/ui_kit.dart';
import 'package:tonebench/widgets/motion.dart';

/// A list of the smaller tools. Each opens on its own page.
class ToolsPanel extends StatelessWidget {
  const ToolsPanel({
    super.key,
    required this.engine,
    required this.logger,
    required this.theme,
    required this.billing,
  });

  final AudioEngine engine;
  final SessionLogger logger;
  final StudioThemePreset theme;
  final BillingService billing;

  Future<void> open(BuildContext context, LabTool tool) async {
    if (tool.needsPro && !await requirePro(context, billing, engine)) return;
    if (!context.mounted) return;
    await openPage<void>(
      context,
      AppPage(
        theme: theme,
        title: tr(tool.title),
        child: Column(
          children: [
            ListenableBuilder(
              listenable: engine,
              builder: (_, _) => engine.isDemoActive && tool.usesLiveSound
                  ? NoticeBar(
                      theme: theme,
                      icon: Icons.mic_off_rounded,
                      text: tr('Demo sound. Not real readings.'),
                      color: theme.warning,
                    )
                  : const SizedBox.shrink(),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: engine,
                builder: (_, _) =>
                    ToolView(engine: engine, logger: logger, theme: theme, tool: tool),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      children: [
        for (final group in ToolGroup.values)
          Appear(
            order: group.index * 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle(tr(group.title), theme: t),
                AppCard(
                  theme: t,
                  padding: EdgeInsets.zero,
                  child: Column(children: [for (final tool in group.tools) _row(context, t, tool)]),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, StudioThemePreset t, LabTool tool) {
    final locked = tool.needsPro && !billing.isPro;
    final running = tool == LabTool.noiseLog && engine.isLoggingNoise;
    return InkWell(
      onTap: () => open(context, tool),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: running ? t.danger : t.surfaceElevated,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Icon(tool.icon, color: running ? t.background : t.primary, size: 23),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(tool.title),
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    running ? tr('Noise log is running') : tr(tool.description),
                    style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (locked)
              Text(
                tr('Pro'),
                style: TextStyle(color: t.secondary, fontSize: 14, fontWeight: FontWeight.w700),
              )
            else
              Icon(Icons.chevron_right_rounded, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}
