import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/auth_gate.dart';
import 'package:godview/parent/parent_api.dart';
import 'package:godview/parent/parent_app.dart';
import 'package:godview/parent/parent_state.dart';
import 'package:godview/theme.dart';
import 'package:godview/widgets/school_pass.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('children are scoped to guardian links across schools', () {
    expect(linkedChildIds([]), isEmpty);
    expect(
      linkedChildIds([
        {
          'children': [
            {'id': 'a'},
            {'id': 'b'},
          ],
        },
        {
          'children': [
            {'id': 'b'},
            {'id': 'c'},
          ],
        },
      ]),
      ['a', 'b', 'c'],
    );
    expect(maskedPhone('919876543210'), '+91  ••••• •3210');
    expect(maskedPhone('987'), isNot(contains('987')));
  });

  test('retry keeps the error screen available and skips unread calls until a child exists', () async {
    SharedPreferences.setMockInitialValues({});
    final original = parentFamily;
    final originalUnread = parentUnread;
    addTearDown(() {
      parentFamily = original;
      parentUnread = originalUnread;
    });
    final state = ParentState(phone: '9876543210');
    var calls = 0;
    parentUnread = () async {
      calls++;
      return [];
    };
    parentFamily = () async => throw const PostgrestException(message: 'timeout', code: '57014');
    await state.load();
    expect(state.loading, isFalse);
    expect(state.error, contains('too long'));
    final retry = Completer<List<Child>>();
    parentFamily = () => retry.future;
    final loading = state.load();
    expect(state.loading, isTrue);
    expect(state.error, isNotNull);
    retry.complete([]);
    await loading;
    expect(state.error, isNull);
    expect(state.loading, isFalse);
    expect(state.children, isEmpty);
    expect(calls, 0);
  });

  for (final checking in [false, true]) {
    testWidgets('recovery actions work on a small screen during ${checking ? 'staff access' : 'family loading'}', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var retries = 0, switches = 0, exits = 0;
      Widget screen(bool loading) => MaterialApp(
        theme: godviewTheme(),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(1.3), disableAnimations: true),
          child: checking
              ? CheckingAccess(email: 'teacher@example.org', onSwitch: () => switches++, onSignOut: () => exits++)
              : FamilyAccess(
                  phone: '9876543210',
                  loading: loading,
                  error: 'Try again.',
                  onRetry: () => retries++,
                  onSwitch: () => switches++,
                  onLeave: () => exits++,
                ),
        ),
      );
      await tester.pumpWidget(screen(false));
      if (!checking) {
        await tester.ensureVisible(find.text('Try again'));
        await tester.tap(find.text('Try again'));
        expect(retries, 1);
        await tester.pumpWidget(screen(true));
        expect(tester.widget<FilledButton>(find.byType(FilledButton)).enabled, isFalse);
      }
      for (final label in ['Switch account', 'Sign out and go back']) {
        await tester.ensureVisible(find.text(label));
        await tester.pump();
        await tester.tap(find.text(label));
      }
      expect(switches, 1);
      expect(exits, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
