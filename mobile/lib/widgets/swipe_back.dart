import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

// Swipe from the left edge to go back, on every page. Android does this for
// the whole phone. On an iPhone each page slides under the finger, but Flutter
// turns that off for a page that has something to say before it closes
// (unsaved marks) or goes back a step at a time: there the swipe is the same
// as its back arrow, so the page can ask first.
class SwipeBackTransitions extends CupertinoPageTransitionsBuilder {
  const SwipeBackTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => super.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    SwipeBack(on: () => !route.isFirst && route.isCurrent && route.popDisposition == RoutePopDisposition.doNotPop, onBack: () => route.navigator?.maybePop(), child: child),
  );
}

// A swipe in from the left edge calls [onBack], while [on] says so.
class SwipeBack extends StatelessWidget {
  const SwipeBack({super.key, required this.on, required this.onBack, required this.child});
  final ValueGetter<bool> on;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return child;
    return Stack(fit: StackFit.passthrough, children: [
      child,
      PositionedDirectional(
        start: 0,
        top: 0,
        bottom: 0,
        width: 22 + MediaQuery.paddingOf(context).left,
        child: _Edge(on: on, onBack: onBack),
      ),
    ]);
  }
}

class _Edge extends StatefulWidget {
  const _Edge({required this.on, required this.onBack});
  final ValueGetter<bool> on;
  final VoidCallback onBack;
  @override
  State<_Edge> createState() => _EdgeState();
}

class _EdgeState extends State<_Edge> {
  double moved = 0;
  late final _drag = HorizontalDragGestureRecognizer(debugOwner: this)
    ..onStart = ((_) => moved = 0)
    ..onUpdate = ((d) => moved += d.primaryDelta ?? 0)
    ..onEnd = (d) {
      if (mounted && (moved > 70 || (moved > 20 && (d.primaryVelocity ?? 0) > 400))) widget.onBack();
    };

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  // Taps, and swipes while it's off, go to the page underneath.
  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) => widget.on() ? _drag.addPointer(e) : null,
  );
}
