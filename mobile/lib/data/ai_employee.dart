import 'dart:async';

import 'package:intl/intl.dart';

import 'api.dart';
import 'models.dart';

// The AI staff's words, as on the web (frontend/src/data/aiEmployee.js): the
// seven roles and their jobs. Who can be hired, the prices and who each job is
// for are decided in the database
// (supabase/migrations/20261231090000_ai_staff.sql).
final _n = NumberFormat.decimalPattern('en_IN');
String _some(num x, String one, String many) => '${_n.format(x)} ${x == 1 ? one : many}';
String _families(num c) => _some(c, 'family', 'families');
String monthly(num price) => '₹${_n.format(price)}/month';

class AiRole {
  const AiRole(this.title, this.pic, this.does);
  final String title, pic;
  final List<String> does; // their two jobs, as the hiring sheet says them
}

const aiRoles = <String, AiRole>{
  'receptionist': AiRole('Receptionist', 'woman', ['Asks why a child is away', 'Signs out forgotten visitors']),
  'accountant': AiRole('Accountant', 'rupee', ['Reminds about overdue fees', 'Says when fees are due soon']),
  'hr': AiRole('HR manager', 'staff-checkin', ['Notices who hasn’t checked in', 'Wishes staff on their birthday']),
  'admissions': AiRole('Admissions officer', 'admission', ['Follows up enquiries on WhatsApp', 'Welcomes new families']),
  'academic': AiRole('Academic coordinator', 'books', ['Chases unmarked attendance', 'Chases missing homework']),
  'exam': AiRole('Exam coordinator', 'datesheet', ['Reminds families before exams', 'Chases marks not entered']),
  'relations': AiRole('Parent relations officer', 'speech-balloon', ['Wishes children on their birthday', 'Chases replies parents wait for']),
};

class AiJob {
  const AiJob(this.title, this.pic, this.line, this.done, [this.body]);
  final String title, pic;
  final String Function(DbRow job) line;
  final String Function(num count) done;
  final String Function(String school)? body; // the words, when there are any to change
}

String _thanks(String school) => '\n\nThank you,\n$school';
String Function(DbRow) _line(String one, String many) => (j) => _some(j['count'] as num, one, many);

