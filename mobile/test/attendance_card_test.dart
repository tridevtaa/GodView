import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/widgets/home_more.dart';

void main() {
  testWidgets('Only fully marked classes count as complete', (tester) async {
    const rows = [MarkRow('A', Marks(present: 1, unmarked: 29)), MarkRow('B', Marks(unmarked: 30)), MarkRow('C', Marks(absent: 1, late: 1, leave: 1))];
    expect(const Marks().complete, isFalse);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttendanceCard(title: 'Attendance today', headline: '2 of 4 present', marks: rows.fold<Marks>(const Marks(), (sum, row) => sum + row.marks), classes: rows),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 of 3 complete'), findsOneWidget);
    expect(find.text('1/30 marked'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, closeTo(1 / 3, 0.001));
  });
}
