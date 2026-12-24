import 'dart:async';

import 'package:intl/intl.dart';

import 'api.dart';
import 'models.dart';

// The school's AI employee, as on the web (frontend/src/data/aiEmployee.js):
// the words for her jobs. What each one covers is decided in the database
// (supabase/migrations/20261231080000_ai_employee.sql).
final _n = NumberFormat.decimalPattern('en_IN');
String _some(num x, String one, String many) => '${_n.format(x)} ${x == 1 ? one : many}';

class AiJob {
  const AiJob(this.title, this.pic, this.line, this.done, [this.body]);
  final String title, pic;
  final String Function(DbRow job) line;
  final String Function(num count) done;
  final String Function(String school)? body; // null: a reminder to staff, with no words to change
}

final aiJobs = <String, AiJob>{
  'fees': AiJob(
    'Fee reminders',
    'rupee',
    (j) => '${_some(j['count'] as num, 'student’s fees are', 'students’ fees are')} overdue · ₹${_n.format(j['rupees'] ?? 0)}',
    (c) => 'Fee reminder to ${_some(c, 'family', 'families')}',
    (school) => 'Dear parent, a gentle reminder that some school fees are overdue. You can see the amount and pay under Fees in the app. If you have already paid, please ignore this message.\n\nThank you,\n$school',
  ),
  'absent': AiJob(
    'Ask why they’re away',
    'speech-balloon',
    (j) => '${_some(j['count'] as num, 'child is', 'children are')} absent with no word from home',
    (c) => 'Asked ${_some(c, 'family', 'families')} about an absence',
    (school) => 'Dear parent, your child was marked absent today. Please reply here with the reason, so we can note it.\n\nThank you,\n$school',
  ),
  'attendance': AiJob(
    'Attendance reminders',
    'attendance',
    (j) => '${_some(j['count'] as num, 'class isn’t', 'classes aren’t')} marked yet',
    (c) => 'Attendance reminder for ${_some(c, 'class', 'classes')}',
  ),
};

String cleanName(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
// As the database checks it: 2 to 20 characters, no digits or symbols.
bool goodName(String s) => RegExp(r'^[^\x00-\x1f\d<>@/:]{2,20}$').hasMatch(cleanName(s));

// Swappable so previews (test/preview_test.dart) can show sample data.
Future<DbRow> Function(String schoolId) aiEmployeeJobs = (schoolId) async => DbRow.from(await db.rpc('ai_employee_jobs', params: {'p_school': schoolId}) as Map);

Future<void> Function(String schoolId, String job, List<String>? students, String? body) runAiJob = (schoolId, job, students, body) async {
  final r = await db.rpc('ai_employee_run', params: {'p_school': schoolId, 'p_job': job, 'p_students': students, 'p_body': body}) as Map;
  if (r['batch'] != null) unawaited(db.functions.invoke('push-message', body: {'batch': r['batch']}).then((_) {}, onError: (_) {}));
};

Future<String> Function(String schoolId, String name) nameAiEmployee = (schoolId, name) async => await db.rpc('name_ai_employee', params: {'p_school': schoolId, 'p_name': name}) as String;
