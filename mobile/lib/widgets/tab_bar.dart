import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

// One tab in the bar: its icons (off and on), name, and a red count.
class TabItem {
  const TabItem(this.icon, this.iconOn, this.label, {this.badge = 0, this.action = false});
  final IconData icon, iconOn; // outline at rest, filled when chosen
  final String label;
  final int badge;
  final bool action; // opens something (Search) rather than being a tab
}

// The floating glass bar at the bottom, staff and parents alike. Whatever
// scrolls under it shows through, blurred; the chosen tab sits in a glass
// bubble that flows to the next tab like liquid on a spring: its front edge
// leads, the back catches up, and it thins as it stretches. The new tab's
// icon springs up as the bubble lands, with a glint across the glass.
class PillTabBar extends StatefulWidget {
  const PillTabBar({super.key, required this.items, required this.index, required this.onTap});
  final List<TabItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  State<PillTabBar> createState() => _PillTabBarState();
}

class _PillTabBarState extends State<PillTabBar> with TickerProviderStateMixin {
  // 0..1 from where the bubble was to where it's going; unbounded so the
  // spring can overshoot a touch.
  late final move = AnimationController.unbounded(vsync: this, value: 1);
  late double from = widget.index.toDouble(), to = widget.index.toDouble();
  // 0..1 as the chosen icon springs up and settles (1 at rest).
  late final pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 620), value: 1);
  int? pressed;

  static const _spring = SpringDescription(mass: 1, stiffness: 320, damping: 24);

  @override
  void didUpdateWidget(PillTabBar old) {
    super.didUpdateWidget(old);
    if (widget.index != to) {
      from = _pos;
      to = widget.index.toDouble();
      move.value = 0;
      move.animateWith(SpringSimulation(_spring, 0, 1, 0));
      pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    move.dispose();
    pop.dispose();
    super.dispose();
  }

  double get _pos => from + (to - from) * move.value;

  void _tap(int i) {
    if (i != widget.index) HapticFeedback.selectionClick();
    widget.onTap(i);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      child: DecoratedBox(
        // The shadow sits outside the clip, so it's drawn here.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(color: Color(0x241D2366), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -6),
            BoxShadow(color: Color(0x0F000000), blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            // Blur, then lift the colour a little, as frosted glass does.
            filter: ImageFilter.compose(outer: const ColorFilter.matrix(_saturate), inner: ImageFilter.blur(sigmaX: 22, sigmaY: 22)),
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.94), Colors.white.withValues(alpha: 0.84)]),
                border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final slot = (box.maxWidth - 12) / items.length;
                  return AnimatedBuilder(
                    animation: Listenable.merge([move, pop]),
                    builder: (context, _) {
                      final t = move.value;
                      final tc = t.clamp(0.0, 1.0);
                      final over = t - tc; // the spring's overshoot, for both edges
                      // The front edge leads, the back one follows.
                      final lead = from + (to - from) * (1 - math.pow(1 - tc, 2.4) + over);
                      final trail = from + (to - from) * (math.pow(tc, 1.7) + over);
                      final w = math.min(slot - 6, 60.0);
                      final left = 6 + slot * (math.min(lead, trail) + 0.5) - w / 2;
                      final right = 6 + slot * (math.max(lead, trail) + 0.5) + w / 2;
                      // Thinner the more it stretches, as a drop does.
                      final stretch = ((right - left - w) / slot).clamp(0.0, 1.0);
                      final h = 48 * (1 - 0.16 * stretch);
                      return Stack(
                        children: [
                          // A thin bright edge along the top, like light on glass.
                          Positioned(
                            left: 24,
                            right: 24,
                            top: 0,
                            height: 1.2,
                            child: DecoratedBox(
                              decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white, Colors.white.withValues(alpha: 0)])),
                            ),
                          ),
                          Positioned(left: left, top: 8 + (48 - h) / 2, width: right - left, height: h, child: _Bubble(glint: pop.value)),
                          Row(
                            children: [
                              const SizedBox(width: 6),
                              for (var i = 0; i < items.length; i++) Expanded(child: _tab(i, (_pos - i).abs())),
                              const SizedBox(width: 6),
                            ],
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  // [away]: how far the bubble is from this tab (0 = on it).
  Widget _tab(int i, double away) {
    final item = widget.items[i];
    final on = widget.index == i;
    final near = (1 - away).clamp(0.0, 1.0); // 1 under the bubble
    final color = Color.lerp(const Color(0xFF2F3445), C.vivid, near)!;
    // The chosen icon's spring: up and a little bigger, a wobble, then rest.
    final p = on ? pop.value : 1.0;
    final jump = math.sin(math.pi * Curves.easeOut.transform(p));
    final wobble = on ? 0.14 * math.sin(2 * math.pi * p) * (1 - p) : 0.0;
    return Semantics(
      selected: on,
      button: true,
      label: item.badge > 0 ? '${item.label}, ${item.badge} new' : item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => pressed = i),
        onTapCancel: () => setState(() => pressed = null),
        onTapUp: (_) => setState(() => pressed = null),
        onTap: () => _tap(i),
        child: AnimatedScale(
          scale: pressed == i ? 0.84 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: Center(
            child: Transform.translate(
              offset: Offset(0, -4 * jump),
              child: Transform.rotate(
                angle: wobble,
                child: Transform.scale(
              scale: 1 + 0.1 * near + 0.22 * jump,
              child: Badge(
                isLabelVisible: item.badge > 0,
                // The count pops when it changes.
                label: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut, reverseCurve: Curves.easeIn), child: child),
                  child: Text(item.badge > 99 ? '99+' : '${item.badge}', key: ValueKey(item.badge)),
                ),
                backgroundColor: C.danger,
                // The outline gives way to the filled icon as the bubble arrives.
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: Stack(alignment: Alignment.center, children: [
                    if (near < 1) Opacity(opacity: 1 - near, child: Icon(item.icon, color: color, size: 25)),
                    if (near > 0) Opacity(opacity: near, child: Icon(item.iconOn, color: color, size: 25)),
                  ]),
                ),
              ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Saturation 1.35, as a colour matrix.
  static const _saturate = <double>[
    1.2427, -0.2145, -0.0282, 0, 0, //
    -0.0573, 1.0855, -0.0282, 0, 0,
    -0.0573, -0.2145, 1.2718, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

// The chosen tab's glass drop: tinted, lit from above, with a soft rim. As
// it lands ([glint] 0 to 1), a band of light sweeps across it.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.glint});
  final double glint;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(C.brand, Colors.white, 0.94)!, Color.lerp(C.brand, Colors.white, 0.84)!]),
      border: Border.all(color: Colors.white, width: 1.2),
      boxShadow: [BoxShadow(color: C.vivid.withValues(alpha: 0.28), blurRadius: 14, offset: const Offset(0, 4), spreadRadius: -4)],
    ),
    child: glint >= 1
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-1 + 4 * glint - 1.2, -1),
                  end: Alignment(-1 + 4 * glint, 1),
                  colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.75 * math.sin(math.pi * glint)), Colors.white.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
  );
}
