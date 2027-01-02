import 'dart:io';

import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/ai_employee.dart';
import 'package:godview/data/wa_papers.dart';
import 'package:godview/data/ai_story.dart';
import 'package:godview/screens/ai_employee.dart';
import 'package:godview/screens/home.dart' show HomeScreen;
import 'package:godview/screens/more.dart' show showMore;
import 'package:godview/data/profile_api.dart' as profile;
import 'package:godview/data/signup_api.dart';
import 'package:godview/screens/staff_signup.dart';
import 'package:godview/auth_gate.dart';
import 'package:godview/data/api.dart' as api;
import 'package:godview/data/home_api.dart' as homeapi;
import 'package:godview/data/access_api.dart' as access;
import 'package:godview/data/home_layout.dart' as layout;
import 'package:godview/screens/visitors.dart';
import 'package:godview/data/app_state.dart';
import 'package:godview/data/format.dart';
import 'package:godview/data/models.dart';
import 'package:godview/parent/parent_api.dart' as papi;
import 'package:godview/parent/parent_more.dart' show openCalendar;
import 'package:godview/parent/parent_app.dart';
import 'package:godview/parent/parent_state.dart';
import 'package:godview/screens/checkin.dart';
import 'package:godview/screens/home_cards.dart';
import 'package:godview/widgets/fact_card.dart';
import 'package:godview/screens/demi.dart';
import 'package:godview/screens/messages.dart';
import 'package:godview/screens/two_step.dart';
import 'package:godview/screens/notices.dart';
import 'package:godview/screens/planner.dart';
import 'package:godview/screens/results.dart';
import 'package:godview/push.dart';
import 'package:godview/screens/shell.dart';
import 'package:godview/screens/staff_access.dart';
import 'package:godview/screens/student_fees.dart';
import 'package:godview/screens/student_form.dart';
import 'package:godview/screens/student_profile.dart';
import 'package:godview/data/home_facts.dart';
import 'package:godview/widgets/common.dart';
import 'package:godview/widgets/demi_peek.dart';
import 'package:godview/theme.dart';
import 'package:godview/widgets/home_extras.dart';
import 'package:godview/widgets/home_more.dart';
import 'package:godview/widgets/logo_splash.dart';
import 'package:godview/screens/account.dart';
import 'package:godview/widgets/upi_claims.dart' as upic;
import 'package:godview/parent/upi_pay.dart' as upip;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Renders the main screens with sample students, so layouts can be looked
// at without signing in. Writes test/goldens/*.png (not kept in git):
//   flutter test --update-goldens --dart-define=PREVIEW=true test/preview_test.dart
const preview = bool.fromEnvironment('PREVIEW');
String localDayPlus(int d) => DateTime.now().add(Duration(days: d)).toIso8601String().substring(0, 10);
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
  // Phosphor (tab bar, quick actions, search), from its package's fonts.
  final ph = Directory('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev').listSync().whereType<Directory>().where((d) => d.path.contains('phosphor_flutter-')).lastOrNull;
  for (final (family, file) in const [('Regular', 'Phosphor'), ('Fill', 'Phosphor-Fill'), ('Bold', 'Phosphor-Bold')]) {
    final f = File('${ph?.path}/lib/fonts/$file.ttf');
    if (!f.existsSync()) continue;
    final l = FontLoader('packages/phosphor_flutter/Phosphor$family')..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
    await l.load();
  }
}

bool premiumFamily = false; // the parents' school is on Premium

AppState sample(String role, {String plan = 'free'}) {
  final user = User(id: 'u1', appMetadata: const {}, userMetadata: const {'full_name': 'Priya Sharma'}, aud: 'authenticated', createdAt: '2026-01-01', email: 'priya@example.com');
  final school = School({'id': 's1', 'name': 'Demo Public School', 'slug': 'demo', 'plan': plan, 'created_at': '2026-01-01'});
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

// Pictures load outside a test's own clock.
Future<void> pictures(WidgetTester t) async {
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      final image = (e.widget as Image).image;
      if (image is AssetImage) await precacheImage(image, e);
    }
  });
  await t.pumpAndSettle();
}

Future<void> shot(WidgetTester t, Widget w, String name, {Size size = const Size(390, 844)}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: w));
  await t.pumpAndSettle();
  await pictures(t);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

// Academics opens from the search bar (or More): tap the bar, then the screen.
// Scrolls [f] to the middle of the screen (clear of the bars), then taps it.
Future<void> tapMid(WidgetTester t, Finder f, {bool tap = true}) async {
  await Scrollable.ensureVisible(t.element(f), alignment: 0.4);
  await t.pumpAndSettle();
  if (tap) await t.tap(f);
}

