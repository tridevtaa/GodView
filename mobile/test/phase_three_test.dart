import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/app_state.dart';
import 'package:godview/data/models.dart';
import 'package:godview/data/api.dart' as api;
import 'package:godview/screens/attendance.dart';
import 'package:godview/screens/collection_report.dart';
import 'package:godview/data/fee_dues.dart';
import 'package:godview/theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'preview_test.dart' show sample, loadFonts;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('en_IN');
    await loadFonts();
  });

  testWidgets(
    'register restores a late mark and keeps approved leave on all present',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final app = sample('teacher')
        ..classTeacherOf = [
          {'class': '4', 'section': 'A'},
        ];
      api.loadAttendance = (_, _) async => [];
      api.leaveOn = (_, _) async => {'st1'};
      Future<void> open() async {
        await t.pumpWidget(
          MaterialApp(
            theme: godviewTheme(),
            home: AppScope(state: app, child: const AttendanceScreen()),
          ),
        );
        await t.pumpAndSettle();
      }

      await open();
      await t.tap(find.text('T').first);
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
      await open();
      expect(find.textContaining('Draft restored'), findsOneWidget);
      expect(find.textContaining('1 late', findRichText: true), findsWidgets);
      await t.tap(find.text('All present'));
      await t.pumpAndSettle();
      expect(find.textContaining('1 leave', findRichText: true), findsWidgets);
      expect(find.textContaining('1 late', findRichText: true), findsNothing);
    },
  );
  test('rolling week crosses the year and month boundaries', () {
    final today = DateTime(2026, 1, 3);
    expect(reportRange(today, '7 days', null), (DateTime(2025, 12, 28), today));
    expect(reportRange(today, 'Month', null).$1, DateTime(2026, 1, 1));
    expect(
      reportRange(today, 'Session', '2025-04-01').$1,
      DateTime(2025, 4, 1),
    );
  });
  test('ageing thresholds and collector totals', () {
    expect(aging(0), 'Due today');
    expect(aging(15), '1–15 days');
    expect(aging(16), '16–30 days');
    expect(aging(61), '61+ days');
    expect(
      groupAmounts([
        {'amount': '25.25', 'method': 'cash'},
        {'amount': 11.75, 'method': 'cash'},
      ], (p) => p['method']),
      {'cash': 37},
    );
    expect(csvCell('=A1'), '"\'=A1"');
  });
  test('monthly attendance counts exclude unmarked days', () {
    final s = Student({'id': '1', 'name': 'Test'}, {'class': '5'}, null);
    final row = monthlyRows(
      [s],
      [
        {'student_id': '1', 'day': '2026-01-03', 'status': 'late'},
        {'student_id': '1', 'day': '2026-01-07', 'status': 'absent'},
        {'student_id': '2', 'day': '2026-01-08', 'status': 'leave'},
      ],
      31,
    ).single;
    expect(row.sublist(4, 8), [0, 1, 1, 0]);
    expect(row[10], 'late');
    expect(row[8], '');
  });
  test('selected dues are paid first, excess remains a credit', () {
    final earlier = Due({
      'id': 'old',
      'balance': 80,
      'due_date': '2026-01-01',
    }, 'Fee');
    final later = Due({
      'id': 'new',
      'balance': 40,
      'due_date': '2026-02-01',
    }, 'Fee');
    final (items, credit) = coverage(130, [earlier, later], {'new'});
    expect(items.first.due.id, 'new');
    expect(credit, 10);
    expect(coverage(15, [earlier, later], {'new'}).$1.single.part, true);
  });
}

String aging(int days) =>
    ageingBucket('2026-01-01', DateTime(2026, 1, 1 + days));
