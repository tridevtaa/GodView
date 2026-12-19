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
// bubble that flows to the next tab on a spring, stretching as it goes.
class PillTabBar extends StatefulWidget {
  const PillTabBar({super.key, required this.items, required this.index, required this.onTap});
  final List<TabItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  State<PillTabBar> createState() => _PillTabBarState();
}

class _PillTabBarState extends State<PillTabBar> with SingleTickerProviderStateMixin {
  // 0..1 from where the bubble was to where it's going; unbounded so the
  // spring can overshoot a touch.
  late final move = AnimationController.unbounded(vsync: this, value: 1);
  late double from = widget.index.toDouble(), to = widget.index.toDouble();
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
    }
  }

  @override
  void dispose() {
    move.dispose();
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
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.78), Colors.white.withValues(alpha: 0.58)]),
                border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final slot = (box.maxWidth - 12) / items.length;
                  return AnimatedBuilder(
                    animation: move,
                    builder: (context, _) {
                      final t = move.value;
                      // Wider mid-flight, the further it travels.
                      final stretch = math.sin(t.clamp(0.0, 1.0) * math.pi) * math.min((to - from).abs(), 2) * 0.22;
                      final w = math.min(slot - 6, 60.0) * (1 + stretch);
                      final cx = 6 + slot * (_pos + 0.5);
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
                          Positioned(left: cx - w / 2, top: 8, width: w, height: 48, child: const _Bubble()),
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
    final color = Color.lerp(const Color(0xFF5F6375), C.brand, near)!;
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
          scale: pressed == i ? 0.86 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: Center(
            child: Transform.scale(
              scale: 1 + 0.1 * near,
              child: Badge(
                isLabelVisible: item.badge > 0,
                label: Text(item.badge > 99 ? '99+' : '${item.badge}'),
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

// The chosen tab's glass drop: tinted, lit from above, with a soft rim.
class _Bubble extends StatelessWidget {
  const _Bubble();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0xFFE9ECFF).withValues(alpha: 0.95), const Color(0xFFD6DBFB).withValues(alpha: 0.85)]),
      border: Border.all(color: Colors.white, width: 1.2),
      boxShadow: [BoxShadow(color: C.brand.withValues(alpha: 0.18), blurRadius: 14, offset: const Offset(0, 4), spreadRadius: -4)],
    ),
  );
}
