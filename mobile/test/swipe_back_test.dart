import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/theme.dart';
import 'package:godview/widgets/kept_nav.dart';
import 'package:godview/widgets/swipe_back.dart';

Future<void> swipe(WidgetTester t, {double from = 5, double by = 300}) async {
  await t.timedDragFrom(Offset(from, 400), Offset(by, 0), const Duration(milliseconds: 250));
  await t.pumpAndSettle();
}

void main() {
  final iPhone = TargetPlatformVariant.only(TargetPlatform.iOS);

  Future<NavigatorState> open(WidgetTester t, Widget page) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(theme: godviewTheme(), home: KeptNav(navKey: nav, room: 100, onDepth: (_) {}, child: const Scaffold(body: Text('tabs')))));
    nav.currentState!.push(MaterialPageRoute(builder: (_) => page));
    await t.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
    return nav.currentState!;
  }

  testWidgets('a page goes back, only from the edge', variant: iPhone, (t) async {
    await open(t, const Scaffold(body: Text('page')));
    await swipe(t, from: 200, by: 150);
    expect(find.text('page'), findsOneWidget);
    await swipe(t);
    expect(find.text('page'), findsNothing);
    expect(find.text('tabs'), findsOneWidget);
  });

  testWidgets('a page with something unsaved asks, once', variant: iPhone, (t) async {
    var asked = 0;
    await open(t, PopScope(canPop: false, onPopInvokedWithResult: (popped, _) => popped ? null : asked++, child: const Scaffold(body: Text('page'))));
    await swipe(t, by: 30);
    expect(asked, 0);
    await swipe(t);
    expect(asked, 1);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('taps at the edge still reach the page', variant: iPhone, (t) async {
    var taps = 0;
    await open(t, PopScope(canPop: false, child: Scaffold(body: Column(children: [const Text('page'), Expanded(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++))]))));
    await t.tapAt(const Offset(5, 400));
    expect(taps, 1);
  });

  testWidgets('a class in a tab goes back to the classes, not to the next tab', variant: iPhone, (t) async {
    final pages = PageController(initialPage: 1);
    var open = true;
    await t.pumpWidget(MaterialApp(
      home: PageView(controller: pages, children: [
        const Text('home'),
        SwipeBack(on: () => open, onBack: () => open = false, child: const ColoredBox(color: Colors.white, child: SizedBox.expand())),
      ]),
    ));
    await swipe(t);
    expect((open, pages.page), (false, 1.0));
    await swipe(t);
    expect(pages.page, 0.0);
  });
}
