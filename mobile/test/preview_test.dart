import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/api.dart' as api;
import 'package:godview/data/app_state.dart';
import 'package:godview/data/models.dart';
import 'package:godview/screens/shell.dart';
import 'package:godview/screens/student_fees.dart';
import 'package:godview/screens/student_profile.dart';
import 'package:godview/theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Renders the main screens with sample students, so layouts can be looked
// at without signing in. Writes test/goldens/*.png (not kept in git):
//   flutter test --update-goldens --dart-define=PREVIEW=true test/preview_test.dart
const preview = bool.fromEnvironment('PREVIEW');
Future<void> loadFonts() async {
  final loader = FontLoader('Montserrat');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(Future.value(ByteData.view(File('assets/fonts/Montserrat-$w.ttf').readAsBytesSync().buffer)));
  }
  await loader.load();
  final icons = FontLoader('MaterialIcons');
  final path = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/homebrew/share/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(path).existsSync()) {
    icons.addFont(Future.value(ByteData.view(File(path).readAsBytesSync().buffer)));
    await icons.load();
  }
}

AppState sample(String role) {
  final user = User(id: 'u1', appMetadata: const {}, userMetadata: const {'full_name': 'Priya Sharma'}, aud: 'authenticated', createdAt: '2026-01-01', email: 'priya@example.com');
  final school = School({'id': 's1', 'name': 'Demo Public School', 'slug': 'demo', 'created_at': '2026-01-01'});
  final app = AppState(user: user, memberships: [Membership(role: role, school: school, fullName: 'Priya Sharma')], membership: Membership(role: role, school: school, fullName: 'Priya Sharma'));
  app.session = AcademicSession({'id': 'x', 'name': '2026-27', 'starts_on': '2026-04-01', 'ends_on': '2027-03-31'});
  final names = ['Aarav Mehta', 'Diya Gupta', 'Kabir Singh', 'Isha Rani', 'Vivaan Jain', 'Anaya Kaur', 'Reyansh Rao', 'Myra Bansal', 'Arjun Verma', 'Sara Khan'];
  final dues = [0, 2500, 0, 4800, 1200, 0, 0, 3600, 0, 900];
  app.students = [
    for (var i = 0; i < names.length; i++)
      Student(
        {'id': 'st$i', 'name': names[i], 'admission_no': 'A/${1200 + i}', 'father_name': 'Rakesh ${names[i].split(' ').last}', 'mother_name': 'Sunita ${names[i].split(' ').last}', 'gender': i.isEven ? 'male' : 'female', 'dob': '2016-0${(i % 9) + 1}-12', 'admission_date': '2022-04-05', 'private': {'father_phone': '98765432${10 + i}', 'address': 'House ${10 + i}, Model Town', 'city': 'Ambala'}},
        {'class': i < 4 ? '4' : (i < 7 ? '5' : 'KG 2'), 'section': i < 7 ? 'A' : null, 'roll_no': '${(i % 4) + 1}', 'status': i == 6 ? 'inactive' : 'active'},
        {'billed': 36000, 'paid': 36000 - dues[i] - 12000, 'balance': dues[i] + 12000, 'due_now': dues[i], 'next_due_date': i == 3 ? '2026-10-10' : '2026-12-10'},
      ),
  ];
  return app;
}