final aiJobs = <String, AiJob>{
  'absent': AiJob('Ask why they’re away', 'speech-balloon', _line('child is absent with no word from home', 'children are absent with no word from home'), (c) => 'Asked ${_families(c)} about an absence', (school) => 'Dear parent, your child was marked absent today. Please reply here with the reason, so we can note it.${_thanks(school)}'),
  'visitors': AiJob('Sign out visitors', 'id-card', _line('visitor never signed out', 'visitors never signed out'), (c) => 'Signed out ${_some(c, 'visitor', 'visitors')}'),
  'fees': AiJob('Overdue fees', 'rupee', (j) => '${_some(j['count'] as num, 'student', 'students')} · ₹${_n.format(j['rupees'] ?? 0)}', (c) => 'Fee reminder to ${_families(c)}', (school) => 'Dear parent, a gentle reminder that some school fees are overdue. You can see the amount and pay under Fees in the app. If you have already paid, please ignore this message.${_thanks(school)}'),
  'due': AiJob('Fees due soon', 'calendar', (j) => '${_some(j['count'] as num, 'student', 'students')} in the next 5 days · ₹${_n.format(j['rupees'] ?? 0)}', (c) => 'Told ${_families(c)} fees are due soon', (school) => 'Dear parent, the next school fee is due in a few days. You can see the amount and pay under Fees in the app.${_thanks(school)}'),
  'checkin': AiJob('Not checked in', 'staff-checkin', _line('staff member hasn’t checked in today', 'staff haven’t checked in today'), (c) => 'Check-in reminder to ${_n.format(c)} staff'),
  'wishes': AiJob('Staff birthdays', 'cake', _line('staff birthday today', 'staff birthdays today'), (c) => 'Birthday wishes to ${_n.format(c)} staff'),
  'enquiries': AiJob('Enquiries to follow up', 'telephone', _line('family is waiting to hear from you', 'families are waiting to hear from you'), (c) => 'Followed up ${_some(c, 'enquiry', 'enquiries')}', (school) => 'Hello, this is $school. Thank you for asking about admission. Would you like to visit the school, or do you have any questions?'),
  'welcome': AiJob('Welcome new families', 'backpack', _line('child joined this week', 'children joined this week'), (c) => 'Welcomed ${_families(c)}', (school) => 'Dear parent, welcome to $school! Attendance, homework and fees are all in this app, and you can write to us here any time.'),
  'attendance': AiJob('Attendance not marked', 'attendance', _line('class teacher to remind', 'class teachers to remind'), (c) => 'Attendance reminder to ${_some(c, 'teacher', 'teachers')}'),
  'homework': AiJob('No homework yet', 'books', _line('class teacher to remind', 'class teachers to remind'), (c) => 'Homework reminder to ${_some(c, 'teacher', 'teachers')}'),
  'exams': AiJob('Exams coming up', 'datesheet', _line('student has an exam in the next 3 days', 'students have an exam in the next 3 days'), (c) => 'Exam reminder to ${_families(c)}', (school) => 'Dear parent, your child has an exam in the next few days. The dates and subjects are in the datesheet in the app. We wish them all the best!${_thanks(school)}'),
  'marks': AiJob('Marks not entered', 'results', _line('class teacher to remind', 'class teachers to remind'), (c) => 'Marks reminder to ${_some(c, 'teacher', 'teachers')}'),
  'birthdays': AiJob('Birthday wishes', 'cake', _line('child’s birthday is today', 'children’s birthdays are today'), (c) => 'Birthday wishes to ${_families(c)}', (school) => 'Happy birthday to your child! Everyone at $school wishes them a wonderful year ahead.'),
  'replies': AiJob('Parents waiting for a reply', 'speech-balloon', _line('class teacher to remind', 'class teachers to remind'), (c) => 'Reply reminder to ${_some(c, 'teacher', 'teachers')}'),
};

// What the last button says, by who the job reaches
String approveWords(String kind, int count) => switch (kind) {
  'parents' => 'Approve and send to ${_n.format(count)}',
  'staff' => 'Approve and notify ${_n.format(count)}',
  'visitors' => 'Sign out ${_n.format(count)}',
  _ => 'Mark ${_n.format(count)} as contacted',
};

String cleanName(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
// As the database checks it: 2 to 20 characters, no digits or symbols.
bool goodName(String s) => RegExp(r'^[^\x00-\x1f\d<>@/:]{2,20}$').hasMatch(cleanName(s));

// Swappable so previews (test/preview_test.dart) can show sample data.
Future<DbRow> Function(String schoolId) aiEmployeeJobs = (schoolId) async => DbRow.from(await db.rpc('ai_employee_jobs', params: {'p_school': schoolId}) as Map);

Future<void> Function(String schoolId, String job, List<String> ids, String? body) runAiJob = (schoolId, job, ids, body) async {
  final r = await db.rpc('ai_staff_run', params: {'p_school': schoolId, 'p_job': job, 'p_ids': ids, 'p_body': body}) as Map;
  if (r['batch'] != null) unawaited(db.functions.invoke('push-message', body: {'batch': r['batch']}).then((_) {}, onError: (_) {}));
};

Future<void> Function(String schoolId, String role, String name, int price) hireAi = (schoolId, role, name, price) async =>
    await db.rpc('ai_hire', params: {'p_school': schoolId, 'p_role': role, 'p_name': name, 'p_price': price});

Future<String> Function(String schoolId, String role, String name) nameAi = (schoolId, role, name) async =>
    await db.rpc('ai_rename', params: {'p_school': schoolId, 'p_role': role, 'p_name': name}) as String;

Future<void> Function(String schoolId, String role) letGoAi = (schoolId, role) async => await db.rpc('ai_let_go', params: {'p_school': schoolId, 'p_role': role});
