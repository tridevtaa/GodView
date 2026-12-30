import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/models.dart';
import 'package:godview/widgets/receipt.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  Widget receipt(num balance, {String status = 'success'}) => MaterialApp(
    home: ReceiptScreen(
      school: const {'name': 'Test School'},
      studentName: 'Isha',
      classText: 'Class 5',
      payment: Payment({
        'id': 'p',
        'amount': 2000,
        'method': 'cash',
        'paid_on': '2026-12-30',
        'receipt_no': 'R-1',
        'status': status,
        'allocations': [
          {'invoice_id': 'a', 'amount': 2000},
        ],
      }),
      dues: [
        Due({'id': 'a', 'label': 'Dec 2026', 'amount': 5500, 'concession': 500, 'balance': balance}, 'Tuition fee'),
      ],
    ),
  );

  testWidgets('a part payment receipt says what is left', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640)); // a small phone
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(receipt(3000));
    expect(find.text('FEE RECEIPT · PART PAYMENT'), findsOneWidget);
    expect(find.text('Fee ₹5,000 · ₹3,000 left'), findsOneWidget);
    expect(find.textContaining('Still due on'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a cleared or cancelled one does not', (t) async {
    await t.pumpWidget(receipt(0));
    expect(find.text('FEE RECEIPT'), findsOneWidget);
    expect(find.textContaining('Still due on'), findsNothing);
    await t.pumpWidget(receipt(3000, status: 'cancelled'));
    expect(find.textContaining('Still due on'), findsNothing);
  });
}