Future<void> shot(WidgetTester t, Widget w, String name) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: w));
  await t.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  setUpAll(() async {
    await loadFonts();
    await initializeDateFormatting('en_IN');
    SharedPreferences.setMockInitialValues({'godview.collectors': ['Ramesh', 'Sunita']});
    api.loadAttendance = (_, _) async => [];
    api.leaveOn = (_, _) async => {'st2'};
    api.attendanceOverview = (_, _) async => [
          {'class': '4', 'section': 'A', 'students': 4, 'present': 3, 'late': 0, 'absent': 1, 'on_leave': 0, 'unmarked': 0, 'class_teacher': 'Priya Sharma'},
          {'class': '5', 'section': 'A', 'students': 3, 'present': 0, 'late': 0, 'absent': 0, 'on_leave': 0, 'unmarked': 3, 'class_teacher': 'Rohit Kumar'},
          {'class': 'KG 2', 'section': '', 'students': 3, 'present': 2, 'late': 0, 'absent': 0, 'on_leave': 1, 'unmarked': 0, 'class_teacher': null},
        ];
    api.feeSessionSummary = (_) async => {'billed': 1250000, 'collected': 830000, 'outstanding': 420000, 'due_now': 186000, 'students_due': 42};
    api.feeCollection = (_, _, _) async => [
          {'amount': 4800, 'method': 'upi', 'receipt_no': 'R-000412', 'student': {'name': 'Isha Rani'}},
          {'amount': 2500, 'method': 'cash', 'receipt_no': 'R-000411', 'student': {'name': 'Diya Gupta'}},
        ];
    api.studentLedger = (_, _) async {
      final months = ['04', '05', '06', '07', '08', '09', '10', '11', '12', '01', '02', '03'];
      final labels = ['Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', 'Jan', 'Feb', 'Mar'];
      final dues = <Due>[
        Due({'id': 'o1', 'session_id': 'old', 'period': 'opening', 'label': 'Balance from 2025-26', 'amount': 1500, 'concession': 0, 'paid': 0, 'balance': 1500, 'due_date': '2026-04-10'}, 'Monthly fee'),
        for (var i = 0; i < 12; i++)
          Due({
            'id': 'd$i', 'session_id': 'x', 'period': '${i < 9 ? 2026 : 2027}-${months[i]}', 'label': '${labels[i]} ${i < 9 ? 2026 : 2027}',
            'amount': 2400, 'concession': 0, 'paid': i < 6 ? 2400 : (i == 6 ? 1200 : 0), 'balance': i < 6 ? 0 : (i == 6 ? 1200 : 2400),
            'due_date': '${i < 9 ? 2026 : 2027}-${months[i]}-10',
          }, 'Monthly fee'),
      ];
      final payments = [
        Payment({'id': 'p1', 'amount': 8400, 'method': 'upi', 'paid_on': '2026-10-04', 'receipt_no': 'R-000320', 'status': 'success', 'collected_by': 'Ramesh'}),
        Payment({'id': 'p2', 'amount': 7200, 'method': 'cash', 'paid_on': '2026-06-12', 'receipt_no': 'R-000188', 'status': 'success', 'collected_by': 'Sunita'}),
      ];
      return (dues, payments);
    };
  });

  testWidgets('home (owner)', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('owner'), child: const Shell()), 'home');
  });

  testWidgets('students', skip: !preview, (t) async {
    final app = sample('owner');
    await t.pumpWidget(const SizedBox());
    await shot(t, AppScope(state: app, child: const Shell()), 'students-pre');
    await t.tap(find.bySemanticsLabel('Students'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/students.png'));
  });

  testWidgets('profile', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, StudentProfile(student: app.students![3], app: app), 'profile');
  });

  testWidgets('account', skip: !preview, (t) async {
    final app = sample('teacher');
    await shot(t, AppScope(state: app, child: const Shell()), 'account-pre');
    await t.tap(find.bySemanticsLabel('Account'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/account.png'));
  });

  testWidgets('attendance register (class teacher)', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: app, child: const Shell()), 'attendance-pre');
    await t.tap(find.bySemanticsLabel('Attendance'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp('Kabir Singh: Absent')));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/attendance-register.png'));
  });

  testWidgets('attendance overview (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'overview-pre');
    await t.tap(find.bySemanticsLabel('Attendance'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/attendance-overview.png'));
  });

  testWidgets('fees tab (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'fees-pre');
    await t.tap(find.bySemanticsLabel('Fees'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/fees.png'));
  });

  testWidgets('student fees and collect', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, StudentFees(student: app.students![3], app: app), 'student-fees');
    await t.tap(find.text('Collect fee'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/collect.png'));
  });
}
