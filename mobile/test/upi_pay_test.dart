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
  test('Each launch has a unique reference and preserves bank fields', () {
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
      if (requests.length == 1) throw PlatformException(code: 'no_app');
      return true;
    });
    final child = Child(student: Student({'id': '1', 'name': 'Sam'}, {}, null), school: {'upi_id': 'demo@bank', 'upi_mcc': '8211', 'name': 'A & B'});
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
    expect(find.textContaining('No UPI app was found'), findsOneWidget);
    expect(find.text('Copy UPI ID'), findsOneWidget);
    expect(find.text('Hide QR'), findsOneWidget);
    expect(requests.single.method, 'choose');
    final link = Uri.parse(requests.single.arguments as String);
    expect(link.queryParameters, containsPair('am', '150.00'));
    expect(link.queryParameters, containsPair('pa', 'demo@bank'));
    expect(link.queryParameters, containsPair('pn', 'A & B'));
    final retry = find.text('Check for apps again');
    await t.ensureVisible(retry);
    await t.tap(retry);
    await t.pumpAndSettle();
    expect(Uri.parse(requests.last.arguments as String).queryParameters['tr'], isNot(link.queryParameters['tr']));
    expect(find.text('Send to school'), findsNothing);
    await t.ensureVisible(find.text('I’ve paid · Enter UTR'));
    await t.tap(find.text('I’ve paid · Enter UTR'));
    await t.pumpAndSettle();
    expect(find.text('Send to school'), findsOneWidget);
  });
  testWidgets('no merchant code: copy the UPI ID, no app buttons or QR', (t) async {
    final old = loadUpiClaims;
    addTearDown(() => loadUpiClaims = old);
    loadUpiClaims = (_) async => [];
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final child = Child(student: Student({'id': '1', 'name': 'Sam'}, {}, null), school: {'upi_id': 'demo@bank', 'name': 'A & B'});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: UpiPayCard(child: child, due: 200))));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('by UPI').last);
    await t.pumpAndSettle();
    expect(find.text('Choose a UPI app'), findsNothing);
    expect(find.text('Show QR'), findsNothing);
    await t.tap(find.text('Copy UPI ID'));
    await t.pumpAndSettle();
    expect(copied, 'demo@bank');
    expect(find.text('Copied'), findsOneWidget);
    await t.ensureVisible(find.text('I’ve paid · Enter UTR'));
    await t.tap(find.text('I’ve paid · Enter UTR'));
    await t.pumpAndSettle();
    expect(find.text('Send to school'), findsOneWidget);
  });

  test('links need a merchant code and a bank that takes them', () {
    expect(takesLinks({'upi_id': 'demo@bank', 'upi_mcc': '8211'}), isTrue);
    expect(takesLinks({'upi_id': 'demo@bank', 'upi_mcc': null}), isFalse);
    expect(takesLinks({'upi_id': 'demo@PSBpay ', 'upi_mcc': '8299'}), isFalse);
  });
}
