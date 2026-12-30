import 'package:material_ui/material_ui.dart';

/// True when the phone asks apps to remove animations.
bool reduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Fades and lifts its child into place once. Give it a new key to play again.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.order = 0, this.rise = 10});

  final Widget child;

  /// Items with a higher order start a little later.
  final int order;
  final double rise;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    final wait = order.clamp(0, 8) * 45;
    final total = wait + 240;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * rise), child: child),
      ),
    );
  }
}

/// Shrinks its child slightly while a finger is on it.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || reduceMotion(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
