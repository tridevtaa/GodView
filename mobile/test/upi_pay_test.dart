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
        home: Scaffold(body: SingleChildScrollView(child: UpiPayCard(child: child, due: 200, hero: (action) => ColoredBox(color: Colors.black, child: action ?? const SizedBox())))),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('With the school'), findsOneWidget);
    expect(find.text('School checks'), findsOneWidget);
    await t.tap(find.text('Pay ₹150 by UPI'));
    await t.pumpAndSettle();
    expect(find.text('₹150'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Copy amount'), findsOneWidget);
    expect(find.text('Copy UPI ID'), findsOneWidget);
    expect(find.text('Download QR'), findsOneWidget);
    expect(find.text('Show QR'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    await t.tap(find.text('I’ve already paid'));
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

  test('what to say about payments sent in', () {
    final now = DateTime(2026, 12, 24, 12);
    DbRow claim(String id, String status, num amount, int days, [int? decided]) => {
      'id': id,
      'status': status,
      'amount': amount,
      'created_at': now.subtract(Duration(days: days)).toIso8601String(),
      if (decided != null) 'decided_at': now.subtract(Duration(days: decided)).toIso8601String(),
    };
    final news = upiNews([
      claim('a', 'pending', 2000, 0),
      claim('b', 'rejected', 2000, 1), // sent again since
      claim('c', 'rejected', 500, 2),
      claim('d', 'confirmed', 700, 9, 1),
      claim('e', 'rejected', 900, 20), // long ago
      claim('f', 'pending', 100, 40),
    ], now);
    expect([for (final c in news.checking) c['id']], ['a', 'f']);
    expect([for (final c in news.notFound) c['id']], ['c']);
    expect(news.received?['id'], 'd');
    expect(upiNews([claim('d', 'confirmed', 700, 9, 4)], now).received, isNull);
  });

  testWidgets('the school’s answer shows by itself, and a payment it couldn’t find can be sent again', (t) async {
    final old = loadUpiClaims;
    addTearDown(() => loadUpiClaims = old);
    DbRow claim(String status) => {'id': 'x', 'status': status, 'amount': 50, 'paid_on': '2026-12-23', 'reason': 'Not in our bank statement', 'created_at': DateTime.now().toIso8601String()};
    var now = 'pending', reloads = 0;
    loadUpiClaims = (_) async => [claim(now)];
    final child = Child(student: Student({'id': '1', 'name': 'Sam'}, {}, null), school: {'upi_id': 'demo@bank', 'name': 'A'});
    var revision = 0;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (context, set) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: UpiPayCard(child: child, due: 200, revision: revision, hero: (action) => action ?? const SizedBox(), onSent: () => set(() => (reloads++, revision++))),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Pay ₹150 by UPI'), findsOneWidget);
    await t.pump(const Duration(seconds: 21));
    expect(reloads, 0);
    now = 'rejected';
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(reloads, 1);
    expect(find.text('With the school'), findsNothing);
    expect(find.text('Not in our bank statement'), findsOneWidget);
    expect(find.text('Pay ₹200 by UPI'), findsOneWidget);
    await t.tap(find.text('Enter the UTR again'));
    await t.pumpAndSettle();
    expect(find.text('Send to school'), findsOneWidget);
  });
}
