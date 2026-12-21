import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/models.dart';
import 'package:godview/parent/parent_api.dart';
import 'package:godview/parent/upi_pay.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('en_IN'));
  testWidgets('choose an app with the remaining balance, cancel or continue to UTR', (t) async {
    const channel = MethodChannel('in.godview.app/upi');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final old = loadUpiClaims;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      loadUpiClaims = old;
    });
    loadUpiClaims = (_) async => [
      {'status': 'pending', 'amount': 50, 'paid_on': '2026-10-01'},
    ];
    final requests = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      return requests.length > 1;
    });
    final child = Child(student: Student({'id': '1', 'name': 'Sam'}, {}, null), school: {'upi_id': 'demo@bank', 'name': 'A & B'});
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UpiPayCard(child: child, due: 200)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.textContaining('by UPI').last);
    await t.pumpAndSettle();
    final choose = find.text('Choose a UPI app');
    await t.tap(choose);
    await t.pumpAndSettle();
    expect(find.textContaining('Couldn’t open'), findsOneWidget);
    expect(requests.single.method, 'choose');
    final link = Uri.parse(requests.single.arguments as String);
    expect(link.queryParameters, containsPair('am', '150.00'));
    expect(link.queryParameters, containsPair('pa', 'demo@bank'));
    expect(link.queryParameters, containsPair('pn', 'A & B'));
    await t.tap(choose);
    await t.pumpAndSettle();
    expect(find.text('Send to school'), findsNothing);
    await t.tap(find.text('I’ve paid · Enter UTR'));
    await t.pumpAndSettle();
    expect(find.text('Send to school'), findsOneWidget);
  });
}
