import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/home_layout.dart';
import 'package:godview/widgets/customise_home.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Order rules match the website', () {
    expect(placeNew([], ['a', 'b', 'c']), ['a', 'b', 'c']);
    expect(placeNew(['c', 'a'], ['a', 'b', 'c']), ['c', 'a', 'b']);
    expect(placeNew(['b'], ['new', 'b']), ['new', 'b']);
    expect(keepOthers(['a', 'web', 'b'], ['b', 'a']), ['b', 'a', 'web']);
    expect(keepOthers(['web', 'web2', 'a'], ['a']), ['web', 'web2', 'a']);
  });

  test('A change keeps the website’s cards, sizes and hidden cards', () {
    final next = const HomeLayout({
      'order': ['a', 'web', 'b'],
      'hidden': ['web'],
      'sizes': {'web': 'wide'},
    }).change(['a', 'b'], order: ['b', 'a'], hidden: {'a'});
    expect(next.order, ['b', 'a', 'web']);
    expect(next.hidden, {'web', 'a'});
    expect(next.raw['sizes'], {'web': 'wide'});
    expect(next.visible(['a', 'b']), ['b']);
  });

  test('Pinned cards come first, small ones are half as wide', () {
    const saved = HomeLayout({'order': ['a', 'b', 'c'], 'hidden': <String>[], 'pinned': ['web', 'c'], 'sizes': {'a': 'small', 'web': 'full'}});
    expect(saved.visible(['a', 'b', 'c']), ['c', 'a', 'b']);
    expect(saved.small('a'), isTrue);
    final next = saved.change(['a', 'b', 'c'], order: ['a', 'b', 'c'], hidden: {}, pinned: {'b'}, sizes: {'a': 'wide'});
    expect(next.pinned, ['web', 'b']);
    expect(next.sizes, {'a': 'wide', 'web': 'full'});
  });

  test('The newer copy wins, and an offline change is sent up', () async {
    final oldFetch = fetchHomeLayout, oldStore = storeHomeLayout;
    addTearDown(() {
      fetchHomeLayout = oldFetch;
      storeHomeLayout = oldStore;
    });
    SharedPreferences.setMockInitialValues({});
    Map<String, dynamic>? server = {'order': ['b'], 'hidden': <String>[], 'at': 5};
    fetchHomeLayout = (_) async => server;
    storeHomeLayout = (_, _) async => throw Exception('offline');
    expect((await syncHomeLayout('s', 'me')).order, ['b']);
    expect(await saveHomeLayout('s', 'me', const HomeLayout({'order': ['c'], 'hidden': <String>[], 'at': 9})), isFalse);
    storeHomeLayout = (_, layout) async => server = layout;
    expect((await syncHomeLayout('s', 'me')).order, ['c']);
    expect(server!['at'], 9);
    // Someone else on this phone doesn't get it
    expect(await readLocalLayout('s', 'other'), isNull);
  });

  testWidgets('The sheet lists every card, empty and hidden ones too', (tester) async {
    final oldFetch = fetchHomeLayout;
    addTearDown(() => fetchHomeLayout = oldFetch);
    SharedPreferences.setMockInitialValues({});
    fetchHomeLayout = (_) async => {'order': <String>[], 'hidden': ['gone'], 'at': 1};
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: _Home())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customise Home'));
    await tester.pumpAndSettle();
    expect(find.text('Shown'), findsOneWidget);
    expect(find.text('Hidden by me'), findsOneWidget);
    expect(find.text('No data'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(3));
  });

  testWidgets('Hide a card, move one, reset', (tester) async {
    HomeLayout? got;
    Future<void> open(HomeLayout layout) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => got = await showModalBottomSheet<HomeLayout>(context: context, isScrollControlled: true, builder: (_) => CustomiseSheet(layout: layout, keys: const ['a', 'quiet', 'b', 'c'], labels: const {'a': 'Fees', 'b': 'Results', 'c': 'Notices'})),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(const HomeLayout());
    expect(find.text('Reset'), findsNothing);
    await tester.tap(find.byType(Switch).at(1));
    final drag = await tester.startGesture(tester.getCenter(find.byIcon(Icons.drag_handle_rounded).at(2)));
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, -16));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    // A card with nothing to show today keeps its place
    expect(got!.order, ['c', 'a', 'quiet', 'b']);
    expect(got!.hidden, {'b'});

    await open(got!);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(got!.custom, isFalse);
    expect(got!.at, greaterThan(0));
  });
}

class _Home extends StatefulWidget {
  const _Home();
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> with CustomisableHome {
  @override
  String get layoutScope => 's';
  @override
  String get layoutAccount => 'me';
  @override
  void initState() {
    super.initState();
    loadLayout();
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Column(
        children: homeCards([
          (key: 'on', label: 'Shown', card: const SizedBox(height: 80)),
          (key: 'empty', label: 'No data', card: const SizedBox(height: 40)),
          (key: 'gone', label: 'Hidden by me', card: const SizedBox(height: 80)),
        ]),
      ),
    ],
  );
}
