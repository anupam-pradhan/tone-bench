import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/motion.dart';

/// Shared building blocks, so every screen has the same spacing and touch sizes.

Color onAccent(StudioThemePreset t) => t.isDark ? const Color(0xFF17181A) : Colors.white;

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.theme,
    required this.child,
    this.accent,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });

  final StudioThemePreset theme;
  final Widget child;
  final Color? accent;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: theme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: accent == null ? BorderSide.none : BorderSide(color: accent!, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, required this.theme});
  final String text;
  final StudioThemePreset theme;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Text(
        text,
        style: TextStyle(color: theme.textPrimary, fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// A row of choices that scrolls instead of shrinking on narrow phones.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.theme,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.icon,
    this.fill = false,
  });

  final StudioThemePreset theme;
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final IconData Function(T)? icon;
  final ValueChanged<T>? onChanged;

  /// Shares the full width equally. Use it for two or three short choices.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final children = [
      for (final v in values)
        AppChip(
          theme: theme,
          label: label(v),
          icon: icon?.call(v),
          selected: v == selected,
          exclusive: true,
          expand: fill,
          onTap: onChanged == null ? null : () => onChanged!(v),
        ),
    ];
    if (fill) {
      return Container(
        decoration: BoxDecoration(
          color: theme.surfaceElevated,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [for (final c in children) Expanded(child: c)]),
      );
    }
    return Wrap(spacing: 8, runSpacing: 0, children: children);
  }
}

/// A selectable button, always at least 48 pixels tall to the touch.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.theme,
    required this.label,
    this.icon,
    this.selected = false,
    this.exclusive = false,
    this.expand = false,
    this.color,
    required this.onTap,
  });

  final StudioThemePreset theme;
  final String label;
  final IconData? icon;
  final bool selected;
  final bool exclusive;

  /// Fills the width it is given.
  final bool expand;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // A chosen button is inverted. Colour is kept for what is measured.
    final accent = color ?? theme.textPrimary;
    final fg = selected ? theme.background : theme.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: exclusive,
      enabled: onTap != null,
      child: PressScale(
        enabled: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: AnimatedContainer(
                duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 40,
                width: expand ? double.infinity : null,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: selected ? accent : theme.surfaceElevated,
                  borderRadius: BorderRadius.circular(expand ? 11 : AppRadius.control),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 17, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: 14,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A measured number with its name. Tapping explains it when [help] is given.
class ValueTile extends StatelessWidget {
  const ValueTile({
    super.key,
    required this.theme,
    required this.label,
    required this.value,
    this.color,
    this.help,
    this.onTap,
    this.actionIcon,
    this.actionLabel,
  });

  final StudioThemePreset theme;
  final String label;
  final String value;
  final Color? color;
  final String? help;
  final VoidCallback? onTap;
  final IconData? actionIcon;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final tap = onTap ?? (help == null ? null : () => showHelp(context, theme, label, help!));
    final icon = actionIcon;
    return Semantics(
      button: tap != null,
      label: '$label, $value',
      hint: actionLabel ?? (help == null ? null : tr('Explain this number')),
      excludeSemantics: true,
      onTap: tap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: TextStyle(
                              color: theme.textSecondary,
                              fontSize: 13,
                              // A dotted line marks names that can be explained.
                              decoration: help == null ? null : TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                              decorationColor: theme.textMuted,
                            ),
                          ),
                        ),
                      ),
                      if (icon != null) ...[
                        const SizedBox(width: 3),
                        Icon(icon, size: 13, color: theme.textMuted),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: AppThemes.monoStyle.copyWith(
                        color: color ?? theme.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays tiles out evenly, two or more to a row.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.columns = 3});
  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < children.length; i += columns)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(
              children: [
                for (int j = i; j < i + columns; j++) ...[
                  if (j > i)
                    Container(
                      width: 1,
                      height: 36,
                      color: DividerTheme.of(context).color ?? Theme.of(context).dividerColor,
                    ),
                  Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class NoticeBar extends StatelessWidget {
  const NoticeBar({
    super.key,
    required this.theme,
    required this.icon,
    required this.text,
    required this.color,
    this.actionLabel,
    this.onAction,
    this.onClose,
  });

  final StudioThemePreset theme;
  final IconData icon;
  final String text;
  final Color color;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Appear(
        rise: -8,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          decoration: BoxDecoration(
            color: Color.alphaBlend(color.withValues(alpha: 0.16), theme.surface),
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
          child: Row(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    text,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13, height: 1.3),
                  ),
                ),
              ),
              if (actionLabel != null)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(foregroundColor: color),
                  child: Text(
                    actionLabel!,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              if (onClose != null)
                IconButton(
                  tooltip: tr('Close'),
                  onPressed: onClose,
                  icon: Icon(Icons.close_rounded, size: 18, color: theme.textSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.theme,
    required this.title,
    required this.message,
    this.action,
  });

  final StudioThemePreset theme;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: theme.textPrimary, fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                message,
                style: TextStyle(color: theme.textSecondary, fontSize: 14, height: 1.4),
              ),
            ),
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// The app mark: three level bars standing on a bench.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _BrandPainter()),
  );
}

class _BrandPainter extends CustomPainter {
  const _BrandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 32;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(8 * u)),
      Paint()..color = const Color(0xFFF2C230),
    );
    final ink = Paint()..color = const Color(0xFF17181A);
    // The same shapes as in tool/make_icon.py: sound bars on a workbench.
    void bar(double l, double t, double w, double h) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(l * u, t * u, w * u, h * u),
        Radius.circular(math.min(w, h) / 2 * u),
      ),
      ink,
    );
    bar(6.6, 13.6, 3.2, 6.2);
    bar(11.8, 8.6, 3.2, 11.2);
    bar(17, 5.4, 3.2, 14.4);
    bar(22.2, 11.2, 3.2, 8.6);
    bar(4.6, 21.6, 22.8, 2.8);
    bar(7, 22, 2.8, 5.6);
    bar(22.2, 22, 2.8, 5.6);
  }

  @override
  bool shouldRepaint(_BrandPainter old) => false;
}

void showHelp(BuildContext context, StudioThemePreset theme, String title, String text) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: theme.textPrimary, fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(text, style: TextStyle(color: theme.textSecondary, fontSize: 15, height: 1.45)),
          ],
        ),
      ),
    ),
  );
}

void showMessage(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
}

/// Opens a full page that keeps up with live data.
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.theme,
    required this.title,
    required this.child,
    this.actions = const [],
    this.bottom,
  });

  final StudioThemePreset theme;
  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: theme.background,
    appBar: AppBar(
      backgroundColor: theme.background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: theme.textPrimary,
      title: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      actions: actions,
    ),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: child),
      ),
    ),
    bottomNavigationBar: bottom,
  );
}
