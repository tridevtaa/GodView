import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ph.dart';

import '../theme.dart';

// The + above the tab bar, as on the web app's phones. Tapping it brings up
// the quick actions in a short column rising from it: each a named pill with
// its icon, the most used nearest the thumb. A tap outside closes it.
class QuickAction {
  const QuickAction(this.label, this.icon, this.run);
  final String label;
  final IconData icon;
  final VoidCallback run;
}

class QuickActions extends StatefulWidget {
  const QuickActions({super.key, required this.actions, required this.bottom, this.hidden = false});
  final List<QuickAction> actions;
  final double bottom; // distance from the screen's bottom edge
  final bool hidden; // shrinks away (while searching or typing)

  @override
  State<QuickActions> createState() => _QuickActionsState();
}

class _QuickActionsState extends State<QuickActions> with SingleTickerProviderStateMixin {
  late final AnimationController open = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), reverseDuration: const Duration(milliseconds: 220));

  @override
  void dispose() {
    open.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(QuickActions old) {
    super.didUpdateWidget(old);
    if (widget.hidden && !old.hidden && open.value > 0) open.reverse();
  }

  void toggle() {
    HapticFeedback.lightImpact();
    open.isCompleted || open.status == AnimationStatus.forward ? open.reverse() : open.forward();
  }

  void run(QuickAction a) {
    open.reverse();
    a.run();
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    if (actions.isEmpty) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: open,
      builder: (context, _) {
        final t = open.value;
        return Stack(
          children: [
            // The page dims and softens while the actions are out.
            if (t > 0)
              Positioned.fill(
                child: GestureDetector(
                  onTap: open.reverse,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 6 * t, sigmaY: 6 * t),
                    child: ColoredBox(color: const Color(0xFF1D2366).withValues(alpha: 0.16 * t)),
                  ),
                ),
              ),
            Positioned(
              right: 16,
              bottom: widget.bottom,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (t > 0)
                    for (final (i, a) in actions.indexed.toList().reversed) _Item(action: a, t: _stagger(t, i, actions.length), onTap: () => run(a)),
                  const SizedBox(height: 4),
                  IgnorePointer(
                    ignoring: widget.hidden,
                    child: AnimatedScale(
                      scale: widget.hidden ? 0.2 : 1,
                      duration: Duration(milliseconds: widget.hidden ? 220 : 420),
                      curve: widget.hidden ? Curves.easeInCubic : Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: widget.hidden ? 0 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: _Plus(t: t, onTap: toggle),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // Nearest the button first, each a little after the one below it.
  double _stagger(double t, int i, int n) {
    final start = (i / (n + 2)) * 0.5;
    return Curves.easeOutBack.transform(((t - start) / (1 - start)).clamp(0.0, 1.0));
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.action, required this.t, required this.onTap});
  final QuickAction action;
  final double t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: t.clamp(0.0, 1.0),
    child: Transform.translate(
      offset: Offset(0, 18 * (1 - t)),
      child: Transform.scale(
        scale: 0.85 + 0.15 * t,
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            button: true,
            label: action.label,
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [BoxShadow(color: Color(0x261D2366), blurRadius: 18, offset: Offset(0, 6), spreadRadius: -4)],
                    ),
                    child: Text(
                      action.label,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.text),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFF1F2FB)]),
                      border: Border.all(color: Colors.white),
                      boxShadow: const [BoxShadow(color: Color(0x331D2366), blurRadius: 18, offset: Offset(0, 6), spreadRadius: -4)],
                    ),
                    child: Icon(action.icon, size: 22, color: C.vivid),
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

class _Plus extends StatelessWidget {
  const _Plus({required this.t, required this.onTap});
  final double t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: t > 0.5 ? 'Close quick actions' : 'Quick actions',
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent.value.light, accent.value.main, accent.value.mid], stops: [0, 0.55, 1]),
          border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
          boxShadow: [BoxShadow(color: C.brand.withValues(alpha: 0.5), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -5)],
        ),
        child: Transform.rotate(
          angle: 0.785398 * t,
          child: const Icon(PhBold.plus, color: Colors.white, size: 20),
        ),
      ),
    ),
  );
}
