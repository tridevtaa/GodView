import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/widgets/demi_peek.dart';

void main() {
  const hello = Peek(x: -5, last: 67, stay: 1000, at: 0.5);

  test('comes in from off the screen, never shows the cut side, and goes', () {
    expect(hello.where(0)!.$2.round(), -86);
    for (var ms = 0; ms < 4290; ms += 8) {
      final p = hello.where(ms)!;
      expect(p.$2, inInclusiveRange(-86.01, 0));
      expect(p.$1, inInclusiveRange(0, 79));
    }
    expect(hello.where(4300), isNull);
    expect(hello.where(910, left: 900)!.$1, 68);
    expect(hello.where(1401, left: 900), isNull);
    expect(hello.where(10, still: true), (67, -5.0));
    final r = Random(1), many = [for (var i = 0; i < 60; i++) Peek.random(r)];
    expect(many.where((p) => p.last == 22).length, inInclusiveRange(10, 30));
  });

  testWidgets('comes after half a minute without a touch, and every half minute', (t) async {
    final peek = demiPeek;
    addTearDown(() => demiPeek = peek);
    demiPeek = () => const Peek(x: -5, last: 67, stay: 60000, at: 0.5);
    expect(demiQuiet, const Duration(seconds: 30));
    var asked = 0;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [Positioned.fill(child: DemiPeek(onTap: () => asked++))]))));
    final demi = find.bySemanticsLabel('Ask Demi');
    Future<void> wait(int seconds) async {
      await t.pump(Duration(seconds: seconds));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400))); // the picture
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    await wait(20);
    await t.tapAt(const Offset(600, 500)); // still there: the wait starts again
    await wait(25);
    expect(demi, findsNothing);
    await wait(6);
    expect(demi, findsOneWidget);
    await t.tapAt(const Offset(600, 500));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
    expect(demi, findsNothing); // sent off
    expect(asked, 0);
    await wait(25);
    expect(demi, findsNothing);
    await wait(6);
    expect(demi, findsOneWidget); // and back
    await t.tapAt(t.getTopLeft(demi) + const Offset(40, 70));
    await t.pump();
    expect(asked, 1);
    expect(demi, findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
