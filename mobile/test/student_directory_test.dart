import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/app_state.dart';
import 'package:godview/data/models.dart';
import 'package:godview/parent/parent_api.dart' as api;
import 'package:godview/screens/students.dart';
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

  test(
    'search both parents and sort numeric rolls with missing entries last',
    () {
      final a = Student(
        {
          'id': 'a',
          'mother_phone': '98765-43210',
          'father_phone': '9000000001',
          'mother_name': 'Priya',
          'admission_no': 'AA/25',
        },
        {'roll_no': '10'},
        null,
      );
      final b = Student({'id': 'b'}, {'roll_no': '2'}, null);
      final c = Student({'id': 'c'}, {}, null);
      for (final query in ['98765 43210', '9000000001', 'PRIYA', 'aa/25']) {
        expect(a.matchesQuery(query), isTrue);
      }
      final list = [c, a, b]..sort((x, y) => compareStudents(x, y, 'Roll no.'));
      expect(list, [b, a, c]);
    },
  );

  testWidgets('open student, read history and return to recent profiles', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final app = sample('owner');
    final before = api.attendanceMonth;
    addTearDown(() => api.attendanceMonth = before);
    api.attendanceMonth = (_, day) async => [
      {'day': day, 'status': 'late'},
    ];
    await t.pumpWidget(
      MaterialApp(
        theme: godviewTheme(),
        home: AppScope(state: app, child: const StudentsScreen()),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('All 9'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aarav Mehta'));
    await t.pumpAndSettle();
    expect(find.text('Admission #A/1200'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Daily records'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await t.pumpAndSettle();
    expect(find.text('Present 1 of 1 days · 100%'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Recent'));
    await t.pumpAndSettle();
    expect(find.text('Aarav Mehta'), findsOneWidget);
    expect(find.text('Diya Gupta'), findsNothing);
  });
}
