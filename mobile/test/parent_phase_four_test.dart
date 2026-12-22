import 'package:flutter/material.dart';
import 'package:godview/parent/parent_api.dart' as api;
import 'package:godview/data/models.dart';
import 'package:godview/parent/report_card.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:godview/parent/parent_home.dart';
import 'package:godview/parent/parent_state.dart';
import 'package:godview/screens/messages.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));
  final child = api.Child(student: Student({'id': 's', 'name': 'Sam', 'school_id': 'abc'}, {'class': '5'}, null), school: {'name': 'Example School'});
  testWidgets('Parents can filter absences and retry a failed month', (tester) async {
    final original = api.attendanceMonth;
    addTearDown(() => api.attendanceMonth = original);
    var fail = true;
    api.attendanceMonth = (id, day) async {
      if (fail) throw Exception('offline');
      return [
        {'day': '2026-01-02', 'status': 'present'},
      ];
    };
    await tester.pumpWidget(
      MaterialApp(
        home: ChildAttendance(
          child: child,
          days: const [
            {'day': '2026-02-03', 'status': 'absent'},
            {'day': '2026-02-05', 'status': 'late'},
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('50% present'), findsOneWidget);
    await tester.tap(find.byType(FilterChip));
    await tester.pumpAndSettle();
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Late'), findsNothing);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load attendance.'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('100% present'), findsOneWidget);
  });
  testWidgets('Shareable exam report identifies school, child and exam', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ParentReportCard(
            child: child,
            grade: 'Grade 5',
            exam: 'Finals',
            rows: const [
              {'subject': 'Maths', 'marks': 75, 'max_marks': 100},
            ],
            isNew: (_) => false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Example School'), findsOneWidget);
    expect(find.text('Sam'), findsOneWidget);
    expect(find.textContaining('Finals'), findsOneWidget);
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Save or share report card'), findsOneWidget);
  });
  test('Attendance excludes unmarked days and counts late arrivals as present', () {
    expect(attendanceRate([]), isNull);
    expect(
      attendanceRate([
        for (final s in ['late', 'present', 'absent', 'leave']) {'status': s},
      ]),
      50,
    );
  });
  test('Parent messages and request search', () {
    expect(matchesParentMessage({'type': 'message', 'body': 'Science'}, 'science', false), isTrue);
    expect(matchesParentMessage({'type': 'message', 'body': 'Science'}, 'science', true), isFalse);
    expect(matchesParentMessage({'type': 'request', 'subject': 'Medical leave'}, 'leave', true), isTrue);
    expect(matchesParentMessage({'type': 'request', 'status': 'approved'}, 'approved', true), isTrue);
  });
  test('Muting badges preserves unread messages', () async {
    SharedPreferences.setMockInitialValues({});
    final st = ParentState(phone: '9876543210');
    st.unread = {'a:inbox': (2, null), 'a:fees': (1, null)};
    await st.setBadge('inbox', false);
    expect(st.total('a'), 1);
    await st.setBadge('inbox', true);
    expect(st.total('a'), 3);
  });
}
