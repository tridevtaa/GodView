import 'package:flutter/material.dart';

import '../theme.dart';

// The tabs' own navigator: pages opened from a tab open inside it, so the
// tab bar (and the search bar and + above it) stay on screen. Each opened
// page ends above them; the first page (the tabs) runs underneath.
class KeptNav extends StatefulWidget {
  const KeptNav({super.key, required this.navKey, required this.room, required this.child, required this.onDepth});
  final GlobalKey<NavigatorState> navKey;
  final double room; // the height the bars take at the bottom
  final Widget child;
  final ValueChanged<int> onDepth; // pages open, 1 = just the tabs

  @override
  State<KeptNav> createState() => _KeptNavState();
}

class _KeptNavState extends State<KeptNav> {
  late final _watch = _Depth((n) => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.onDepth(n) : null));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.pageTransitionsTheme.builders;
    return Theme(
      data: theme.copyWith(
        pageTransitionsTheme: PageTransitionsTheme(builders: {for (final e in base.entries) e.key: _Room(e.value, widget.room)}),
      ),
      child: Navigator(
        key: widget.navKey,
        observers: [_watch],
        onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => widget.child, transitionDuration: Duration.zero),
      ),
    );
  }
}

class _Depth extends NavigatorObserver {
  _Depth(this.changed);
  final ValueChanged<int> changed;
  int n = 0;

  @override
  void didPush(Route route, Route? previousRoute) => changed(++n);
  @override
  void didPop(Route route, Route? previousRoute) => changed(--n);
  @override
  void didRemove(Route route, Route? previousRoute) => changed(--n);
}

// Wraps the platform's own transition; an opened page leaves [room] free at
// the bottom for the bars, in the page's colour.
class _Room extends PageTransitionsBuilder {
  const _Room(this.inner, this.room);
  final PageTransitionsBuilder inner;
  final double room;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => inner.delegatedTransition;
  @override
  Duration get transitionDuration => inner.transitionDuration;
  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      inner.buildTransitions(route, context, animation, secondaryAnimation, route.isFirst ? child : _Padded(room: room, child: child));
}

class _Padded extends StatelessWidget {
  const _Padded({required this.room, required this.child});
  final double room;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final kb = mq.viewInsets.bottom;
    return ColoredBox(
      color: C.appBg,
      child: Padding(
        padding: EdgeInsets.only(bottom: room),
        // The keyboard covers the bars too: the page only gives up what's left.
        child: MediaQuery(
          data: mq.copyWith(
            padding: mq.padding.copyWith(bottom: 0),
            viewPadding: mq.viewPadding.copyWith(bottom: 0),
            viewInsets: mq.viewInsets.copyWith(bottom: (kb - room).clamp(0, double.infinity)),
          ),
          child: child,
        ),
      ),
    );
  }
}
