import 'package:flutter/material.dart';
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

  Future<void> _open(BuildContext context, LabTool tool) async {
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
                      icon: Icons.mic_off_sharp,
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
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: LabTool.values.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: t.border),
      itemBuilder: (context, i) {
        final tool = LabTool.values[i];
        final locked = tool.needsPro && !billing.isPro;
        return Appear(
          order: i,
          rise: 0,
          child: InkWell(
            onTap: () => _open(context, tool),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(tool.title),
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(tool.description),
                          style: TextStyle(color: t.textSecondary, fontSize: 14, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (locked)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr('Pro'),
                          style: TextStyle(
                            color: t.secondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    )
                  else
                    Icon(Icons.chevron_right_sharp, color: t.textSecondary),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
