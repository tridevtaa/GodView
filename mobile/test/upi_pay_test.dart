import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/models.dart';
import 'package:godview/parent/parent_api.dart';
import 'package:godview/parent/upi_pay.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('en_IN'));
  test('Each QR has a unique reference and preserves bank fields', () {
    Uri request([String? mc]) => Uri.parse(upiLink(upiId: ' demo@bank ', name: 'A & B', merchantCode: mc, amount: 7360.25));
    final a = request('1234').queryParameters;
    expect(a['pa'], 'demo@bank');
    expect(a['pn'], 'A & B');
    expect(a['am'], '7360.25');
    expect(a['cu'], 'INR');
    expect(a['mc'], '1234');
    expect(a['tr'], matches(RegExp(r'^GV[a-f0-9]{20}$')));
    expect(request().queryParameters['tr'], isNot(a['tr']));
    expect(request().queryParameters.containsKey('mc'), isFalse);
    expect(request('0000').queryParameters.containsKey('mc'), isFalse);
  });
  testWidgets('copy the fixed remaining balance and enter UTR from Fees', (t) async {
    final old = loadUpiClaims;
    addTearDown(() => loadUpiClaims = old);
    loadUpiClaims = (_) async => [
      {'status': 'pending', 'amount': 50, 'paid_on': '2026-10-01'},
    ];
    final child = Child(student: Student({'id': '1', 'name': 'Sam'}, {}, null), school: {'upi_id': 'demo@bank', 'name': 'A & B'});
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UpiPayCard(child: child, due: 200)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.textContaining('by UPI').last);
    await t.pumpAndSettle();
    expect(find.text('₹150'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Copy amount'), findsOneWidget);
    expect(find.text('Copy UPI ID'), findsOneWidget);
    expect(find.text('Download QR'), findsOneWidget);
    expect(find.text('Show QR'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    await t.tap(find.text('I’ve already paid · Enter UTR'));
    await t.pumpAndSettle();
    expect(find.text('Send to school'), findsOneWidget);
    // They paid part of it
    final send = claimUpiPayment;
    addTearDown(() => claimUpiPayment = send);
    num? sent;
    claimUpiPayment = (_, amount, _, _) async => sent = amount;
    final amount = find.byType(TextField).first;
    await t.tap(amount);
    await t.pumpAndSettle();
    await t.enterText(amount, '100.5');
    await t.enterText(find.byType(TextField).last, '512345678901');
    await t.pumpAndSettle();
    expect(find.text('₹49.50 will still be due'), findsOneWidget);
    await t.enterText(amount, '');
    await t.pumpAndSettle();
    await t.tap(find.text('Send to school'));
    expect(sent, isNull);
    await t.enterText(amount, '100.5');
    await t.pumpAndSettle();
    await t.tap(find.text('Send to school'));
    await t.pumpAndSettle();
    expect(sent, 100.5);
  });
}
