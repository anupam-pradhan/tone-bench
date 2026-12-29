import 'package:flutter/material.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/theme/app_themes.dart';
import 'package:tonebench/widgets/motion.dart';

/// Shared building blocks, so every screen has the same spacing and touch sizes.

Color onAccent(StudioThemePreset t) => t.isDark ? const Color(0xFF0C100F) : Colors.white;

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
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent?.withValues(alpha: 0.6) ?? theme.border),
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
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(
        text,
        style: TextStyle(color: theme.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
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
      return Row(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: children[i]),
          ],
        ],
      );
    }
    return Wrap(spacing: 6, runSpacing: 2, children: children);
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
    final accent = color ?? theme.primary;
    final fg = selected ? accent : theme.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: exclusive,
      enabled: onTap != null,
      child: PressScale(
        enabled: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: AnimatedContainer(
                duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 38,
                width: expand ? double.infinity : null,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: selected ? accent.withValues(alpha: 0.14) : theme.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: selected ? accent : theme.border),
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
                          fontSize: 13,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
    final icon = actionIcon ?? (help == null ? null : Icons.info_outline_rounded);
    return Semantics(
      button: tap != null,
      label: '$label, $value',
      hint: actionLabel ?? (help == null ? null : tr('Explain this number')),
      excludeSemantics: true,
      onTap: tap,
      child: Material(
        color: theme.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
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
                            style: TextStyle(color: theme.textSecondary, fontSize: 12),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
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
                  if (j > i) const SizedBox(width: 8),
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
          color: Color.alphaBlend(color.withValues(alpha: 0.14), theme.surface),
          padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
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
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final StudioThemePreset theme;
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.primary),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.textPrimary, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                message,
                textAlign: TextAlign.center,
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
  const BrandMark({super.key, required this.theme, this.size = 32});
  final StudioThemePreset theme;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _BrandPainter(theme.primary, theme.secondary, theme.surfaceElevated),
    ),
  );
}

class _BrandPainter extends CustomPainter {
  _BrandPainter(this.bars, this.bench, this.tile);
  final Color bars;
  final Color bench;
  final Color tile;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 32;
    RRect box(double l, double t, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(l * u, t * u, w * u, h * u), Radius.circular(r * u));
    canvas.drawRRect(box(0, 0, 32, 32, 9), Paint()..color = tile);
    final bar = Paint()..color = bars;
    canvas.drawRRect(box(8, 13, 4, 6, 2), bar);
    canvas.drawRRect(box(14, 6, 4, 13, 2), bar);
    canvas.drawRRect(box(20, 10, 4, 9, 2), bar);
    final wood = Paint()..color = bench;
    canvas.drawRRect(box(5, 21, 22, 3, 1.5), wood);
    canvas.drawRRect(box(8, 23, 2.6, 4, 1), wood);
    canvas.drawRRect(box(21.4, 23, 2.6, 4, 1), wood);
  }

  @override
  bool shouldRepaint(_BrandPainter old) =>
      old.bars != bars || old.bench != bench || old.tile != tile;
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
      backgroundColor: theme.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: theme.textPrimary,
      title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      shape: Border(bottom: BorderSide(color: theme.border)),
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