Future<void> openVia(WidgetTester t, String screen) async {
  await t.tap(find.byKey(const ValueKey('search-bar')));
  await t.pumpAndSettle();
  await t.tap(find.text(screen).last);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    demiQuiet = const Duration(hours: 9); // no surprises in the pictures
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
    api.feeCollection = (_, from, to) async => [
          {'amount': 4800, 'method': 'upi', 'receipt_no': 'R-000412', 'paid_on': localDayPlus(0), 'student': {'name': 'Isha Rani'}},
          {'amount': 2500, 'method': 'cash', 'receipt_no': 'R-000411', 'paid_on': localDayPlus(0), 'student': {'name': 'Diya Gupta'}},
          for (final (d, a) in [(1, 12400), (2, 6800), (3, 0), (4, 15200), (5, 9600), (6, 4100)])
            if (a > 0) {'amount': a, 'method': 'cash', 'receipt_no': 'R-0003$d', 'paid_on': localDayPlus(-d), 'student': {'name': 'Someone'}},
        ].where((p) => '${p['paid_on']}'.compareTo(from) >= 0 && '${p['paid_on']}'.compareTo(to) <= 0).toList();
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
        Payment({'id': 'p1', 'amount': 8400, 'method': 'upi', 'paid_on': '2026-10-04', 'receipt_no': 'R-000320', 'status': 'success', 'collected_by': 'Ramesh', 'allocations': [{'invoice_id': 'd4', 'amount': 2400}, {'invoice_id': 'd5', 'amount': 2400}, {'invoice_id': 'd6', 'amount': 1200}, {'invoice_id': 'o1', 'amount': 1500}]}),
        Payment({'id': 'p2', 'amount': 7200, 'method': 'cash', 'paid_on': '2026-06-12', 'receipt_no': 'R-000188', 'status': 'success', 'collected_by': 'Sunita'}),
      ];
      return (dues, payments);
    };
    DbRow mark(String id, String exam, String subject, num? marks, num max, String by, String at) =>
        {'id': '$id$exam$subject', 'student_id': id, 'exam': exam, 'subject': subject, 'marks': marks, 'max_marks': max, 'entered_by': by, 'updated_at': at};
    api.latestExam = (_) async => ('Unit Test 1', {'st0', 'st1', 'st2', 'st3', 'st4', 'st5'});
    api.sessionResults = (_) async => [
          for (final (i, m) in [(0, 18), (1, 15), (2, 9), (3, null)]) mark('st$i', 'Unit Test 1', 'Maths', m, 20, 'priya@example.com', '2026-11-20T10:00:00Z'),
          for (final (i, m) in [(0, 16), (1, 17), (2, 14), (3, 19)]) mark('st$i', 'Unit Test 1', 'English', m, 20, 'priya@example.com', '2026-11-21T10:00:00Z'),
          for (final (i, m) in [(4, 11), (5, 7)]) mark('st$i', 'Unit Test 1', 'Maths', m, 20, 'rohit@example.com', '2026-11-22T10:00:00Z'),
          for (final (i, m) in [(0, 72), (1, 64), (3, 88)]) mark('st$i', 'Half Yearly', 'Science', m, 100, 'priya@example.com', '2026-12-12T10:00:00Z'),
        ];
    api.staffNames = (_) async => {'priya@example.com': 'Priya Sharma', 'rohit@example.com': 'Rohit Kumar'};
    api.testResults = (_, _, _) async => [
          {'student_id': 'st0', 'marks': 18, 'max_marks': 20},
          {'student_id': 'st1', 'marks': 15.5, 'max_marks': 20},
        ];
    api.studentResults = (_, _) async => [
          for (final (s, m) in [('English', 19), ('Maths', null), ('Hindi', 17)]) {'id': 'u$s', 'exam': 'Unit Test 1', 'subject': s, 'marks': m, 'max_marks': 20},
          for (final (s, m) in [('Science', 88), ('Maths', 74), ('English', 91)]) {'id': 'h$s', 'exam': 'Half Yearly', 'subject': s, 'marks': m, 'max_marks': 100, 'grade': m > 85 ? 'A1' : 'B1', 'remarks': s == 'Maths' ? 'Practise fractions' : null, 'updated_at': '2026-12-12T10:00:00Z'},
        ];
    final now = DateTime.now();
    String ago(int d) => now.subtract(Duration(days: d)).toIso8601String();
    // Times are school time (India): 8:05 is 02:35 UTC.
    String ist(String day, String hm) => DateTime.parse('${day}T$hm:00+05:30').toUtc().toIso8601String();
    final today = localDay();
    api.checkinToday = (_) async => {'enabled': true, 'radius': 100, 'late_after': '08:15:00', 'in_at': ist(today, '08:05'), 'out_at': null};
    api.checkinSettings = (_) async => {'checkin_enabled': true, 'checkin_radius_m': 100, 'checkin_late_after': '08:15:00', 'lat': 30.3, 'lng': 76.9};
    api.checkinRegister = (_, from, to) async {
      final staff = [('priya@x', 'Priya Sharma', 'Class teacher, 4 A'), ('rohit@x', 'Rohit Kumar', 'Maths'), ('neha@x', 'Neha Arora', 'Accountant'), ('anil@x', 'Anil Yadav', 'Sports'), ('meena@x', 'Meena Joshi', 'Hindi')];
      final times = [('08:05', '14:40'), ('08:27', null), ('07:58', '14:10'), (null, null), ('08:11', null)];
      final days = from == to ? [from] : [for (var d = 1; d <= 18; d++) if (DateTime.parse('${from.substring(0, 8)}${d.toString().padLeft(2, '0')}').weekday != 7) '${from.substring(0, 8)}${d.toString().padLeft(2, '0')}'];
      return [
        for (final (i, (email, name, desig)) in staff.indexed)
          if (times[i].$1 == null && from == to)
            {'email': email, 'name': name, 'designation': desig, 'role': 'teacher', 'day': null}
          else
            for (final (j, day) in days.indexed)
              if (from == to || (i + j) % 7 != 3)
                {
                  'email': email, 'name': name, 'designation': desig, 'role': 'teacher', 'day': day,
                  'in_at': ist(day, from == to ? (times[i].$1 ?? '08:00') : ((i + j) % 5 == 0 ? '08:2$i' : '08:0$i')),
                  'out_at': from == to ? (times[i].$2 == null ? null : ist(day, times[i].$2!)) : ist(day, '14:3$i'),
                },
      ];
    };
    String dayPlus(int n) => localDay(DateTime.now().add(Duration(days: n)));
    homeapi.homeAdmissions = (_) async => [
      {'id': 1, 'stage': 'enquiry', 'name': 'Meher Kaur', 'follow_up': today, 'parent_phone': '9800000000'},
      {'id': 2, 'stage': 'registered', 'name': 'Kabir Singh', 'follow_up': '2026-01-02', 'parent_phone': '9800000001'},
    ];
    homeapi.homeSeats = (_) async => [
      {'code': '4', 'seats': 30},
      {'code': '5', 'seats': 4},
    ];
    homeapi.homeAbsences = (_, _) async => [for (final s in ['st0', 'st0', 'st0', 'st1', 'st1', 'st1', 'st1']) {'student_id': s}];
    homeapi.homeShare = (_, _, _) async => (marked: 600, away: 48);
    homeapi.homeClassFees = (_) async => [
      {'class': '4', 'billed': 100, 'collected': 82},
      {'class': '5', 'billed': 100, 'collected': 41},
    ];
    homeapi.homeLatestPayments = (_) async => [
      for (final (i, a) in [4500, 1200, 800].indexed) {'id': i, 'amount': a, 'student': {'name': 'Student $i'}},
    ];
    homeapi.homeUpcomingDues = (_, _, _) async => [{'student_id': 'st0', 'balance': 4000, 'due_date': dayPlus(3)}, {'student_id': 'st1', 'balance': 9000, 'due_date': dayPlus(12)}];
    homeapi.homeTransportDues = (_, _) async => [{'student_id': 'st0', 'balance': 1200, 'due_date': dayPlus(-5)}, {'student_id': 'st1', 'balance': 1200, 'due_date': dayPlus(9)}];
    homeapi.homeConcessions = (_) async => [{'student_id': 'st0', 'concession': 5000, 'head': {'name': 'Tuition fee'}}, {'student_id': 'st1', 'concession': 1500, 'head': {'name': 'Transport'}}];
    homeapi.homeCancelled = (_, _) async => [{'amount': 4500, 'cancel_reason': 'Entered twice', 'student': {'name': 'Asha Rao'}}];
    homeapi.homeSchools = () async => [
      {'name': 'Demo Public School', 'students': 620, 'marked': 600, 'present': 552, 'billed': 100, 'collected': 71},
      {'name': 'Demo Junior School', 'students': 210, 'marked': 0, 'present': 0, 'billed': 100, 'collected': 38},
    ];
    homeapi.homeSyllabus = (_) async => [{'class': '4', 'section': 'A', 'subject': 'Maths', 'units': 10, 'done': 3}, {'class': '4', 'section': 'A', 'subject': 'Hindi', 'units': 8, 'done': 6}];
    homeapi.homeChildBus = (_) async => {'uses_bus': true, 'route': 'Route 1', 'stop': 'Model Town', 'pickup_at': '07:25:00', 'drop_at': '14:40:00', 'bus': 'PB 11 AB 1234'};
    homeapi.homeFleet = (_) async => ([{'id': 'b1', 'seats': 30, 'insurance_until': dayPlus(9)}], [{'name': 'Route 1', 'bus_id': 'b1'}, {'name': 'Route 2', 'bus_id': null}]);
    homeapi.homeCertificates = (_, _) async => [{'student_id': 'st0', 'kind': 'bonafide', 'issued_on': dayPlus(-1)}, {'student_id': 'st1', 'kind': 'slc', 'issued_on': dayPlus(-4), 'cancelled_at': 'x'}];
    homeapi.listAwards = ({schoolId, studentId, since}) async => [
      {'id': 'a1', 'student_id': 'st0', 'title': 'Gold in the district relay', 'category': 'sports', 'won_on': dayPlus(-2)},
      {'id': 'a2', 'student_id': 'st1', 'title': 'Maths olympiad, 3rd', 'category': 'academic', 'won_on': dayPlus(-12)},
    ];
    homeapi.listHandIns = (ids) async => [for (final id in ids) for (final (i, s) in ['st0', 'st1', 'st2'].indexed) {'homework_id': id, 'student_id': s, 'late': i == 2}];
    homeapi.setHandIn = (_, _, _, _) async {};
    homeapi.setSyllabusDone = (_, done) async => done ? dayPlus(0) : null;
    final early = DateTime.now().subtract(const Duration(hours: 1)).toIso8601String();
    homeapi.listVisitors = (_, _) async => [
      {'id': 'v1', 'name': 'Mr. Sethi', 'purpose': 'Meet a teacher', 'meeting': 'Ms. Kaur', 'phone': '9800000000', 'in_at': early},
      {'id': 'v2', 'name': 'Courier', 'purpose': 'Delivery', 'in_at': early, 'out_at': early},
    ];
    homeapi.homeRequests = (_) async => [
      {'id': 1, 'kind': 'leave', 'subject': 'Leave for a wedding', 'status': 'open'},
      {'id': 2, 'kind': 'certificate', 'subject': 'Bonafide certificate', 'status': 'approved'},
    ];
    homeapi.homeFamilyDues = (ids) async => [for (final id in ids) {'student_id': id, 'balance': 2500, 'due_date': '2026-01-01'}];
    api.listCalendar = (_) async => [
          {'id': 'c1', 'title': 'Parent-teacher meeting', 'kind': 'meeting', 'starts_on': dayPlus(1), 'ends_on': null, 'note': '', 'for_parents': true},
          {'id': 'c2', 'title': 'Half Yearly exams', 'kind': 'exam', 'starts_on': dayPlus(3), 'ends_on': dayPlus(9), 'note': '', 'for_parents': true},
          {'id': 'c3', 'title': 'Staff training', 'kind': 'other', 'starts_on': dayPlus(4), 'ends_on': null, 'note': 'In the library after school.', 'for_parents': false},
          {'id': 'c4', 'title': 'Winter break', 'kind': 'holiday', 'starts_on': dayPlus(12), 'ends_on': dayPlus(22), 'note': 'School reopens on 2 January.', 'for_parents': true},
        ];
    api.listDatesheet = (_, _) async => [
          for (final (i, sub) in ['Maths', 'English', 'Science', 'Hindi'].indexed)
            {'id': 'd$i', 'class': '4', 'section': i == 3 ? null : 'A', 'exam_name': 'Half Yearly', 'subject': sub, 'exam_date': dayPlus(3 + i * 2), 'start_time': '9:00 am', 'notes': i == 2 ? 'Bring a geometry box' : null, 'created_by': i == 3 ? 'office@example.com' : 'priya@example.com'},
        ];
    api.listTimetable = (_, _) async => [
          for (final d in [1, 2, 3, 4, 5, 6])
            for (final (i, sub) in ['Maths', 'English', 'EVS', 'Hindi', 'Computer', 'Art'].indexed)
              if (!(d == 6 && i > 3)) {'class': '4', 'section': 'A', 'day_of_week': d, 'period_no': i + 1, 'subject': sub, 'teacher_email': i.isEven ? 'priya@example.com' : 'rohit@example.com'},
        ];
    api.listSyllabus = (_, _) async => [
          {'id': 'y1', 'class': '4', 'section': 'A', 'subject': 'Maths', 'unit': 'Unit 1', 'chapter': 'Fractions', 'body': 'Like fractions, Unlike fractions, Adding fractions', 'author_name': 'Priya Sharma', 'created_by': 'priya@example.com', 'created_at': '2026-11-01T10:00:00Z'},
          {'id': 'y2', 'class': '4', 'section': 'A', 'subject': 'Maths', 'unit': 'Unit 2', 'chapter': 'Decimals', 'body': 'Tenths, Hundredths, Money', 'author_name': 'Priya Sharma', 'created_by': 'priya@example.com', 'created_at': '2026-11-08T10:00:00Z'},
          {'id': 'y3', 'class': '4', 'section': null, 'subject': 'EVS', 'unit': 'Unit 1', 'chapter': 'Our Environment', 'body': 'Air, Water, Soil, Plants around us', 'author_name': 'Rohit Kumar', 'created_by': 'rohit@example.com', 'created_at': '2026-11-03T10:00:00Z'},
        ];
    api.listNotices = (_) async => [
          Notice({'id': 'n1', 'title': 'Staff meeting after school on Monday', 'body': 'Please bring your class registers and the term plans.', 'for_parents': false, 'pinned': true, 'created_by': 'priya@example.com', 'author_name': 'Priya Sharma', 'created_at': ago(1), 'event_on': '2026-12-21'}),
          Notice({'id': 'n2', 'title': 'Winter break', 'body': 'Dear parents, the school will stay closed for winter break.\n\nPlease note:\n- Classes resume on 2 January\n- Homework is on the app', 'for_parents': true, 'pinned': false, 'created_by': 'owner@example.com', 'author_name': 'Principal', 'created_at': ago(0), 'letterhead': true, 'signed_by': 'Principal'}),
          Notice({'id': 'n3', 'title': 'Isha wins gold at the district chess meet', 'body': 'Isha Rani of Grade 4 won gold at the district chess championship in Ambala. Well done, Isha!', 'for_parents': true, 'pinned': false, 'created_by': 'owner@example.com', 'author_name': 'Rohit Kumar', 'created_at': ago(3), 'category': 'sports', 'image_path': 's1/a.jpg'}),
          Notice({'id': 'n4', 'title': 'Annual sports day', 'body': 'Our annual sports day is on Friday. Students should come in their house T-shirts and white shoes. Parents are welcome from 9 am; races start at 9:30 and prizes are given at noon. Water and snacks will be at the stalls near the main gate. Please send a cap and a water bottle with your child.', 'for_parents': true, 'pinned': false, 'created_by': 'priya@example.com', 'author_name': 'Priya Sharma', 'created_at': ago(5), 'event_on': '2026-12-26'}),
        ];
    api.noticeImageUrls = (_) async => {};
    String at(int daysAgo, [int h = 10]) => DateTime(now.year, now.month, now.day - daysAgo, h).toUtc().toIso8601String();
    api.listHomework = (_, _) async => [
          {'id': 'h1', 'class': '4', 'section': 'A', 'subject': 'Maths', 'body': 'Page 24, questions 1 to 10. Show your working.', 'due_date': localDayPlus(1), 'created_by': 'priya@example.com', 'author_name': 'Priya Sharma', 'created_at': at(0), 'students': []},
          {'id': 'h2', 'class': '4', 'section': 'A', 'subject': 'English', 'body': 'Learn the spellings from lesson 6.', 'due_date': localDayPlus(2), 'created_by': 'priya@example.com', 'author_name': 'Priya Sharma', 'created_at': at(0, 9), 'students': [{'student_id': 'st2'}, {'student_id': 'st3'}]},
          {'id': 'h3', 'class': '4', 'section': null, 'subject': 'EVS', 'body': 'Bring three kinds of leaves for the project.', 'due_date': null, 'created_by': 'rohit@example.com', 'author_name': 'Rohit Kumar', 'created_at': at(1), 'students': []},
        ];
    api.staffInbox = (_) async => [
          {'student_id': 'st3', 'last_at': at(0, 9), 'last_body': 'Isha has a fever today, she will not come to school.', 'unread': 2, 'open_requests': 1},
          {'student_id': 'st1', 'last_at': at(0, 8), 'last_body': 'Thank you, ma’am.', 'unread': 0, 'open_requests': 0},
          {'student_id': 'st4', 'last_at': at(2), 'last_body': 'Please share the date sheet for the half yearly exams.', 'unread': 1, 'open_requests': 0},
          {'student_id': 'st0', 'last_at': at(6), 'last_body': 'Aarav did very well in the maths test.', 'unread': 0, 'open_requests': 0},
        ];
    api.loadThread = (_) async => [
          {'type': 'message', 'id': 'm1', 'body': 'Good morning ma’am, how is Isha doing in maths?', 'from_parent': true, 'author': '+919876543213', 'author_name': 'Rakesh Rani', 'author_role': 'father', 'created_at': at(1, 18)},
          {'type': 'message', 'id': 'm2', 'body': 'She is doing well. She needs a little more practice with fractions.', 'from_parent': false, 'author': 'priya@example.com', 'author_name': 'Priya Sharma', 'author_role': 'teacher', 'created_at': at(1, 19)},
          {'type': 'message', 'id': 'm3', 'body': 'Isha has a fever today, she will not come to school.', 'from_parent': true, 'author': '+919876543213', 'author_name': 'Rakesh Rani', 'author_role': 'father', 'created_at': at(0, 8)},
          {'type': 'request', 'id': 'r1', 'kind': 'leave', 'status': 'open', 'leave_from': localDayPlus(0), 'leave_to': localDayPlus(1), 'subject': 'Leave for Isha', 'body': 'Fever since last night.', 'created_at': at(0, 9)},
        ];
    final school = {'id': 's1', 'name': 'Demo Public School', 'short_name': 'Demo Public School', 'phone': '0171 2345678', 'upi_id': 'demoschool@icici', 'upi_name': 'Demo Public School'};
    upip.loadUpiClaims = (_) async => [
          {'id': 'u1', 'amount': 4500, 'utr': '512345678901', 'paid_on': localDayPlus(-1), 'status': 'pending', 'created_at': at(1, 10)},
        ];
    upic.loadPendingUpi = (_) async => [
          {'id': 'u1', 'student_id': 'st3', 'amount': 4500, 'utr': '512345678901', 'paid_on': localDayPlus(-1), 'created_at': at(1, 10), 'student': {'name': 'Isha Rani'}},
          {'id': 'u2', 'student_id': 'st9', 'amount': 2200, 'utr': '512398765432', 'paid_on': localDayPlus(0), 'created_at': at(0, 9), 'student': {'name': 'Kabir Rani'}},
        ];
    papi.parentFamily = () async => [
          papi.Child(student: Student({'id': 'st3', 'name': 'Isha Rani', 'admission_no': 'A/1203', 'school_id': 's1'}, {'class': '4', 'section': 'A'}, null), school: {...school, 'plan': premiumFamily ? 'premium' : 'free'}, sessionId: 'x', sessionName: '2026-27'),
          papi.Child(student: Student({'id': 'st9', 'name': 'Kabir Rani', 'admission_no': 'A/1290', 'school_id': 's1'}, {'class': 'KG 2'}, null), school: {...school, 'plan': premiumFamily ? 'premium' : 'free'}, sessionId: 'x', sessionName: '2026-27'),
        ];
    papi.parentUnread = () async => [
          {'student_id': 'st3', 'section': 'homework', 'unread': 2, 'seen_at': at(1)},
          {'student_id': 'st3', 'section': 'inbox', 'unread': 1, 'seen_at': at(1)},
          {'student_id': 'st3', 'section': 'notices', 'unread': 1, 'seen_at': at(2)},
          {'student_id': 'st9', 'section': 'fees', 'unread': 1, 'seen_at': at(3)},
        ];
    papi.childHomework = (_) async => [
          {'id': 'h1', 'subject': 'Maths', 'body': 'Page 24, questions 1 to 10. Show your working.', 'due_date': localDayPlus(0), 'author_name': 'Priya Sharma', 'created_at': at(0), 'just_some': false},
          {'id': 'h2', 'subject': 'English', 'body': 'Learn the spellings from lesson 6.', 'due_date': localDayPlus(1), 'author_name': 'Priya Sharma', 'created_at': at(0, 9), 'just_some': true},
          {'id': 'h3', 'subject': 'EVS', 'body': 'Bring three kinds of leaves for the project.', 'due_date': localDayPlus(4), 'author_name': 'Rohit Kumar', 'created_at': at(2), 'just_some': false},
          {'id': 'h4', 'subject': 'Hindi', 'body': 'Write ten sentences about your family.', 'due_date': localDayPlus(-2), 'author_name': 'Rohit Kumar', 'created_at': at(4), 'just_some': false},
        ];
    papi.childDatesheet = (_) async => [
          {'id': 'e1', 'subject': 'Maths', 'exam_name': 'Half Yearly', 'exam_date': localDayPlus(2), 'start_time': '9:00 am', 'created_at': at(0)},
          {'id': 'e2', 'subject': 'English', 'exam_name': 'Half Yearly', 'exam_date': localDayPlus(4), 'start_time': '9:00 am', 'created_at': at(3)},
          {'id': 'e3', 'subject': 'Science', 'exam_name': 'Half Yearly', 'exam_date': localDayPlus(6), 'start_time': '9:00 am', 'notes': 'Bring a geometry box', 'created_at': at(3)},
          {'id': 'e0', 'subject': 'Hindi', 'exam_name': 'Unit Test 2', 'exam_date': localDayPlus(-20), 'created_at': at(30)},
        ];
    papi.childTimetable = (_) async => [
          for (final (d, subs) in [(1, ['Maths', 'English', 'EVS', 'Hindi']), (2, ['English', 'Maths', 'Art', 'Games'])])
            for (final (i, sub) in subs.indexed) {'day_of_week': d, 'period_no': i + 1, 'subject': sub, 'teacher_name': i.isEven ? 'Priya Sharma' : 'Rohit Kumar'},
        ];
    papi.childSyllabus = (_) async => [
          {'subject': 'Maths', 'unit': 'Unit 1', 'chapter': 'Fractions', 'body': 'Like fractions, Unlike fractions, Adding fractions', 'author_name': 'Priya Sharma', 'created_at': at(10)},
          {'subject': 'Maths', 'unit': 'Unit 2', 'chapter': 'Decimals', 'body': 'Tenths, Hundredths, Money', 'author_name': 'Priya Sharma', 'created_at': at(9)},
          {'subject': 'English', 'unit': null, 'chapter': null, 'body': 'Lessons 1 to 6 from the reader, and the grammar workbook up to page 40.', 'author_name': 'Rohit Kumar', 'created_at': at(8)},
        ];
    papi.schoolCalendar = (_) async => [
          {'title': 'Winter break', 'kind': 'holiday', 'starts_on': localDayPlus(5), 'ends_on': localDayPlus(15), 'note': 'School reopens on 2 January.'},
          {'title': 'Parent-teacher meeting', 'kind': 'meeting', 'starts_on': localDayPlus(1), 'note': ''},
          {'title': 'Half Yearly exams', 'kind': 'exam', 'starts_on': localDayPlus(2), 'ends_on': localDayPlus(6), 'note': ''},
          {'title': 'Diwali holidays', 'kind': 'holiday', 'starts_on': localDayPlus(-50), 'ends_on': localDayPlus(-46), 'note': ''},
        ];
    papi.myGuardian = () async => {
          'id': 'g1', 'school_id': 's1', 'ref_no': 'P-0412', 'name': 'Rakesh Rani', 'phone': '+919876543213', 'email': null, 'id_type': 'aadhaar', 'id_last4': '4821', 'address': 'House 13, Model Town, Ambala',
          'children': [
            {'id': 'st3', 'name': 'Isha Rani', 'relation': 'father', 'admission_no': 'A/1203'},
            {'id': 'st9', 'name': 'Kabir Rani', 'relation': 'father', 'admission_no': 'A/1290'},
          ],
        };
    papi.attendanceMonth = (_, _) async => [
          for (var d = 1; d <= 14; d++) {'day': localDayPlus(d - 14), 'status': d == 5 ? 'absent' : (d == 9 ? 'late' : 'present')},
        ];
  });

  testWidgets('search and quick actions (owner)', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('owner'), child: const Shell()), 'qa-pre');
    await t.tap(find.bySemanticsLabel('Quick actions'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/quick-actions.png'));
    await t.tap(find.bySemanticsLabel('Close quick actions'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('search-bar')));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/search.png'));
    await t.enterText(find.byKey(const ValueKey('search-bar')), 'ra');
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/search-results.png'));
  });

  testWidgets('more (owner and teacher)', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('owner'), child: const Shell()), 'more-pre');
    await t.tap(find.bySemanticsLabel(RegExp(r'^More(,|$)')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more.png'));
    await t.tap(find.text('Syllabus'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more-syllabus.png'));
    expect(find.byKey(const ValueKey('search-bar')), findsOneWidget); // the bars stay
    Navigator.of(t.element(find.text('Syllabus').last)).pop();
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp(r'^More(,|$)')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Datesheet'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-bar')), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more-datesheet.png'));
    await t.pumpWidget(const SizedBox());
    final teacher = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: teacher, child: const Shell()), 'more-teacher-pre');
    await t.tap(find.bySemanticsLabel(RegExp(r'^More(,|$)')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more-teacher.png'));
  });

  testWidgets('quick actions (teacher)', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: app, child: const Shell()), 'qa-teacher-pre');
    await t.tap(find.bySemanticsLabel('Quick actions'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/quick-actions-teacher.png'));
  });

  testWidgets('home (owner)', skip: !preview, (t) async {
    final owner = sample('owner')..inboxCount = 2;
    final now = DateTime.now(), md = '${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    for (final i in [1, 4]) {
      owner.students![i].raw['dob'] = '2016-$md';
    }
    await shot(t, AppScope(state: owner, child: const Shell()), 'home');
    // The cards slide over the film first, then the film scrolls away.
    await t.drag(find.text('Collected today'), const Offset(0, -110));
    await t.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-slid.png'));
    await t.drag(find.text('Collected today'), const Offset(0, -150));
    await t.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-scrolled.png'));
    await t.drag(find.text('Collected today'), const Offset(0, -500));
    await t.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-bottom.png'));
    await tapMid(t, find.textContaining('in 7 days').first, tap: false);
    await t.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-fees.png'));
    await tapMid(t, find.text('Customise Home'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-customise.png'));
  });

  testWidgets('Demi: a swipe across Home (owner)', skip: !preview, (t) async {
    askDemi = (_) async => {'say': 'Fees due now are ₹13,000 from 4 students. Opening Fees for you.', 'mood': 'concerned', 'action': {'type': 'go', 'target': 'fees'}};
    await shot(t, AppScope(state: sample('owner', plan: 'premium'), child: const Shell()), 'demi-home');
    await t.fling(find.text('Collected today'), const Offset(300, 0), 1500);
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi.png'));
    await t.tap(find.text('How much fee is due?'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-answer.png'));
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.byType(DemiScreen), findsNothing); // on to Fees
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-went.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Demi: looks in on Home, a tap opens the chat', skip: !preview, (t) async {
    demiQuiet = const Duration(seconds: 20);
    demiPeek = () => const Peek(x: -5, last: 67, stay: 60000, at: 0.4);
    addTearDown(() => demiQuiet = const Duration(hours: 9));
    await shot(t, AppScope(state: sample('owner', plan: 'premium'), child: const Shell()), 'demi-home');
    await t.pump(const Duration(seconds: 20));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await t.pump();
    await t.pump();
    for (final (n, ms) in [(1, 150), (2, 250), (3, 1100)]) {
      await t.pump(Duration(milliseconds: ms));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-peek$n.png'));
    }
    await t.tap(find.bySemanticsLabel('Ask Demi'));
    await t.pumpAndSettle();
    expect(find.byType(DemiScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Demi: a teacher sends no figures, only Premium has Demi', skip: !preview, (t) async {
    Map<String, Object?>? sent;
    askDemi = (b) async {
      sent = b;
      return {'say': 'Two are away in Grade 4 A today, Kabir and Myra. Everyone else is in!', 'mood': 'neutral', 'action': {'type': 'none', 'target': ''}};
    };
    await shot(t, AppScope(state: sample('teacher'), child: const Shell()), 'demi-pre');
    showMore(t.element(find.byType(HomeScreen)), sample('teacher'));
    await t.pumpAndSettle();
    expect(find.text('Ask Demi'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await shot(t, AppScope(state: sample('teacher', plan: 'premium'), child: const Shell()), 'demi-pre');
    showMore(t.element(find.byType(HomeScreen)), sample('teacher', plan: 'premium'));
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-more.png'));
    await t.tap(find.text('Ask Demi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Who’s absent today?'));
    await t.pump(const Duration(milliseconds: 400));
    expect(sent!['facts'], isEmpty);
    expect(sent!.containsKey('student_id'), isFalse);
    expect([for (final p in sent!['pages'] as List) p[0]], isNot(contains('fees')));
    await t.pump(const Duration(seconds: 8));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('notifications: stacked, opened, cleared; tabs swipe (owner)', skip: !preview, (t) async {
    final app = sample('owner')..inboxCount = 2;
    await shot(t, AppScope(state: app, child: const Shell()), 'alerts-stack');
    // Mid-press: nothing may show behind the card.
    final press = await t.startGesture(t.getCenter(find.byType(AlertStrip)));
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/alerts-press.png'));
    await press.cancel();
    await t.pumpAndSettle();
    await t.tap(find.byType(AlertStrip));
    // Mid-way: the pile turns into the list in place, nothing behind it.
    await t.pump(const Duration(milliseconds: 180));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/alerts-opening.png'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/alerts-open.png'));
    await t.longPress(find.textContaining('still to mark'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/alerts-hold.png'));
    await t.tap(find.text('Clear'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/alerts-cleared.png'));
    ClearedAlerts.seen.value = {};
    await t.fling(find.text('Collected today'), const Offset(-300, 0), 1500);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tabs-swiped.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('attendance card: owner, class teacher', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('owner'), child: const Shell()), 'att-pre');
    await tapMid(t, find.byType(AttendanceCard), tap: false);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/att-owner.png'));
    await t.pumpWidget(const SizedBox());
    // Before anyone has marked
    final overview = api.attendanceOverview;
    api.attendanceOverview = (_, _) async => [
          for (final (k, sec, n) in [('4', 'A', 38), ('4', 'B', 36), ('5', 'A', 41), ('6', 'A', 40), ('7', 'A', 39), ('KG 2', '', 30)])
            {'class': k, 'section': sec, 'students': n, 'present': 0, 'late': 0, 'absent': 0, 'on_leave': 0, 'unmarked': n, 'class_teacher': null},
        ];
    await shot(t, AppScope(state: sample('owner'), child: const Shell()), 'att-pre0');
    await tapMid(t, find.byType(AttendanceCard), tap: false);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/att-waiting.png'));
    api.attendanceOverview = overview;
    await t.pumpWidget(const SizedBox());
    final was = api.loadAttendance;
    api.loadAttendance = (_, _) async => [
          {'student_id': 'st0', 'status': 'present'},
          {'student_id': 'st1', 'status': 'present'},
          {'student_id': 'st2', 'status': 'absent'},
          {'student_id': 'st3', 'status': 'late'},
        ];
    final teacher = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: teacher, child: const Shell()), 'att-pre2');
    await tapMid(t, find.byType(AttendanceCard), tap: false);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/att-teacher.png'));
    api.loadAttendance = was;
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('home (class teacher)', skip: !preview, (t) async {
    final app = sample('teacher')
      ..classTeacherOf = [{'class': '4', 'section': 'A'}]
      ..inboxCount = 1;
    await shot(t, AppScope(state: app, child: const Shell()), 'home-teacher');
    await t.scrollUntilVisible(find.text('Notices'), 300, scrollable: find.descendant(of: find.byType(RefreshIndicator).first, matching: find.byType(Scrollable)).first);
    await t.drag(find.byType(RefreshIndicator).first, const Offset(0, -260));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-teacher-bottom.png'));
  });

  testWidgets('students', skip: !preview, (t) async {
    final app = sample('owner');
    await t.pumpWidget(const SizedBox());
    await shot(t, AppScope(state: app, child: const Shell()), 'students-pre');
    await t.tap(find.bySemanticsLabel('Students'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/students.png'));
    await t.tap(find.text('Grade 4 · A'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/students-grade.png'));
    await t.tap(find.textContaining('Fees due ').first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/students-scrolled.png'));
  });

  testWidgets('profile', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, StudentProfile(student: app.students![3], app: app), 'profile');
  });

  testWidgets('account', skip: !preview, (t) async {
    final app = sample('teacher');
    await shot(t, AppScope(state: app, child: const Shell()), 'account-pre');
    await t.tap(find.byTooltip('Account'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/account.png'));
  });

  testWidgets('switch account, my profile, classes', skip: !preview, (t) async {
    SharedPreferences.setMockInitialValues({
      'godview.accounts': '[{"id":"p","name":"98765 43210","sub":"Parent","parent":true,"session":"x"},{"id":"o","name":"Asha Verma","sub":"asha@example.com","parent":false}]',
    });
    final app = sample('teacher');
    app.grades = {for (final (i, c) in ['4', '5', '6'].indexed) c: Grade(c, 'Grade $c', i, i == 2 ? ['A'] : ['A', 'B'])};
    profile.loadMyProfile = (_, _, _) async => profile.MyStaffProfile(
      member: {'full_name': 'Priya Sharma', 'designation': 'Teacher', 'phone': '98765 00000'},
      staff: {'id': 's', 'ref_no': 'TCH-004', 'subjects': 'Maths, EVS', 'joining_date': '2020-04-01'},
      classes: [{'class': '4', 'section': 'A', 'is_class_teacher': true}, {'class': '5', 'section': 'B', 'is_class_teacher': false}],
      request: {'status': 'pending', 'classes': [{'class': '4', 'section': 'A', 'in_charge': true}, {'class': '6', 'section': ''}]},
    );
    await shot(t, AppScope(state: app, child: const AccountScreen()), 'accounts');
    await t.tap(find.text('My profile'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/my-profile.png'));
    await t.tap(find.text('Edit request'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/my-classes.png'));
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/my-profile-edit.png'));
  });

  testWidgets('welcome with saved accounts', skip: !preview, (t) async {
    SharedPreferences.setMockInitialValues({'godview.accounts': '[{"id":"o","name":"Asha Verma","sub":"asha@example.com","parent":false,"session":"x"},{"id":"p","name":"98765 43210","sub":"Parent","parent":true}]'});
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: Welcome(onSignIn: () {}, error: '')));
    var at = 0;
    for (final ms in [0, 350, 700, 1400]) {
      await t.pump(Duration(milliseconds: ms - at));
      at = ms;
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/saved-welcome-${ms.toString().padLeft(4, '0')}.png'));
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('waiting for approval: documents and details', skip: !preview, (t) async {
    await shot(t, StaffSignup(user: sample('teacher').user, api: _WaitingApi(), onSignOut: () {}, onRefresh: () {}), 'kyc');
    await t.tap(find.text('Add your details'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/kyc-details.png'));
  });

  testWidgets('waiting for approval: classes first', skip: !preview, (t) async {
    await shot(t, StaffSignup(user: sample('teacher').user, api: _WaitingApi(classes: true), onSignOut: () {}, onRefresh: () {}), 'kyc-classes-pre');
    await t.tap(find.text('A').first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/kyc-classes.png'));
  });

  testWidgets('waiting for approval: only the school and their badge', skip: !preview, (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final api = _WaitingApi(done: true);
    await shot(t, StaffSignup(user: sample('teacher').user, api: api, onSignOut: () {}, onRefresh: () {}), 'waiting');
    api.status = 'approved';
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/waiting-day.png'));
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('app colour (owner)', skip: !preview, (t) async {
    api.setThemeColor = (_, _) async {};
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'colour-pre');
    await t.tap(find.byTooltip('Account'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Onyx'), 200, scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
    await tapMid(t, find.text('Berry'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/colour-picker.png'));
    for (final k in ['berry', 'emerald', 'onyx']) {
      final school = sample('owner');
      school.school.raw['theme_color'] = k;
      useAccent(k);
      await t.pumpWidget(const SizedBox());
      await shot(t, AppScope(state: school, child: const Shell()), 'colour-$k');
      await t.tap(find.bySemanticsLabel(RegExp(r'^Fees(,|$)')));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/colour-$k-fees.png'));
    }
    useAccent(null);
  });

  testWidgets('app colour (teacher): their own, on this phone', skip: !preview, (t) async {
    var saved = false;
    api.setThemeColor = (_, _) async => saved = true;
    final app = sample('teacher');
    await shot(t, AppScope(state: app, child: const Shell()), 'colour-t-pre');
    await t.tap(find.byTooltip('Account'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Onyx'), 200, scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
    await tapMid(t, find.text('Ocean'));
    await t.pumpAndSettle();
    expect(saved, isFalse);
    expect(accent.value.key, 'ocean');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/colour-teacher.png'));
    await tapMid(t, find.text('Iris'));
    await t.pumpAndSettle();
    expect(accent.value.key, 'iris');
    useMyAccent(null);
  });

  testWidgets('attendance register (class teacher)', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: app, child: const Shell()), 'attendance-pre');
    await openVia(t, 'Attendance');
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp('Kabir Singh: Absent')));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/attendance-register.png'));
  });

  testWidgets('attendance overview (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'overview-pre');
    await openVia(t, 'Attendance');
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/attendance-overview.png'));
  });

  testWidgets('fees tab (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'fees-pre');
    await t.tap(find.bySemanticsLabel(RegExp(r'^Fees(,|$)')));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/fees.png'));
    await t.tap(find.text('Classes'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/fees-classes.png'));
    await tapMid(t, find.text('Today 2'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/fees-today.png'));
  });

  testWidgets('student fees and collect', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, StudentFees(student: app.students![3], app: app), 'student-fees');
    await t.tap(find.text('Collect fee'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/collect.png'));
  });

  testWidgets('results: entering marks (teacher)', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: app, child: const Shell()), 'results-pre');
    await openVia(t, 'Results');
    await t.pumpAndSettle();
    await t.tap(find.text('Results'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/results-entry.png'));
    await t.ensureVisible(find.text('Unit Test 1 · Maths').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Unit Test 1 · Maths').last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/marks.png'));
  });

  testWidgets('results review (academic head)', skip: !preview, (t) async {
    final app = sample('academic_head');
    await shot(t, AppScope(state: app, child: const Shell()), 'review-pre');
    await openVia(t, 'Results');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Grade 4 · A · Maths'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/results-review.png'));
  });

  testWidgets('a student\'s results', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, StudentResults(app: app, student: app.students![3]), 'student-results');
  });

  testWidgets('notices (owner) and posting', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'notices-pre');
    await openVia(t, 'Notices');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/notices.png'));
    await t.tap(find.text('Post'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/compose.png'));
  });

  testWidgets('letter', skip: !preview, (t) async {
    final app = sample('owner');
    final n = (await api.listNotices('s1'))[1];
    await shot(t, LetterScreen(school: app.school.raw, notice: n), 'letter');
  });

  testWidgets('homework (teacher) and giving it', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: app, child: const Shell()), 'homework-pre');
    await openVia(t, 'Homework');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/homework.png'));
    await t.tap(find.text('Give homework'));
    await t.pumpAndSettle();
    await t.tap(find.text('Only for some students?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Myra Bansal'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/give-homework.png'));
  });

  testWidgets('messages (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'messages-pre');
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.bySemanticsLabel(RegExp('^Messages')));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/messages.png'));
    await t.tap(find.text('Isha Rani'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/chat.png'));
    await t.pumpWidget(const SizedBox()); // stops the conversation's refresh timer
  });

  testWidgets('message parents (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, BulkMessage(app: app), 'bulk');
  });

  ParentScope parentApp() => ParentScope(state: ParentState(phone: '+919876543213'), child: const ParentShell());

  testWidgets('Demi: a parent asks about their child', skip: !preview, (t) async {
    premiumFamily = true;
    addTearDown(() => premiumFamily = false);
    Map<String, Object?>? sent;
    askDemi = (b) async {
      sent = b;
      return {'say': 'There’s Maths for today: page 24, questions 1 to 10.', 'mood': 'neutral', 'action': {'type': 'go', 'target': 'homework'}, 'student_id': 'st9'};
    };
    await shot(t, parentApp(), 'demi-parent-home');
    await t.tap(find.byTooltip('Account'));
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-parent-account.png'));
    await t.tap(find.text('Ask Demi'));
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-parent.png'));
    await t.tap(find.text('What’s the homework?'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-parent-answer.png'));
    expect(sent!['student_id'], 'st3');
    expect(sent!['facts'], isEmpty);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.byType(DemiScreen), findsNothing);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/demi-parent-went.png')); // the child it was about
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('UPI: parent pays, staff confirm', skip: !preview, (t) async {
    await shot(t, parentApp(), 'upi-pre');
    await t.tap(find.bySemanticsLabel(RegExp(r'^Fees(,|$)')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/upi-parent.png'));
    await t.tap(find.textContaining('by UPI').last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/upi-sheet.png'));
    await t.tap(find.text('I’ve paid'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/upi-utr.png'));
    await t.enterText(find.byType(TextField).first, '1500');
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/upi-part.png'));
    await t.pumpWidget(const SizedBox());
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const Shell()), 'upi-pre2');
    await t.tap(find.bySemanticsLabel(RegExp(r'^Fees(,|$)')));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/upi-staff.png'));
  });

  testWidgets('account: UPI setting (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    await shot(t, AppScope(state: app, child: const AccountScreen()), 'account-upi');
    await t.tap(find.text('Set up UPI'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/account-upi-sheet.png'));
  });

  testWidgets('app access (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    app.school.raw['join_code'] = 'DEMO-7K2P-9XQ4';
    access.loadAccess = (_, _) async => access.AccessData(
      members: [
        {'email': 'priya@example.com', 'full_name': 'Priya Sharma', 'role': 'owner'},
        {'email': 'asha@example.com', 'full_name': 'Asha Verma', 'role': 'teacher'},
        {'email': 'new.teacher@example.com', 'role': 'teacher'},
        {'email': 'ravi@example.com', 'full_name': 'Ravi Kumar', 'role': 'accountant', 'designation': 'Senior accountant'},
      ],
      classes: [
        {'id': 't1', 'email': 'asha@example.com', 'class': '4', 'section': 'A', 'is_class_teacher': true},
        {'id': 't2', 'email': 'asha@example.com', 'class': '5', 'section': null},
      ],
      requests: [
        {'id': 'r1', 'name': 'Neha Gill', 'email': 'neha@example.com', 'designation': 'Front desk executive', 'phone': '9800000000', 'message': 'Joining from Monday', 'id_proof_path': 'x', 'education_cert_path': 'y'},
      ],
      classRequests: [
        {'id': 'c1', 'email': 'asha@example.com', 'subjects': 'Maths', 'classes': [{'class': '4', 'section': 'A', 'in_charge': true}, {'class': '5', 'section': null}]},
      ],
      exceptions: {'ravi@example.com': {'transport': 2}},
    );
    const tall = Size(390, 1300);
    await shot(t, StaffAccessScreen(app: app), 'access', size: tall);
    await t.tap(find.text('Ravi Kumar'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/access-person.png'));
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Asha Verma').last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/access-teacher.png'));
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Roles'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/access-roles.png'));
    await t.tap(find.byIcon(Icons.person_add_alt_1_rounded));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/access-add.png'));
  });

  testWidgets('parent: sign in', skip: !preview, (t) async {
    await shot(t, const ParentSignIn(), 'parent-signin');
  });

  testWidgets('two-step login: code', skip: !preview, (t) async {
    await shot(t, TwoStep(mode: 'code', onDone: () {}, onSignOut: () {}), 'two-step');
  });

  testWidgets('two-step login: setup', skip: !preview, (t) async {
    await shot(t, TwoStep(mode: 'setup', onDone: () {}, onSignOut: () {}, sample: 'otpauth://totp/Godview:owner@example.com?secret=ABCDEFGHIJKLMNOPQRSTUVWXYZ234567&issuer=Godview'), 'two-step-setup');
  });

  // Every card, on one very tall phone.
  for (final role in ['owner', 'admin', 'accountant', 'principal', 'academic_head', 'receptionist', 'teacher', 'parent']) {
    testWidgets('all cards: $role', skip: !preview, (t) async {
      final app = role == 'parent' ? null : (sample(role)..inboxCount = 1);
      if (role == 'teacher') app!.classTeacherOf = [{'class': '4', 'section': 'A'}];
      await shot(t, app == null ? parentApp() : AppScope(state: app, child: const Shell()), 'cards-$role', size: const Size(390, 3000));
      await t.pumpWidget(const SizedBox());
    });
  }

  // Home's cards with nothing to show, and screens with nothing on them yet.
  testWidgets('empty cards and screens', skip: !preview, (t) async {
    const none = [
      Fact.none('No birthdays in the next 7 days'), Fact.none('No payments today'), Fact.none('No admission enquiries yet'), Fact.none('No callbacks due', [], DoneArt()),
      Fact.none('All marks are in', [], DoneArt()), Fact.none('No homework due tomorrow'), Fact.none('No buses added yet'), Fact.none('No visitors today'),
      Fact.none('No holidays coming up'), Fact.none('No one absent today', [], DoneArt()), Fact.none('No awards yet'), Fact.none('No periods today'),
    ];
    await shot(t, Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [
      for (final (i, f) in none.indexed) CardName(const ['birthdays', 'payments', 'funnel', 'followups', 'marks', 'hw', 'fleet', 'visitors', 'holiday', 'absent-today', 'awards', 'periods'][i], const ['Birthdays', 'Payments today', 'Admissions', 'Callbacks', 'Results pending', 'Homework due tomorrow', 'Transport health', 'Visitors', 'Next holiday', 'Absent today', 'Awards', 'Today’s periods'][i], child: FactCard(f, onTap: () {})),
      const Row(children: [Expanded(child: SmallCard(child: CardName('notices', 'Notices', child: FactCard(Fact.none('No notices yet'))))), SizedBox(width: 12), Expanded(child: SmallCard(child: CardName('approvals', 'Pending approvals', child: FactCard(Fact.none('No approvals waiting', [], DoneArt())))))]),
      const Row(children: [Expanded(child: SmallCard(child: CardName('birthdays', 'Birthdays', child: FactCard(Fact.none('No birthdays in the next 7 days'))))), SizedBox(width: 12), Expanded(child: SmallCard(child: CardName('seats', 'Seats open', child: FactCard(Fact.none('Class seats aren’t set yet')))))]),
    ])), 'empty-cards', size: const Size(390, 1840));
    for (final (i, words) in const ['No conversations yet. Parents and staff write to each other here.', 'No homework yet. Homework from the teachers shows up here as soon as it’s given.', 'Import your students first; results are kept per session.'].indexed) {
      await shot(t, Scaffold(appBar: AppBar(title: const Text('Messages')), body: ListView(children: [EmptyNote(words)])), 'empty-screen-$i');
    }
  });

  // Birthdays today, next and none; check-in off for an owner; half width.
  testWidgets('birthday and check-in cards', skip: !preview, (t) async {
    final now = DateTime.now();
    AppState born(List<int> days) {
      final app = sample('owner');
      for (final (i, s) in app.students!.indexed) {
        s.raw['dob'] = i < days.length ? '2016-${localDay(DateTime(now.year, now.month, now.day + days[i])).substring(5)}' : null;
      }
      return app;
    }

    final was = api.checkinSettings;
    api.checkinSettings = (_) async => {'checkin_enabled': false, 'checkin_radius_m': 100, 'lat': null, 'lng': null};
    final today = born([0, 1, 1, 3, 4, 5]), staff = StaffTodayTile(app: born([]));
    await shot(
      t,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            CardName('birthdays', 'Birthdays', child: BirthdaysTile(app: today)),
            CardName('birthdays', 'Birthdays', child: BirthdaysTile(app: born([0, 0, 0, 0, 2]))),
            CardName('birthdays', 'Birthdays', child: BirthdaysTile(app: born([2, 4]))),
            CardName('birthdays', 'Birthdays', child: BirthdaysTile(app: born([]))),
            CardName('staff', 'Staff today', child: staff),
            SmallCard(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: CardName('birthdays', 'Birthdays', child: BirthdaysTile(app: today))), const SizedBox(width: 12), Expanded(child: CardName('staff', 'Staff today', child: StaffTodayTile(app: today)))])),
          ]),
        ),
      ),
      'birthday-cards',
      size: const Size(390, 1100),
    );
    await t.tap(find.text('Turn on').first);
    await t.pumpAndSettle();
    expect(find.text('Check-in settings'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    api.checkinSettings = was;
  });

  testWidgets('parent: home, fees, homework, messages', skip: !preview, (t) async {
    await shot(t, parentApp(), 'parent-home');
    await t.tap(find.bySemanticsLabel(RegExp(r'^Fees(,|$)')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-fees.png'));
    // Every answer the school can give to a payment sent in
    final claims = upip.loadUpiClaims;
    final now = DateTime.now().toIso8601String();
    upip.loadUpiClaims = (_) async => [
      {'id': 'u1', 'amount': 1500, 'paid_on': localDayPlus(0), 'status': 'pending', 'created_at': now},
      {'id': 'u2', 'amount': 1000, 'paid_on': localDayPlus(-1), 'status': 'pending', 'created_at': now},
      {'id': 'u3', 'amount': 2200, 'paid_on': localDayPlus(-3), 'status': 'rejected', 'reason': 'This UTR isn’t in our bank statement', 'created_at': now},
      {'id': 'u4', 'amount': 3000, 'paid_on': localDayPlus(-4), 'status': 'confirmed', 'decided_at': now, 'created_at': now},
    ];
    await t.fling(find.text('To pay now'), const Offset(0, 400), 1000); // pull to refresh
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(390, 1500) * 3;
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-fees-upi.png'));
    t.view.physicalSize = const Size(390, 844) * 3;
    await t.pumpAndSettle();
    upip.loadUpiClaims = claims;
    await t.tap(find.bySemanticsLabel(RegExp(r'^Homework(,|$)')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-homework.png'));
    await t.tap(find.bySemanticsLabel(RegExp(r'^Messages')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-chat.png'));
    await t.tap(find.widgetWithText(ActionChip, 'Leave'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-leave.png'));
    await t.pumpWidget(const SizedBox()); // stops the refresh timers
  });

  testWidgets('attendance card: parent', skip: !preview, (t) async {
    await shot(t, parentApp(), 'att-pre3');
    await tapMid(t, find.byType(AttendanceCard), tap: false);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/att-parent.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('parent: set password', skip: !preview, (t) async {
    await shot(t, SetPassword(required: true, onDone: () {}), 'parent-password');
    await shot(t, SetPassword(onDone: () {}), 'parent-password-change');
  });

  testWidgets('access: no internet, not approved, no child', skip: !preview, (t) async {
    Widget signUp(SignupApi api) => StaffSignup(user: sample('teacher').user, api: api, onSignOut: () {}, onRefresh: () {});
    await shot(t, signUp(_OfflineApi()), 'access-offline');
    await t.pumpWidget(const SizedBox.shrink());
    await shot(t, signUp(_WaitingApi()..status = 'declined'), 'access-declined');
    await shot(t, FamilyAccess(phone: '+919876543210', error: 'Couldn’t load your children’s details. Please try again.', loading: false, onRetry: () {}, onSwitch: () {}, onLeave: () {}), 'access-failed');
    await shot(t, MediaQuery(data: const MediaQueryData(size: Size(390, 844), disableAnimations: true), child: CheckingAccess(name: 'Priya Sharma', email: 'priya@example.org', onSwitch: () {}, onSignOut: () {})), 'checking');
    final old = papi.parentFamily;
    papi.parentFamily = () async => [];
    await shot(t, parentApp(), 'access-nochild');
    papi.parentFamily = old;
    await shot(t, const ParentSignIn(), 'parent-signin-small', size: const Size(320, 568));
  });

  testWidgets('parent: results, syllabus, datesheet, calendar, receipt, profile', skip: !preview, (t) async {
    await shot(t, parentApp(), 'parent-home2');
    await t.tap(find.bySemanticsLabel(RegExp(r'^Results(,|$)')).last);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-results.png'));
    await t.tap(find.bySemanticsLabel(RegExp(r'^Homework(,|$)')).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Syllabus'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-syllabus.png'));
    await t.tap(find.bySemanticsLabel(RegExp(r'^Fees(,|$)')).last);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.textContaining('R-000320'), 300, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await t.pumpAndSettle();
    await t.tap(find.text('Receipt').first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-receipt.png'));
    t.state<NavigatorState>(find.byType(Navigator).last).pop();
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp(r'^Home(,|$)')).last);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byType(AgendaCard), 300, scrollable: find.descendant(of: find.byType(RefreshIndicator).first, matching: find.byType(Scrollable)).first);
    openCalendar(t.element(find.byType(AgendaCard)), ParentScope.of(t.element(find.byType(AgendaCard))));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-calendar.png'));
    t.state<NavigatorState>(find.byType(Navigator).last).pop();
    await t.pumpAndSettle();
    t.state<ScrollableState>(find.descendant(of: find.byType(RefreshIndicator).first, matching: find.byType(Scrollable)).first).position.jumpTo(0);
    await t.pumpAndSettle();
    await t.drag(find.byType(RefreshIndicator).first, const Offset(0, 300));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Account'));
    await t.pumpAndSettle();
    await t.tap(find.text('My profile'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-profile.png'));
    await t.scrollUntilVisible(find.text('Delete my account'), 300, scrollable: find.byType(Scrollable).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Orchid'));
    await t.pumpAndSettle();
    expect(accent.value.key, 'orchid');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/parent-colour.png'));
    useMyAccent(null);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('staff check-in and attendance', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('principal'), child: const Shell()), 'checkin-home');
    await openVia(t, 'Staff attendance');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/checkin-today.png'));
    await t.tap(find.text('Month'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rohit Kumar'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/checkin-month.png'));
    await t.pumpWidget(const SizedBox());
    // Before checking in, and after checking out
    final was = api.checkinToday;
    api.checkinToday = (_) async => {'enabled': true, 'radius': 100, 'late_after': '08:15:00', 'in_at': null, 'out_at': null};
    await shot(t, Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [const CheckInCard(key: ValueKey(1), schoolId: 's1'), Builder(builder: (_) => const SizedBox())]))), 'checkin-card-before');
    api.checkinToday = (_) async => {'enabled': true, 'radius': 100, 'late_after': '08:15:00', 'in_at': '2026-12-19T02:35:00Z', 'out_at': '2026-12-19T09:10:00Z'};
    await shot(t, const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: Column(children: [CheckInCard(key: ValueKey(2), schoolId: 's1')]))), 'checkin-card-after');
    api.checkinToday = was;
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('check-in settings (admin)', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('admin'), child: const StaffAttendanceScreen()), 'checkin-admin');
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/checkin-settings.png'));
  });

  testWidgets('planner: calendar, datesheet, timetable (teacher, class teacher of 4 A)', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, AppScope(state: app, child: const Shell()), 'planner-home');
    openPlanner(t.element(find.byType(Shell)), app, 'calendar');
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/planner-calendar.png'));
    openPlanner(t.element(find.byType(PlannerScreen).last), app, 'datesheet');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('4 · A').first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/planner-datesheet.png'));
    await t.tap(find.text('Add exam'));
    await t.pumpAndSettle();
    await t.tap(find.text('Half Yearly'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/planner-add-exam.png'));
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    openPlanner(t.element(find.byType(PlannerScreen).last), app, 'timetable');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('4 · A').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Mon'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/planner-timetable.png'));
    await t.tap(find.text('EVS'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/planner-period.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('planner: calendar editor (owner)', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('owner'), child: const PlannerScreen()), 'planner-calendar-owner');
    await t.tap(find.text('Staff training'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/planner-event.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('AI staff: named on Home, hired, their work', skip: !preview, (t) async {
    final staff = [
      for (final (r, n, p) in const [('receptionist', 'Tara', 2000), ('accountant', 'Arjun', 3000), ('hr', 'Meera', 3000), ('admissions', 'Kavya', 3000), ('academic', 'Ira', 2500), ('transport', 'Dev', 2500), ('sales', 'Riya', 2000), ('office', 'Rohan', 2500)])
        <String, dynamic>{'role': r, 'name': n, 'price': p, 'status': null},
    ];
    final jobs = [
      {'job': 'absent', 'role': 'receptionist', 'kind': 'parents', 'count': 1, 'people': [{'id': 'st4', 'name': 'Vivaan Jain', 'sub': 'Class 5 A'}]},
      {'job': 'fees', 'role': 'accountant', 'kind': 'parents', 'count': 3, 'rupees': 62400, 'people': [for (final (i, n) in const ['Aarav Mehta', 'Diya Gupta', 'Kabir Singh'].indexed) {'id': 'st$i', 'name': n, 'sub': 'Class 4 A', 'rupees': 30000 - i * 9200}]},
      {'job': 'enquiries', 'role': 'admissions', 'kind': 'families', 'count': 1, 'people': [{'id': 'e1', 'name': 'Ela Sharma', 'sub': 'Grade 1', 'phone': '9876543210'}]},
    ];
    (String, List<String>, String?)? ran;
    (String, String, int)? asked;
    final was = (aiEmployeeJobs, runAiJob, hireAi, nameAi, letGoAi, aiHistory, aiBrief);
    addTearDown(() {
      aiEmployeeJobs = was.$1;
      runAiJob = was.$2;
      hireAi = was.$3;
      nameAi = was.$4;
      letGoAi = was.$5;
      aiBrief = was.$7;
      aiHistory = was.$6;
    });
    aiEmployeeJobs = (_) async => {
      'premium': true,
      'staff': staff,
      'jobs': [for (final j in jobs) if (staff.any((s) => s['role'] == j['role'] && s['status'] == 'working')) j],
      'done': [{'job': 'attendance', 'count': 4, 'by': 'Asha Verma', 'at': '2026-12-22T05:00:00Z'}],
    };
    aiBrief = (_, [_]) async => [];
    aiHistory = (_, role) async => {
      'since': DateTime.now().subtract(const Duration(days: 9)).toUtc().toIso8601String(),
      'month': {'done': 6, 'people': 41, 'paid': 184500, 'replied': 0},
      'done': [
        {'id': '1', 'job': 'due', 'count': 9, 'by': 'Asha Verma', 'at': DateTime.now().toUtc().toIso8601String(), 'names': ['Myra Bansal', 'Vihaan Rao', 'Sara Khan'], 'good': 0},
        {'id': '2', 'job': 'fees', 'count': 12, 'by': 'Asha Verma', 'at': DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String(), 'names': ['Aarav Mehta', 'Diya Gupta', 'Kabir Singh'], 'good': 4, 'rupees': 62400},
      ],
    };
    runAiJob = (_, job, ids, body, {whatsapp = false}) async => ran = (job, ids, body);
    nameAi = (_, role, name) async => name;
    hireAi = (_, role, name, price) async {
      asked = (role, name, price);
      staff.firstWhere((s) => s['role'] == role)['status'] = 'asked';
    };
    letGoAi = (_, role) async => staff.firstWhere((s) => s['role'] == role)['status'] = null;
    // Teachers and schools without them: nothing changes
    expect(sample('teacher').hasEmployee, isFalse);
    expect(sample('owner').hasEmployee, isFalse);

    // Named on Home, then on to who there is to hire
    final app = sample('owner', plan: 'premium')..school.raw['ai_name'] = null;
    await shot(t, AppScope(state: app, child: const Shell()), 'ai-name');
    await t.enterText(find.widgetWithText(TextField, 'Tara, Asha, Mira…'), '  Tara ');
    await t.pumpAndSettle();
    await t.tap(find.text('Meet Tara'));
    await t.pumpAndSettle();
    expect(app.employeeName, 'Tara');
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-roles.png'));
    await t.tap(find.text('Receptionist'), warnIfMissed: false);
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-hire.png'));
    await tapMid(t, find.text('Hire at ₹2,000/month'));
    await t.pumpAndSettle();
    expect(asked, ('receptionist', 'Tara', 2000));
    expect(find.text('Starts once the payment is confirmed'), findsOneWidget);

    // In More, and at work
    for (final r in const ['receptionist', 'accountant', 'admissions']) {
      staff.firstWhere((s) => s['role'] == r)['status'] = 'working';
    }
    await t.pumpWidget(const SizedBox());
    app.waCount = 2;
    await shot(t, AppScope(state: app, child: const Shell()), 'ai-home');
    await tapMid(t, find.textContaining('2 WhatsApp messages', findRichText: true), tap: false);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/wa-home.png'));
    showMore(t.element(find.byType(HomeScreen)), app);
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-more.png'));
    await t.tap(find.text('AI staff'));
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-staff.png'));
    await t.tap(find.text('Team'));
    await t.pumpAndSettle();
    expect(find.text('Hire'), findsWidgets);
    expect(find.text('1 to approve'), findsWidgets);
    await t.tap(find.text('Arjun'), warnIfMissed: false);
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-person.png'));
    await tapMid(t, find.text('Overdue fees'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-review.png'));
    await t.tap(find.text('Diya Gupta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Approve and send to 2'));
    await t.pumpAndSettle();
    expect(ran?.$1, 'fees');
    expect(ran?.$2, ['st0', 'st2']);
    expect(ran?.$3, contains('Demo Public School'));

    await t.drag(find.byType(ListView).last, const Offset(0, -600));
    await t.pumpAndSettle();
    expect(find.textContaining('4 paid since, ₹62,400'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-history.png'));

    // Letting one go asks twice
    await t.drag(find.byType(ListView).last, const Offset(0, 900));
    await t.pumpAndSettle();
    await tapMid(t, find.byTooltip('Change Arjun'));
    await t.pumpAndSettle();
    await t.tap(find.text('Let Arjun go'));
    await t.pumpAndSettle();
    await t.tap(find.text('Yes, Arjun stops today'));
    await t.pumpAndSettle();
    expect(find.text('Hire at ₹3,000/month'), findsOneWidget);

    // An admin sees the work, not the hiring
    await shot(t, EmployeeScreen(key: UniqueKey(), app: sample('admin', plan: 'premium')), 'ai-admin');
    expect(find.text('Hire'), findsNothing);
    expect(find.byTooltip('Change Tara'), findsNothing);
  });

  test('AI staff: a canvassing list is read however it is written', () {
    final (:rows, :bad) = canvassRows('Name, Phone, Class\nSunita Rani, 98765 43210, Nursery\nRakesh Kumar 9812345678\n+91-90000 11111\nNo Number Here\n\n1, Preeti Devi, 9876512345, 4');
    expect(rows, [
      {'name': 'Sunita Rani', 'phone': '9876543210', 'class': 'Nursery'},
      {'name': 'Rakesh Kumar', 'phone': '9812345678', 'class': ''},
      {'name': '', 'phone': '9000011111', 'class': ''},
      {'name': 'Preeti Devi', 'phone': '9876512345', 'class': '4'},
    ]);
    expect(bad, 1);
    for (final r in aiRoles.values) {
      for (final j in r.does.keys) {
        expect(aiJobs.containsKey(j) || aiWatch.containsKey(j), isTrue, reason: j);
      }
    }
  });

  testWidgets('AI staff: calls, canvassing list, school papers', skip: !preview, (t) async {
    String day(int n) => DateTime.now().add(Duration(days: n)).toIso8601String().substring(0, 10);
    final was = (aiHistory, aiBrief, callDone, addCanvassList, saveSchoolPaper, aiEmployeeJobs);
    addTearDown(() {
      aiHistory = was.$1;
      aiBrief = was.$2;
      callDone = was.$3;
      addCanvassList = was.$4;
      saveSchoolPaper = was.$5;
      aiEmployeeJobs = was.$6;
    });
    final got = <String, dynamic>{
      'premium': true,
      'staff': [
        {'role': 'sales', 'name': 'Riya', 'price': 2000, 'status': 'working'},
        {'role': 'office', 'name': 'Rohan', 'price': 2500, 'status': 'working'},
      ],
      'jobs': [
        {'job': 'calls', 'role': 'sales', 'kind': 'calls', 'count': 3, 'people': [{'id': 'f1', 'name': 'Ela Sharma', 'sub': 'Grade 1, asked 22 Dec', 'phone': '9876543210'}, {'id': 'f2', 'name': 'Kabir Anand', 'sub': 'Nursery, asked 23 Dec, asked for a call later', 'phone': '+91 98765 43211'}, {'id': 'f3', 'name': 'Fatehjeet Singh Randhawa', 'sub': 'LKG', 'phone': '9876543212'}]},
        {'job': 'canvass', 'role': 'sales', 'kind': 'calls', 'count': 25, 'people': [{'id': 'g1', 'name': 'Sunita Rani', 'phone': '9811111111'}]},
        {'job': 'docs', 'role': 'office', 'kind': 'parents', 'count': 34, 'people': [{'id': 's1', 'name': 'Myra Bansal', 'sub': 'Class 4 B: birth certificate'}]},
      ],
    };
    aiEmployeeJobs = (_) async => got;
    aiHistory = (_, role) async => {'since': DateTime.now().subtract(const Duration(days: 9)).toUtc().toIso8601String(), 'month': {'called': 41, 'keen': 12}, 'done': [if (role == 'sales') {'id': 'k', 'job': 'canvass', 'count': 9, 'good': 3, 'by': 'Asha Verma', 'at': DateTime.now().toUtc().toIso8601String(), 'names': ['Sunita Rani', 'Rakesh Kumar']}]};
    aiBrief = (_, [role]) async => [role == 'sales'
        ? {'role': 'sales', 'figures': [{'k': 'families', 'n': 248, 'of': 248}, {'k': 'keen', 'n': 96, 'of': 248}, {'k': 'registered', 'n': 41, 'of': 248}, {'k': 'admitted', 'n': 28, 'of': 248}], 'leads': [{'id': 'l1', 'name': 'Aarohi Mehta', 'sub': 'Nursery', 'phone': '9876543213', 'on': day(0)}]}
        : {'role': 'office', 'figures': [{'k': 'documents', 'n': 386, 'of': 420}, {'k': 'papers', 'n': 2, 'of': 3}], 'papers': [{'id': 'p1', 'name': 'Affiliation', 'until': day(-3)}, {'id': 'p2', 'name': 'Fire safety', 'until': day(12)}, {'id': 'p3', 'name': 'Building safety', 'until': day(300)}], 'circulars': [for (final (i, x) in const ['Submission of Registration Data of Candidates for Class IX/XI, 2026-27', 'Strict Compliance with Attendance requirements under the CBSE Examination Bye-Laws', 'Guidelines for Conduct of Practical Examinations', 'Mandatory Installation of CCTV Surveillance Systems', 'Another one'].indexed) {'title': x, 'url': 'https://www.cbse.gov.in/$i.pdf', 'on': day(-4 * i)}]}];
    final went = <String>[];
    callDone = (_, job, id, result) async => went.add('$job $id $result');
    List<Map<String, String>>? listed;
    addCanvassList = (_, rows) async {
      listed = rows;
      return {'added': 1, 'skipped': 1};
    };
    String? saved;
    saveSchoolPaper = (_, id, name, until) async => saved = '$id $name $until';
    final app = sample('owner', plan: 'premium');
    await shot(t, AiPersonScreen(app: app, role: 'sales', first: got), 'ai-sales', size: const Size(390, 1750));
    expect(find.text('called by Asha Verma', findRichText: true), findsNothing);
    expect(find.textContaining('called by Asha Verma'), findsOneWidget);
    await t.tap(find.text('New parents to call'));
    await t.pumpAndSettle();
    await t.tap(find.text('Interested').first);
    await t.tap(find.text('Said no').at(1));
    await t.pumpAndSettle();
    expect(went, ['calls f1 good', 'calls f2 no']);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-calls.png'));
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    await t.tap(find.text('Canvassing list'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Sunita Rani, 98765 43210, Nursery\nRakesh 9812345678\nNo number');
    await t.pumpAndSettle();
    expect(find.text('2 numbers found, 1 line without one'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-canvass.png'));
    await t.tap(find.text('Add 2 families'));
    await t.pumpAndSettle();
    expect(listed, hasLength(2));
    expect(find.text('1 family added'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();

    await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: 'office', first: got), 'ai-office', size: const Size(390, 1750));
    await t.tap(find.text('Fire safety'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/ai-paper.png'));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(saved, 'p2 Fire safety ${day(12)}');
  });

  testWidgets('AI staff: a QR, a receipt or a photo with the answer', skip: !preview, (t) async {
    final now = DateTime.now().toUtc();
    final was = (aiEmployeeJobs, schoolChats, readChat, replyChat, chatPapers, addChatFile, ImagePickerPlatform.instance);
    addTearDown(() {
      aiEmployeeJobs = was.$1;
      schoolChats = was.$2;
      readChat = was.$3;
      replyChat = was.$4;
      chatPapers = was.$5;
      addChatFile = was.$6;
      ImagePickerPlatform.instance = was.$7;
    });
    final kit = <String, dynamic>{
      'school': {'name': 'Mavericks International School', 'logo_path': null, 'phone': '+91 98120 00000', 'address': 'Ambala Road, Mullana, Haryana, 133203', 'upi_id': 'maverick@psbpay', 'upi_name': 'Mavericks International School', 'upi_mcc': '8299'},
      'children': [
        {'id': 'k1', 'name': 'Aarav Sharma', 'class': 'Class 5 A', 'admission_no': 'MPS/1024', 'due': 4500, 'by': null, 'payments': [
          {'id': 'p1', 'receipt_no': 'R-0042', 'amount': 6500, 'paid_on': '2026-12-24', 'method': 'upi', 'reference': '436512908712', 'left': 4500, 'lines': [{'label': 'Tuition, Term 1', 'amount': 6000}, {'label': 'Tuition, Term 2', 'amount': 500}]},
        ]},
        {'id': 'k2', 'name': 'Diya Sharma', 'class': 'Class 2 B', 'admission_no': 'MPS/1100', 'due': 3200, 'by': '2027-03-10', 'payments': []},
      ],
    };
    final chat = <String, dynamic>{'id': 'c1', 'role': 'accountant', 'name': 'Rohit Sharma', 'sub': 'Aarav Sharma, Class 5 A and Diya Sharma, Class 2 B', 'says': 'How can I pay the fees by UPI?', 'at': now.toIso8601String(), 'ready': true};
    aiEmployeeJobs = (_) async => {'premium': true, 'staff': [{'role': 'accountant', 'name': 'Arjun', 'price': 3000, 'status': 'working'}], 'jobs': []};
    schoolChats = (_) async => {'admin': true, 'number': '+91 90000 00001', 'chats': [chat], 'recent': [], 'done': [], 'words': {}};
    readChat = (_) async => {
      ...chat, 'waiting': true, 'draft': '₹4,500 is due for Aarav. The QR to pay it is attached. Once it is paid, please send us the UTR number.', 'offer': {'what': 'qr', 'child': 'k1'}, 'last': 'n1', 'sign': 'Arjun, Accounts',
      'until': now.add(const Duration(hours: 23)).toIso8601String(), 'messages': [{'id': 'n1', 'out': false, 'kind': 'text', 'body': 'How can I pay the fees by UPI?', 'state': 'in', 'at': now.toIso8601String()}],
    };
    chatPapers = (_) async => kit;
    final up = <String>[], sent = <String>[];
    addChatFile = (school, id, bytes, type) async {
      up.add('$id $type');
      return '$school/$id/out-1';
    };
    var again = true;
    replyChat = (id, seen, body, {file}) async {
      if (again) {
        again = false;
        throw Exception('something new');
      }
      sent.add('${file?['name']} ${file?['path'] != null} $body');
    };
    Future<void> look(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    // Pictures are drawn outside the test's clock
    Future<void> drawn() async {
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await t.pump(const Duration(milliseconds: 300));
      }
    }

    final app = sample('owner', plan: 'premium');
    await shot(t, WaChat(app: app, chat: chat), 'wa-file-first');
    await drawn();
    expect(find.text('Fees QR Aarav Sharma'), findsOneWidget);
    await pictures(t);
    await look('wa-file');
    await t.tap(find.byTooltip('Take it off'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Attach'));
    await t.pumpAndSettle();
    await look('wa-attach');
    expect(find.text('Payment QR'), findsNWidgets(2));
    expect(find.text('Diya, ₹3,200'), findsOneWidget);
    await t.tap(find.text('Receipt'));
    await t.pump();
    await drawn();
    expect(find.text('Receipt R-0042'), findsOneWidget);
    expect(find.textContaining('Here is the receipt for ₹6,500'), findsOneWidget);
    await look('wa-receipt');
    await t.tap(find.byTooltip('Send on WhatsApp'));
    await t.pumpAndSettle();
    expect(find.text('Receipt R-0042'), findsOneWidget);
    await t.tap(find.byTooltip('Send on WhatsApp'));
    await t.pumpAndSettle();
    expect(up, ['c1 image/png']);
    expect(sent.single, startsWith('Receipt R-0042.png true Here is the receipt for'));
    expect(find.text('Receipt R-0042'), findsNothing);

    final qr = papersOf(kit).first, receipt = papersOf(kit).last;
    for (final (name, paper) in [('qr', qr), ('receipt', receipt)]) {
      final bytes = (await t.runAsync(paper.draw))!;
      File('test/goldens/wa-drawn-$name.png').writeAsBytesSync(bytes);
      ImagePickerPlatform.instance = _Picker(bytes);
    }
    await t.tap(find.byTooltip('Attach'));
    await t.pumpAndSettle();
    await t.tap(find.text('Photo'));
    await t.pump();
    await drawn();
    expect(find.descendant(of: find.byType(WaChat), matching: find.text('Photo')), findsOneWidget);
    ImagePickerPlatform.instance = _Picker(Uint8List.fromList([1, 2, 3, 4, 5]));
    await t.tap(find.byTooltip('Attach'));
    await t.pumpAndSettle();
    await t.tap(find.text('Photo').last);
    await t.pump();
    await drawn();
    expect(find.text('Pick a JPG or PNG photo.'), findsOneWidget);
    chatPapers = (_) async => null;
    await t.tap(find.byTooltip('Attach'));
    await t.pumpAndSettle();
    expect(find.text('Payment QR'), findsNothing);
  });

  testWidgets('AI staff: automations', skip: !preview, (t) async {
    final was = (aiEmployeeJobs, schoolChats, aiAutos, setAuto, aiHistory);
    addTearDown(() {
      aiEmployeeJobs = was.$1;
      schoolChats = was.$2;
      aiAutos = was.$3;
      setAuto = was.$4;
      aiHistory = was.$5;
    });
    DbRow a(String job, String role, String kind, [DbRow more = const {}]) => {
      'job': job, 'role': role, 'kind': kind, 'on': false, 'days': 'week', 'at': '10:00', 'early': '09:00', 'late': '19:00', 'after': null, 'afters': null, 'every': null, 'everys': null,
      'whatsapp': false, 'wa': 'waiting', 'body': null, 'problem': false, 'now': {'count': 3, 'rupees': 0}, 'found': null, ...more,
    };
    final list = <DbRow>[
      a('absent', 'receptionist', 'parents', {'on': true, 'days': 'school', 'at': '11:00', 'body': 'Why?'}),
      a('birthdays', 'receptionist', 'parents', {'wa': null, 'at': '08:00', 'days': 'all'}),
      a('visitors', 'receptionist', 'visitors', {'wa': null, 'at': '18:00', 'days': 'all', 'on': true, 'problem': true}),
      a('fees', 'accountant', 'parents', {'wa': 'approved', 'after': 15, 'afters': [1, 3, 7, 15, 30], 'every': 7, 'everys': [3, 7, 14, 30], 'found': {'3': {'count': 71, 'rupees': 640000}, '15': {'count': 34, 'rupees': 345000}}}),
      a('tests', 'admissions', 'families'),
    ];
    aiEmployeeJobs = (_) async => {'premium': true, 'staff': [for (final (r, n) in [('receptionist', 'Tara'), ('accountant', 'Arjun'), ('admissions', 'Kavya')]) {'role': r, 'name': n, 'price': 3000, 'status': 'working'}], 'jobs': []};
    schoolChats = (_) async => {'admin': true, 'number': '+91 90000 00001', 'chats': [], 'recent': [], 'done': [], 'words': {'fees': 'Dear parent, school fees of ₹{{amount}} are overdue for {{child}} at Fox High School.\n\nArjun, Accounts'}};
    aiHistory = (_, _) async => {'since': null, 'month': {}, 'done': [{'id': 'x', 'job': 'fees', 'count': 2, 'names': ['Aarav'], 'by': 'Asha', 'at': DateTime.now().toIso8601String(), 'auto': true}]};
    aiAutos = (_) async => [for (final x in list) {...x}];
    final set = <DbRow>[];
    var fail = true;
    setAuto = (_, x) async {
      if (fail) {
        fail = false;
        throw Exception('x');
      }
      set.add(x);
      list.firstWhere((y) => y['job'] == x['job']).addAll(x);
    };
    Future<void> look(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    final app = sample('owner', plan: 'premium');
    await shot(t, EmployeeScreen(app: app), 'auto-cards');
    await t.tap(find.text('Team'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Automations'));
    await t.pumpAndSettle();
    await pictures(t);
    await look('auto-list');
    expect(find.text('11 am on school days'), findsOneWidget);
    expect(find.text('The last one didn’t go out'), findsOneWidget);
    await t.tap(find.byType(Switch).at(3));
    await t.pumpAndSettle();
    await look('auto-fees');
    expect(set, isEmpty);
    expect(find.text('34 students · ₹3,45,000'), findsOneWidget);
    await t.tap(find.text('3').first);
    await t.pumpAndSettle();
    expect(find.text('71 students · ₹6,40,000'), findsOneWidget);
    await t.tap(find.text('10 am').last);
    await t.pumpAndSettle();
    await t.tap(find.text('11:30 am').last);
    await t.pumpAndSettle();
    await t.tap(find.text('On WhatsApp too'));
    await t.pumpAndSettle();
    await look('auto-wa');
    await t.tap(find.text('Turn on'));
    await t.pumpAndSettle();
    expect(find.text('Couldn’t save that. Try again.'), findsOneWidget);
    await t.tap(find.text('Turn on'));
    await t.pumpAndSettle();
    expect([for (final k in ['job', 'on', 'at', 'after', 'every', 'whatsapp']) set.single[k]], ['fees', true, '11:30', 3, 7, true]);
    expect('${set.single['body']}', contains('gentle reminder'));
    expect(find.text('11:30 am, from 3 days late, then every 7 days'), findsOneWidget);
    await t.tap(find.byType(Switch).first);
    await t.pumpAndSettle();
    expect((set.last['job'], set.last['on']), ('absent', false));
    await t.tap(find.text('Reminds families before a test'));
    await t.pumpAndSettle();
    expect(find.text('Starts once Meta approves the words.'), findsOneWidget);
    await t.tapAt(const Offset(20, 20));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: 'accountant', first: await aiEmployeeJobs('')), 'auto-person', size: const Size(390, 1900));
    await pictures(t);
    await look('auto-person');
    expect(find.textContaining('by itself'), findsOneWidget);
    await t.tap(find.text('11:30 am, from 3 days late, then every 7 days'));
    await t.pumpAndSettle();
    expect(find.text('Turn off'), findsOneWidget);
  });

  testWidgets('AI staff: WhatsApp', skip: !preview, (t) async {
    String at(int min) => DateTime.now().subtract(Duration(minutes: min)).toUtc().toIso8601String();
    final was = (aiHistory, aiBrief, aiEmployeeJobs, schoolChats, readChat, replyChat, chatDone, moveChat, runAiJob);
    addTearDown(() {
      aiHistory = was.$1;
      aiBrief = was.$2;
      aiEmployeeJobs = was.$3;
      schoolChats = was.$4;
      readChat = was.$5;
      replyChat = was.$6;
      chatDone = was.$7;
      moveChat = was.$8;
      runAiJob = was.$9;
    });
    const words = 'Dear parent, school fees of ₹{{amount}} are overdue for {{child}} at Fox High School. Please pay in the Godview app or at the school office. If you have already paid, reply here and we will check.\n\nArjun, Accounts';
    final got = <String, dynamic>{
      'premium': true,
      'staff': [
        {'role': 'receptionist', 'name': 'Tara', 'price': 2000, 'status': 'working'},
        {'role': 'accountant', 'name': 'Arjun', 'price': 3000, 'status': 'working'},
      ],
      'jobs': [
        {'job': 'fees', 'role': 'accountant', 'kind': 'parents', 'count': 2, 'rupees': 34500, 'people': [{'id': 'f1', 'name': 'Aarav Mehta', 'sub': 'Class 4 A', 'rupees': 30000}, {'id': 'f2', 'name': 'Diya Gupta', 'sub': 'Class 4 A', 'rupees': 4500}]},
      ],
    };
    final chats = <DbRow>[
      {'id': 'c1', 'role': 'accountant', 'name': 'Rohit Sharma', 'sub': 'Aarav Sharma, Class 5 A and Diya Sharma, Class 2 B', 'says': 'How much is left for this term? I paid some last week', 'at': at(4), 'ready': true},
      {'id': 'c2', 'role': 'accountant', 'name': 'Neelam', 'sub': 'Kabir Khan, Class 7 A', 'says': 'Voice message', 'at': at(1500), 'ready': false, 'failed': true},
      {'id': 'c4', 'role': null, 'name': '+91 98222 22222', 'sub': 'Not in your records', 'says': 'Do you need a music teacher?', 'at': at(90), 'ready': false},
    ];
    final recent = <DbRow>[
      {'id': 'r1', 'role': 'receptionist', 'name': 'Sunita Rani', 'sub': 'Isha Rani, Class 4 A', 'says': 'The school is open from 8:30 am to 2:00 pm, Monday to Saturday.', 'ours': true, 'state': 'read', 'at': at(200)},
      {'id': 'r2', 'role': 'accountant', 'name': 'Rakesh Jain', 'sub': 'Vivaan Jain, Class 5 A', 'says': 'Thank you', 'ours': false, 'state': 'in', 'at': at(3000)},
    ];
    aiEmployeeJobs = (_) async => got;
    aiHistory = (_, _) async => {'since': at(9 * 1440), 'month': {}, 'done': []};
    aiBrief = (_, [role]) async => [
      {'role': 'accountant', 'figures': [{'k': 'collected', 'n': 1284500}, {'k': 'overdue', 'n': 416000}], 'upi': {'n': 3, 'sum': 13400, 'odd': 1}},
      {'role': 'receptionist', 'figures': [{'k': 'answered', 'n': 83, 'of': 90}], 'wrote': 12, 'waiting': 5, 'away': 7},
    ];
    schoolChats = (_) async => {'admin': true, 'number': '+91 90000 00001', 'chats': chats, 'recent': recent, 'done': [{'id': 'd1', 'role': 'accountant', 'job': 'chat', 'count': 3, 'names': ['Sunita Rani', 'Neelam'], 'by': 'Asha Verma', 'at': at(1500)}], 'words': {'fees': words}};
    var last = 'n1', sent = false;
    readChat = (id) async => switch (id) {
      'c1' => {
        'name': 'Rohit Sharma', 'sub': 'Aarav Sharma, Class 5 A and Diya Sharma, Class 2 B', 'role': 'accountant', 'waiting': !sent,
        'draft': sent ? null : '₹4,500 is left for Aarav and ₹3,200 for Diya, both due on 10 January. Your payment of ₹6,000 on 24 December is in our records.', 'until': at(-1000), 'sign': 'Arjun, Accounts', 'phone': '+919876543210', 'last': last,
        'messages': [
          {'id': 'n0', 'out': true, 'kind': 'text', 'body': words.replaceFirst('{{amount}}', '7,700').replaceFirst('{{child}}', 'Aarav Sharma and Diya Sharma'), 'state': 'read', 'at': at(1460)},
          {'id': 'n1', 'out': false, 'kind': 'text', 'body': 'How much is left for this term? I paid some last week', 'state': 'in', 'at': at(4)},
          if (sent) {'id': 'n3', 'out': true, 'kind': 'text', 'body': '₹4,500 is left for Aarav.', 'state': 'delivered', 'at': at(0)},
          if (last == 'n2') {'id': 'n2', 'out': false, 'kind': 'text', 'body': 'And the bus fee too please', 'state': 'in', 'at': at(0)},
        ],
      },
      'c2' => {'waiting': true, 'until': at(60), 'sign': 'Arjun, Accounts', 'phone': '+919811111111', 'last': 'v', 'messages': [{'id': 'v', 'out': false, 'kind': 'audio', 'body': '', 'url': 'https://x/y.ogg', 'file': {'name': 'Voice message.ogg', 'path': 'p'}, 'state': 'in', 'at': at(1500)}, {'id': 'w', 'out': true, 'kind': 'text', 'body': 'We will call you today.\n\nArjun, Accounts', 'state': 'failed', 'problem': 'More than 24 hours since they wrote', 'at': at(50)}]},
      _ => {'name': '+91 98222 22222', 'sub': 'Not in your records', 'role': chats.where((c) => c['id'] == id).firstOrNull?['role'], 'waiting': true, 'until': at(-60), 'sign': 'Fox High School', 'last': 'g', 'messages': [{'id': 'g', 'out': false, 'kind': 'text', 'body': 'Do you need a music teacher?', 'state': 'in', 'at': at(90)}]},
    };
    final did = <String>[];
    replyChat = (id, seen, body, {file}) async {
      if (seen == 'n1') {
        last = 'n2';
        throw Exception('something new');
      }
      did.add('$id $seen ${body.substring(0, 6)}');
      sent = true;
      chats.removeWhere((c) => c['id'] == id);
    };
    chatDone = (id, seen) async {
      did.add('done $id');
      chats.removeWhere((c) => c['id'] == id);
    };
    moveChat = (id, role) async {
      did.add('$id to $role');
      chats.firstWhere((c) => c['id'] == id)['role'] = role;
    };
    runAiJob = (_, job, ids, body, {whatsapp = false}) async => did.add('$job ${ids.length} $whatsapp ${body != null}');
    Future<void> look(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    final app = sample('owner', plan: 'premium');

    await shot(t, EmployeeScreen(app: app), 'wa-cards');
    await t.tap(find.text('Team'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Connections'));
    await t.pumpAndSettle();
    await t.tap(find.text('WhatsApp inbox'));
    await t.pumpAndSettle();
    await pictures(t);
    await look('wa-inbox');
    expect(waOnScreen, isTrue);
    await t.tap(find.text('Do you need a music teacher?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Give to'));
    await t.pumpAndSettle();
    await pictures(t);
    await look('wa-stranger');
    await t.tap(find.text('Receptionist'));
    await t.pumpAndSettle();
    expect(did, ['c4 to receptionist']);
    expect(find.byTooltip('With Tara. Give it to someone else'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(waOnScreen, isFalse);

    await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: 'accountant', first: got), 'wa-person', size: const Size(390, 1500));
    expect(find.text('Answered 3 families on WhatsApp'), findsOneWidget);
    expect(find.textContaining('sent by Asha Verma'), findsOneWidget);
    expect(find.text('Not sent'), findsOneWidget);
    t.view.physicalSize = const Size(390, 844) * t.view.devicePixelRatio;
    await t.pumpAndSettle();
    await tapMid(t, find.text('Rohit Sharma'));
    await t.pumpAndSettle();
    await pictures(t);
    await look('wa-chat');
    expect(find.text('Arjun wrote this. Check it, then send.'), findsOneWidget);
    await t.tap(find.byTooltip('Send on WhatsApp'));
    await t.pumpAndSettle();
    expect(find.text('They just wrote again. Read it, then send.'), findsOneWidget);
    expect(find.text('And the bus fee too please'), findsOneWidget);
    await t.tap(find.byTooltip('Send on WhatsApp'));
    await t.pumpAndSettle();
    expect(did.last, 'c1 n2 ₹4,500');
    await look('wa-sent');
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(find.text('No answer needed'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Rohit Sharma'), findsNothing);
    await tapMid(t, find.text('Neelam'));
    await t.pumpAndSettle();
    await look('wa-late');
    expect(find.text('Call'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(did.last, 'done c2');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Overdue fees'), -200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Overdue fees'));
    await t.pumpAndSettle();
    await t.tap(find.text('On WhatsApp too'));
    await t.pumpAndSettle();
    await look('wa-fees');
    expect(find.textContaining('₹30,000 are overdue for Aarav Mehta'), findsOneWidget);
    await t.tap(find.text('Approve and send to 2'));
    await t.pumpAndSettle();
    expect(did.last, 'fees 2 true true');
    await t.pumpWidget(const SizedBox());
  });

  // From a notification: straight to the chat, the inbox under it
  testWidgets('AI staff: a WhatsApp notification', skip: !preview, (t) async {
    final was = (aiEmployeeJobs, schoolChats, readChat);
    addTearDown(() {
      aiEmployeeJobs = was.$1;
      schoolChats = was.$2;
      readChat = was.$3;
    });
    final now = DateTime.now().toUtc();
    final chat = <String, dynamic>{'id': 'c1', 'role': 'receptionist', 'name': 'Rohit Sharma', 'sub': 'Aarav Sharma, Class 5 A'};
    aiEmployeeJobs = (_) async => {'staff': [{'role': 'receptionist', 'name': 'Tara', 'status': 'working'}]};
    schoolChats = (_) async => {'chats': [{...chat, 'says': 'Is the school open tomorrow?', 'at': now.toIso8601String()}]};
    readChat = (id) async => {...chat, 'waiting': true, 'draft': null, 'last': 'm', 'until': now.add(const Duration(hours: 20)).toIso8601String(), 'messages': [{'id': 'm', 'out': false, 'kind': 'text', 'body': 'Is the school open tomorrow?', 'state': 'in', 'at': now.subtract(const Duration(minutes: 3)).toIso8601String()}]};
    final app = sample('owner', plan: 'premium'), to = PushTarget.fromUrl('/?go=ai-employee&chat=c1')!;
    expect((to.go, to.chat), ('ai-employee', 'c1'));
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(theme: godviewTheme(), home: Builder(builder: (c) => TextButton(onPressed: () => openWhatsApp(c, app, chat: to.chat), child: const Text('Open')))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await pictures(t);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/wa-none.png'));
    expect(find.text('Tara doesn’t have this answer. Write it yourself.'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(waOnScreen, isFalse);
  });

  testWidgets('AI staff: WhatsApp for those who work here', skip: !preview, (t) async {
    SharedPreferences.setMockInitialValues({});
    final was = (aiHistory, aiBrief, aiEmployeeJobs, schoolChats, runAiJob, askBrief, endBrief, aiCover, setCover);
    addTearDown(() {
      aiHistory = was.$1;
      aiBrief = was.$2;
      aiEmployeeJobs = was.$3;
      schoolChats = was.$4;
      runAiJob = was.$5;
      askBrief = was.$6;
      endBrief = was.$7;
      aiCover = was.$8;
      setCover = was.$9;
    });
    final got = <String, dynamic>{
      'premium': true,
      'staff': [
        {'role': 'receptionist', 'name': 'Tara', 'price': 2000, 'status': 'working'},
        {'role': 'accountant', 'name': 'Arjun', 'price': 3000, 'status': 'working'},
        {'role': 'hr', 'name': 'Kavya', 'price': 3000, 'status': 'working'},
      ],
      'jobs': [
        {'job': 'cover', 'role': 'hr', 'kind': 'cover', 'count': 2, 'people': []},
        {'job': 'details', 'role': 'hr', 'kind': 'staff', 'count': 2, 'people': [{'id': 'lila@x', 'name': 'Lila Das', 'sub': 'phone number, date of birth'}, {'id': 'neha@x', 'name': 'Neha Rani', 'sub': 'emergency contact'}]},
      ],
    };
    aiEmployeeJobs = (_) async => got;
    aiHistory = (_, _) async => {'since': null, 'month': {}, 'done': []};
    aiBrief = (_, [role]) async => [
      for (final x in <DbRow>[
        {'role': 'receptionist', 'figures': [{'k': 'answered', 'n': 83, 'of': 90}], 'wrote': 12, 'waiting': 5, 'away': 7},
        {'role': 'accountant', 'figures': [{'k': 'collected', 'n': 1284500}, {'k': 'overdue', 'n': 416000}], 'upi': {'n': 3, 'sum': 13400, 'odd': 1}},
        {'role': 'hr', 'figures': [{'k': 'ontime', 'n': 18, 'of': 22}, {'k': 'records', 'n': 14, 'of': 24}]},
      ])
        if (role == null || x['role'] == role) x,
    ];
    var brief = <String, dynamic>{'on': false, 'to': null};
    schoolChats = (_) async => {
      'admin': true, 'number': '+91 90000 00001', 'chats': [], 'done': [], 'brief': brief, 'phones': ['dev@x', 'neha@x'],
      'words': {
        'cover': 'Hello {{teacher}}, please take an extra class today at Fox High School: {{what}}. Reply here if you cannot.\n\nKavya, HR',
        'details': 'Hello {{teacher}}, some of your details are still missing in the records of Fox High School: {{what}}. Please give them to the school office.\n\nKavya, HR',
      },
    };
    askBrief = (_) async => {'number': '+91 90000 00001', 'say': 'Send me the morning brief K7Q4PMXW'};
    final did = <String>[];
    endBrief = (_) async {
      brief = {'on': false, 'to': null};
      did.add('end');
    };
    runAiJob = (_, job, ids, body, {whatsapp = false}) async => did.add('$job ${ids.length} $whatsapp ${body == null}');
    Map<String, dynamic> free(String e, String n) => {'email': e, 'name': n, 'subject': true, 'class': false, 'lessons': 2};
    aiCover = (_) async => {
      'timetable': true,
      'teachers': [for (final (e, n) in const [('ravi@x', 'Ravi Kumar'), ('dev@x', 'Devika Rao')]) {'email': e, 'name': n, 'away': e == 'ravi@x', 'said': e == 'ravi@x'}],
      'lessons': [for (final (c, p) in const [('5', 1), ('6', 3)]) {'class': c, 'section': 'A', 'title': 'Class $c A', 'period': p, 'subject': 'Maths', 'away': 'Ravi Kumar', 'from': 'ravi@x', 'cover': null, 'pick': 'dev@x', 'free': [free('dev@x', 'Devika Rao')]}],
    };
    setCover = (_, c, {whatsapp = false}) async => did.add('cover ${c.length} $whatsapp');
    Future<void> look(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    final app = sample('owner', plan: 'premium');

    await shot(t, EmployeeScreen(app: app), 'wa-brief');
    await t.tap(find.text('Team'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Connections'));
    await t.pumpAndSettle();
    await t.tap(find.text('Your brief on WhatsApp'));
    await t.pumpAndSettle();
    await look('wa-brief-ask');
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Open WhatsApp')).onPressed, isNotNull);
    brief = {'on': true, 'to': '+919876543210'};
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await look('wa-brief-on');
    expect(find.textContaining('It comes to +919876543210'), findsOneWidget);
    await t.tap(find.text('Stop it'));
    await t.pumpAndSettle();
    expect(did, ['end']);
    expect(find.byTooltip('Connections'), findsOneWidget);

    await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: 'hr', first: got), 'wa-hr', size: const Size(390, 1300));
    t.view.physicalSize = const Size(390, 844) * t.view.devicePixelRatio;
    await t.pumpAndSettle();
    final job = find.text(aiJobs['details']!.title);
    await t.scrollUntilVisible(job, 200, scrollable: find.byType(Scrollable).first);
    await t.tap(job);
    await t.pumpAndSettle();
    await t.tap(find.text('On WhatsApp too'));
    await t.pumpAndSettle();
    await look('wa-details');
    expect(find.textContaining('Hello Neha, some of your details'), findsOneWidget);
    expect(find.text('No phone number'), findsOneWidget);
    await t.tap(find.text('Approve and notify 2'));
    await t.pumpAndSettle();
    expect(did.last, 'details 2 true true');
    await t.tap(find.text(aiJobs['cover']!.title));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('On WhatsApp too'), 100, scrollable: find.descendant(of: find.byType(Cover), matching: find.byType(Scrollable)).first);
    await t.tap(find.text('On WhatsApp too'));
    await t.pumpAndSettle();
    await look('wa-cover');
    expect(find.textContaining('Class 5 A, period 1 (Maths) and Class 6 A, period 3 (Maths)'), findsOneWidget);
    await t.tap(find.text('Approve and tell 1'));
    await t.pumpAndSettle();
    expect(did.last, 'cover 2 true');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('AI staff: today as a story, UPI payments, teachers away', skip: !preview, (t) async {
    SharedPreferences.setMockInitialValues({});
    String day(int n) => DateTime.now().add(Duration(days: n)).toIso8601String().substring(0, 10);
    final was = (aiHistory, aiBrief, aiEmployeeJobs, aiUpi, aiCover, setAway, setCover, upic.confirmUpi, upic.rejectUpi, runAiJob);
    addTearDown(() {
      playStories = false;
      aiHistory = was.$1;
      aiBrief = was.$2;
      aiEmployeeJobs = was.$3;
      aiUpi = was.$4;
      aiCover = was.$5;
      setAway = was.$6;
      setCover = was.$7;
      upic.confirmUpi = was.$8;
      upic.rejectUpi = was.$9;
      runAiJob = was.$10;
    });
    Map<String, dynamic> f(String k, num n, [num? of]) => {'k': k, 'n': n, 'of': ?of};
    final tells = <DbRow>[
      {'role': 'receptionist', 'figures': [f('answered', 83, 90)], 'wrote': 12, 'waiting': 5, 'away': 7},
      {'role': 'accountant', 'figures': [f('collected', 1284500), f('overdue', 416000), f('clear', 312, 420)], 'week': [for (final (i, n) in const [18000, 64000, 0, 31000, 87500, 42000, 9000].indexed) {'day': day(i - 6), 'n': n}]},
      {'role': 'hr', 'figures': [f('ontime', 18, 22), f('records', 14, 24)], 'day': day(0), 'in': [452, 455, 458, 461, 463, 466, 466, 467, 470, 471, 472, 474, 475, 476, 478, 478, 479, 481, 486, 492, 509], 'of': 24, 'late': 480},
      {'role': 'admissions', 'figures': [f('asked', 21), f('joined', 6), f('seats', 358, 420)], 'new': 9, 'classes': [for (final (name, n, of) in const [('Nursery', 18, 40), ('LKG', 31, 40), ('UKG', 40, 40), ('Class 1', 38, 40), ('Class 2', 40, 40), ('Class 11', 22, 40)]) {'name': name, 'n': n, 'of': of}]},
      {'role': 'academic', 'figures': [f('homework', 18, 24)], 'days': [for (final (d, n) in const [(-7, 382), (-6, 391), (-4, 377), (-3, 395), (-2, 388), (-1, 394)]) {'day': day(d), 'n': n, 'of': 420}], 'fell': 3, 'falls': [{'name': 'Kabir Singh', 'was': 82, 'now': 58}, {'name': 'Anaya Kaur', 'was': 74, 'now': 59}, {'name': 'Fatehjeet Singh Randhawa', 'was': 61, 'now': 48}]},
      {'role': 'transport', 'figures': [f('riders', 187, 210), f('stops', 180, 187), f('buses', 4, 5)], 'ending': 3, 'ends': [{'bus': '12', 'paper': 'Insurance', 'until': day(-2)}, {'bus': '7', 'paper': 'Fire extinguisher', 'until': day(9)}, {'bus': '3', 'paper': 'Pollution', 'until': day(21)}]},
      {'role': 'sales', 'figures': [f('families', 248, 248), f('keen', 96, 248), f('registered', 41, 248), f('admitted', 28, 248)], 'called': 24, 'keen': 9},
      {'role': 'office', 'figures': [f('documents', 386, 420), f('papers', 2, 3)], 'fresh': 2, 'papers': [{'id': 'p1', 'name': 'Affiliation', 'until': day(-3)}, {'id': 'p2', 'name': 'Fire safety', 'until': day(12)}, {'id': 'p3', 'name': 'Building safety', 'until': day(300)}]},
    ];
    final jobs = <DbRow>[
      {'job': 'upi', 'role': 'accountant', 'kind': 'upi', 'count': 3, 'rupees': 13400, 'people': []},
      {'job': 'cover', 'role': 'hr', 'kind': 'cover', 'count': 3, 'people': []},
      {'job': 'fell', 'role': 'academic', 'kind': 'parents', 'count': 1, 'people': [{'id': 'k1', 'name': 'Kabir Singh', 'sub': 'Class 9 A, 82% to 58%'}]},
      {'job': 'absent', 'role': 'receptionist', 'kind': 'parents', 'count': 2, 'people': []},
      {'job': 'enquiries', 'role': 'admissions', 'kind': 'families', 'count': 2, 'people': []},
      {'job': 'calls', 'role': 'sales', 'kind': 'calls', 'count': 4, 'people': []},
      {'job': 'docs', 'role': 'office', 'kind': 'parents', 'count': 34, 'people': []},
    ];
    final names = {'receptionist': 'Tara', 'accountant': 'Arjun', 'hr': 'Meera', 'admissions': 'Kavya', 'academic': 'Ira', 'transport': 'Dev', 'sales': 'Riya', 'office': 'Rohan'};
    DbRow got() => {'premium': true, 'staff': [for (final e in names.entries) {'role': e.key, 'name': e.value, 'price': 2000, 'status': 'working'}], 'jobs': [...jobs]};
    aiEmployeeJobs = (_) async => got();
    aiHistory = (_, _) async => {'since': null, 'month': {}, 'done': []};
    aiBrief = (_, [role]) async => [for (final x in tells) if (role == null || x['role'] == role) x];
    runAiJob = (_, job, _, _, {whatsapp = false}) async => jobs.removeWhere((j) => j['job'] == job);
    var upis = <DbRow>[
      {'id': 'u2', 'name': 'Diya Gupta', 'sub': 'Class 2 B', 'amount': 5000, 'utr': '636112345678', 'on': day(-1), 'owed': 5000, 'flag': 'twice', 'other': 'receipt R-1042'},
      {'id': 'u1', 'name': 'Aarav Mehta', 'sub': 'Class 4 A', 'amount': 4500, 'utr': '636198765432', 'on': day(-1), 'owed': 12000, 'flag': null},
      {'id': 'u3', 'name': 'Kabir Singh', 'sub': 'Class 4 A', 'amount': 3900, 'utr': '636111112222', 'on': day(0), 'owed': 3900, 'flag': null},
    ];
    final yes = <String>[], no = <String>[];
    void gone(String id) {
      upis = [for (final u in upis) if (u['id'] != id) u];
      if (upis.isEmpty) jobs.removeWhere((j) => j['job'] == 'upi');
    }

    aiUpi = (_) async => upis;
    upic.confirmUpi = (id, _) async {
      yes.add(id);
      gone(id);
    };
    upic.rejectUpi = (id, why) async {
      no.add('$id $why');
      gone(id);
    };
    final out = <String>{'ravi@x'};
    List<Map<String, dynamic>>? covers;
    DbRow free(String e, String n, {bool subject = false, bool cls = false, int lessons = 0}) => {'email': e, 'name': n, 'subject': subject, 'class': cls, 'lessons': lessons};
    aiCover = (_) async => {
      'timetable': true,
      'teachers': [for (final (e, n) in const [('ravi@x', 'Ravi Kumar'), ('mona@x', 'Mona Sethi'), ('dev@x', 'Devika Rao'), ('lila@x', 'Lila Das')]) {'email': e, 'name': n, 'away': out.contains(e), 'said': out.contains(e)}],
      'lessons': [
        if (out.contains('ravi@x')) ...[
          {'class': '5', 'section': 'A', 'title': 'Class 5 A', 'period': 1, 'subject': 'Maths', 'away': 'Ravi Kumar', 'from': 'ravi@x', 'cover': null, 'pick': 'dev@x', 'free': [free('dev@x', 'Devika Rao', subject: true, lessons: 3), free('lila@x', 'Lila Das', cls: true)]},
          {'class': '6', 'section': 'A', 'title': 'Class 6 A', 'period': 3, 'subject': 'Maths', 'away': 'Ravi Kumar', 'from': 'ravi@x', 'cover': null, 'pick': 'lila@x', 'free': [free('lila@x', 'Lila Das', cls: true)]},
          {'class': '8', 'section': 'B', 'title': 'Class 8 B', 'period': 6, 'subject': 'Science', 'away': 'Ravi Kumar', 'from': 'ravi@x', 'cover': null, 'pick': null, 'free': []},
        ],
      ],
    };
    setAway = (_, e, away) async => away ? out.add(e) : out.remove(e);
    setCover = (_, c, {whatsapp = false}) async {
      covers = c;
      jobs.removeWhere((j) => j['job'] == 'cover');
    };
    Future<void> look(String name) async {
      await pictures(t);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    }

    Finder say(String s) => find.bySemanticsLabel(RegExp(s));
    final app = sample('owner', plan: 'premium');

    // The brief, a slide from each
    await shot(t, EmployeeScreen(app: app), 'story-page');
    expect(find.text('Today’s brief'), findsOneWidget);
    await t.pumpWidget(MaterialApp(theme: godviewTheme(), home: EmployeeScreen(key: UniqueKey(), app: app, brief: true)));
    await t.pumpAndSettle();
    await look('story-1');
    expect(say('5 parents are waiting for an answer'), findsOneWidget);
    for (var i = 2; i <= 9; i++) {
      await t.tapAt(const Offset(320, 250));
      await t.pumpAndSettle();
      await look('story-$i');
    }
    expect(find.text('7 things need you'), findsOneWidget);
    await t.tapAt(const Offset(40, 250));
    await t.pumpAndSettle();
    expect(say('2 of 3 school papers are in order'), findsOneWidget);
    await t.tapAt(const Offset(320, 250));
    await t.pumpAndSettle();

    // Work opens over it, and what is done leaves the list
    await t.tap(find.descendant(of: find.byType(AiStory), matching: find.text('Marks that fell')));
    await t.pumpAndSettle();
    await look('story-over');
    await t.tap(find.text('Approve and send to 1'));
    await t.pumpAndSettle();
    expect(find.text('6 things need you'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(AiStory), matching: find.text('UPI payments to check')));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm')).onPressed, isNull);
    await t.tap(find.text('Aarav Mehta'));
    await t.tap(find.text('Kabir Singh'));
    await t.pumpAndSettle();
    await look('upi-check');
    await t.tap(find.text('Confirm 2 · ₹8,400'));
    await t.pumpAndSettle();
    expect(yes, ['u1', 'u3']);
    await t.tap(find.text('Not received'));
    await t.pumpAndSettle();
    await look('upi-not');
    await t.tap(find.text('Tell the parent'));
    await t.pumpAndSettle();
    expect(no, ['u2 Not in the school’s bank account']);
    expect(find.text('5 things need you'), findsOneWidget);

    // A swipe down closes it
    await t.dragFrom(const Offset(200, 200), const Offset(0, 400));
    await t.pumpAndSettle();
    expect(find.byType(AiStory), findsNothing);

    // Each on their own page
    for (final role in names.keys) {
      await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: role, first: got()), 'tells-$role', size: const Size(390, 1900));
    }

    // Who takes the lessons
    await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: 'hr', first: got()), 'cover-page');
    await t.tap(find.text('Lessons without a teacher'));
    await t.pumpAndSettle();
    await look('cover');
    expect(find.text('Approve and tell 2'), findsOneWidget);
    await t.tap(find.text('Devika Rao'));
    await t.pumpAndSettle();
    await look('cover-choose');
    await t.tap(find.text('Lila Das').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Approve and tell 1'));
    await t.pumpAndSettle();
    expect([for (final c in covers!) '${c['class']} ${c['period']} ${c['email']}'], ['5 1 lila@x', '6 3 lila@x']);
    await tapMid(t, find.text('A teacher is away'));
    await t.pumpAndSettle();
    await t.tap(find.text('Is here'));
    await t.pumpAndSettle();
    expect(out, isEmpty);
    await look('cover-none');
    await t.tap(find.text('Who is away?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ravi Kumar'));
    await t.pumpAndSettle();
    expect(find.text('Class 8 B'), findsOneWidget);

    // Large letters, a tablet, and playing by itself
    await t.pumpWidget(const SizedBox());
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await shot(t, AiStory(people: [(person: {'role': 'academic', 'name': 'Ira'}, slides: slidesOf(tells[4]))], jobs: const [], onJob: (_, _) async => const []), 'story-large');
    t.platformDispatcher.clearTextScaleFactorTestValue();
    await shot(t, AiStory(key: UniqueKey(), people: [(person: {'role': 'transport', 'name': 'Dev'}, slides: slidesOf(tells[5]))], jobs: const [], onJob: (_, _) async => const []), 'story-tablet', size: const Size(1024, 1366));
    playStories = true;
    t.view.physicalSize = const Size(1170, 2532);
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: AiStory(key: UniqueKey(), people: [(person: {'role': 'accountant', 'name': 'Arjun'}, slides: slidesOf(tells[1]))], jobs: const [], onJob: (_, _) async => const [])));
    await t.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/story-moving.png'));
    final hold = await t.startGesture(const Offset(320, 250));
    await t.pump(const Duration(seconds: 9));
    expect(say('came in yesterday'), findsOneWidget); // held
    await hold.up();
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(say('came in yesterday'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 1));
    expect(say('74% of families'), findsOneWidget);
    await t.pump(const Duration(seconds: 7));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Nothing needs you'), findsOneWidget);
  });

  testWidgets('AI staff: the school’s email', skip: !preview, (t) async {
    String day(int n) => DateTime.now().add(Duration(days: n)).toIso8601String().substring(0, 10);
    String at(int n) => DateTime.now().subtract(Duration(days: n)).toUtc().toIso8601String();
    final was = (aiHistory, aiBrief, aiEmployeeJobs, schoolMail, readMail, moveMail, mailAddress, addMailDay);
    addTearDown(() {
      aiHistory = was.$1;
      aiBrief = was.$2;
      aiEmployeeJobs = was.$3;
      schoolMail = was.$4;
      readMail = was.$5;
      moveMail = was.$6;
      mailAddress = was.$7;
      addMailDay = was.$8;
    });
    final got = <String, dynamic>{
      'premium': true,
      'staff': [
        {'role': 'accountant', 'name': 'Arjun', 'price': 3000, 'status': 'working'},
        {'role': 'office', 'name': 'Rohan', 'price': 2500, 'status': 'working'},
      ],
      'jobs': [],
    };
    var box = <String, dynamic>{
      'admin': true,
      'ready': false,
      'mails': [
        {'id': 'm1', 'role': 'office', 'kind': 'notice', 'from': 'CBSE Academics', 'email': 'noreply@cbse.gov.in', 'confirmed': true, 'title': 'Send the list of candidates for Class 10 and 12', 'todo': 'Upload the list on the CBSE portal, with the fee for each candidate.', 'due': day(5), 'files': 1, 'at': at(0)},
        {'id': 'm2', 'role': 'office', 'kind': 'notice', 'from': 'District Education Office', 'email': 'deo.ambala@hry.nic.in', 'confirmed': false, 'title': 'Fire safety certificate to be renewed', 'todo': 'Send a copy of the new certificate.', 'due': day(24), 'files': 0, 'at': at(1)},
        {'id': 'm4', 'role': null, 'kind': 'other', 'from': 'Sunita Rani', 'email': 'sunita@example.com', 'confirmed': true, 'title': 'Asking about admission to Class 3', 'todo': 'Reply with the fees and a time to visit.', 'files': 0, 'at': at(0)},
        {'id': 'm5', 'role': null, 'kind': 'junk', 'from': 'Smart Boards India', 'email': 'offers@example.com', 'confirmed': true, 'title': '50% off smart boards', 'todo': '', 'files': 0, 'at': at(2)},
      ],
      'done': [{'id': 'm0', 'role': 'office', 'job': 'notice', 'title': 'Winter timings for all schools', 'by': 'Asha Verma', 'at': at(1)}],
    };
    aiEmployeeJobs = (_) async => got;
    aiHistory = (_, _) async => {'since': at(9), 'month': {}, 'done': []};
    aiBrief = (_, [_]) async => [];
    schoolMail = (_) async => box;
    readMail = (id) async => id == 'm1' ? {'body': 'Dear Principal,\n\nPlease find the circular attached.', 'files': [{'name': 'Circular-88-2026.pdf', 'path': 'a'}]} : {'body': 'Hello, I want to know about admission of my daughter in Class 3.', 'files': []};
    final moved = <String>[], days = <String>[];
    moveMail = (id, to) async => moved.add('$id $to');
    addMailDay = (_, title, on, _) async => days.add(on);
    mailAddress = (_, _) async => 'fox-3f9a1c2e@godview.in';
    Future<void> look(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
    final app = sample('owner', plan: 'premium');

    await shot(t, EmployeeScreen(app: app), 'mail-cards');
    await tapMid(t, find.text('Sort email'));
    await t.pumpAndSettle();
    await t.tap(find.text('Review email'));
    await t.pumpAndSettle();
    await t.tap(find.text('Junk (1), deleted after 7 days'));
    await t.pumpAndSettle();
    await look('mail-sort');
    await t.tap(find.text('Asking about admission to Class 3'));
    await t.pumpAndSettle();
    await look('mail-unsorted');
    await t.tap(find.text('Give to Rohan, Admin head'));
    await t.pumpAndSettle();
    expect(moved, ['m4 office']);

    await t.tap(find.text('Team'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Connections'));
    await t.pumpAndSettle();
    await t.tap(find.text('School email'));
    await t.pumpAndSettle();
    await look('mail-start');
    await t.tap(find.text('Get the school’s address'));
    await t.pumpAndSettle();
    await look('mail-step1');
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(find.text('Skip, not Gmail'), findsOneWidget);
    box = {...box, 'address': 'fox-3f9a1c2e@godview.in', 'code': '482913075', 'code_for': 'office@fox.edu.in', 'ready': true};
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(find.text('482913075'), findsOneWidget);
    await look('mail-step2');
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await look('mail-step3');
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();

    await shot(t, AiPersonScreen(key: UniqueKey(), app: app, role: 'office', first: got), 'mail-office', size: const Size(390, 1500));
    expect(find.textContaining('done by Asha Verma'), findsOneWidget);
    await t.tap(find.text('Fire safety certificate to be renewed'));
    await t.pumpAndSettle();
    expect(find.textContaining('couldn’t confirm'), findsOneWidget);
    await look('mail-unsure');
    await t.tap(find.text('Not for Rohan'));
    await t.pumpAndSettle();
    await t.tap(find.text('Send the list of candidates for Class 10 and 12'));
    await t.pumpAndSettle();
    await look('mail-one');
    await t.tap(find.textContaining('to the calendar'));
    await t.pumpAndSettle();
    expect(moved, ['m4 office', 'm2 sort', 'm1 done']);
    expect(days, [day(5)]);
  });

  testWidgets('visitors and signing in (receptionist)', skip: !preview, (t) async {
    await shot(t, VisitorsScreen(app: sample('receptionist')), 'visitors');
    await t.tap(find.text('Sign in a visitor'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/visitors-add.png'));
  });

  testWidgets('home customised: half width, pinned (owner)', skip: !preview, (t) async {
    final app = sample('owner');
    final old = layout.fetchHomeLayout;
    addTearDown(() => layout.fetchHomeLayout = old);
    layout.fetchHomeLayout = (_) async => {'order': <String>[], 'hidden': <String>[], 'pinned': ['strength'], 'sizes': {'strength': 'small', 'rings': 'small', 'fees-month': 'small', 'fees-week': 'small', 'payments': 'small', 'staff': 'small', 'fleet': 'small'}, 'at': DateTime.now().millisecondsSinceEpoch + 9999};
    await shot(t, AppScope(state: app, child: const Shell()), 'cards-custom', size: const Size(390, 3000));
    await t.ensureVisible(find.text('Customise Home'));
    await t.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await t.pumpAndSettle();
    await t.tap(find.text('Customise Home'));
    await t.pumpAndSettle();
    expect(find.text('Half width'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/customise.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('awards and handed-in homework', skip: !preview, (t) async {
    final app = sample('teacher')..classTeacherOf = [{'class': '4', 'section': 'A'}];
    await shot(t, StudentProfile(student: app.students!.first, app: app), 'profile-awards', size: const Size(390, 1500));
    await t.tap(find.text('Awards'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/award-add.png'));
    await t.pumpWidget(const SizedBox());
    await shot(t, AppScope(state: app, child: const Shell()), 'homework-pre2');
    await openVia(t, 'Homework');
    await t.dragFrom(const Offset(195, 480), const Offset(0, -260));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('handed in').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Not yet').hitTestable().first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/homework-handins.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('syllabus (teacher) and posting', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('teacher'), child: const Shell()), 'syllabus-start');
    await openVia(t, 'Syllabus');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('4 · A').first);
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/syllabus.png'));
    await t.tap(find.text('Post syllabus'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/syllabus-post.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('students: add and edit (owner)', skip: !preview, (t) async {
    api.listRoutes = (_) async => [
          {'id': 'r1', 'name': 'Route 1 · Mullana', 'stops': [{'id': 'b1', 'name': 'Mandi Mulana'}, {'id': 'b2', 'name': 'Bus stand'}, {'id': 'b3', 'name': 'Gurudwara chowk'}]},
          {'id': 'r2', 'name': 'Route 2 · Barara', 'stops': [{'id': 'b4', 'name': 'Barara market'}]},
        ];
    final app = sample('owner');
    await shot(t, StudentForm(app: app), 'student-add');
    await t.tap(find.text('Date of birth'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/date-picker.png'));
    await t.tap(find.text('Cancel').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Riya Sharma');
    await t.tap(find.text('Girl'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/student-add-filled.png'));
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await t.tap(find.text('Grade 4'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/student-add-class.png'));
    await t.tap(find.text('Collect it later'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(2), '98765');
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/student-add-family.png'));
    await t.enterText(find.byType(TextField).at(2), '9876543210');
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await t.tap(find.text('School bus'));
    await t.pumpAndSettle();
    await t.tap(find.text('Route 1 · Mullana'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bus stand'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/student-add-bus.png'));
    await t.pumpWidget(const SizedBox());
    await shot(t, StudentForm(app: app, student: app.students![3]), 'student-edit');
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/student-edit-admission.png'));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('splash: the logo animation', skip: !preview, (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: const LogoSplash(text: 'Checking access…')));
    var at = 0;
    for (final ms in [0, 250, 500, 700, 900, 1500, 2300, 3700, 5300, 5550]) {
      await t.pump(Duration(milliseconds: ms - at));
      at = ms;
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/splash-${ms.toString().padLeft(4, '0')}.png'));
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('loading: the spinning logo', skip: !preview, (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: const Scaffold(backgroundColor: C.appBg, body: Center(child: Loader()))));
    var at = 0;
    for (final ms in [0, 700, 1000, 1400, 2480, 2550, 2800]) {
      await t.pump(Duration(milliseconds: ms - at));
      at = ms;
      await expectLater(find.byType(Loader), matchesGoldenFile('goldens/loader-${ms.toString().padLeft(4, '0')}.png'));
    }
    // Still, for people who ask for less motion
    await t.pumpWidget(MaterialApp(home: MediaQuery(data: const MediaQueryData(disableAnimations: true), child: Center(child: Loader(key: UniqueKey())))));
    await t.pumpAndSettle();
    expect(find.byType(Loader), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('welcome', skip: !preview, (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: godviewTheme(), home: Welcome(onSignIn: () {}, error: '')));
    var at = 0;
    for (final ms in [0, 350, 700, 1400]) {
      await t.pump(Duration(milliseconds: ms - at));
      at = ms;
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/welcome-${ms.toString().padLeft(4, '0')}.png'));
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('tab bar: the bubble moving', skip: !preview, (t) async {
    await shot(t, AppScope(state: sample('owner'), child: const Shell()), 'tabbar-home');
    await t.tap(find.bySemanticsLabel('Messages'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tabbar-moving.png'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tabbar-messages.png'));
    await t.pumpWidget(const SizedBox());
  });
}

class _OfflineApi extends _WaitingApi {
  @override
  Future<List<DbRow>> requests() async => throw const SocketException('offline');
}

class _WaitingApi extends SignupApi {
  _WaitingApi({this.done = false, this.classes = false});
  final bool done, classes;
  String status = 'pending';
  @override
  Future<String?> photo(String userId) async => null;
  @override
  bool isCurrent(String userId) => true;
  @override
  Future<List<DbRow>> requests() async => [
    {'id': 'r1', 'status': status, 'name': 'Neha Gill', if (classes) 'school_classes': [for (final (c, s) in [('Nursery', ['A']), ('KG 1', ['A']), ('1', ['A', 'B']), ('2', ['A', 'B']), ('3', ['A', 'B', 'C'])]) {'code': c, 'label': int.tryParse(c) == null ? c : 'Grade $c', 'sections': s}], if (done) ...{'address_proof_type': 'dl', 'education_cert_path': 'z', 'dob': '1992-04-03', 'joining_date': '2026-04-01', 'qualification': 'B.Ed.', 'emergency_name': 'Sunita', 'emergency_phone': '98111'}, 'school_name': 'Demo Public School', 'designation': 'Teacher', 'needs_kyc': true, 'id_proof_path': 'x', 'address_proof_path': 'y'},
  ];
}

class _Picker extends ImagePickerPlatform {
  _Picker(this.bytes);
  final Uint8List bytes;

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async => XFile.fromData(bytes);
}
