import 'dart:async';

import 'package:intl/intl.dart';

import 'api.dart';
import 'models.dart';

// The AI staff's words, as on the web (frontend/src/data/aiEmployee.js): the
// seven roles and their jobs. Who can be hired, the prices and who each job is
// for are decided in the database
// (supabase/migrations/20261231100000_ai_roles.sql).
final _n = NumberFormat.decimalPattern('en_IN');
String _some(num x, String one, String many) => '${_n.format(x)} ${x == 1 ? one : many}';
String _families(num c) => _some(c, 'family', 'families');
String monthly(num price) => '₹${_n.format(price)}/month';

class AiRole {
  const AiRole(this.title, this.pic, this.about, this.does, {this.photo = false, this.film = false, this.focus = 0.35});
  final String title, pic, about; // about: the one line under their title
  final Map<String, String> does; // their jobs, as their page says them
  // photo: assets/employee/<role>.jpg and <role>-face.jpg are there; film: so
  // is godview.in/staff/<role>.mp4. The receptionist has Goddess's clips.
  final bool photo, film;
  final double focus; // how far across the picture to look, 0 to 1
}

const aiRoles = <String, AiRole>{
  'receptionist': AiRole('Receptionist', 'woman', 'Looks after parents and visitors', {'absent': 'Asks why a child is away', 'visitors': 'Signs out forgotten visitors', 'replies': 'Chases replies parents wait for', 'birthdays': 'Wishes children on their birthday'}),
  'accountant': AiRole('Accountant', 'rupee', 'Gets fees paid on time', {'fees': 'Reminds about overdue fees', 'due': 'Says when fees are due soon'}, photo: true, film: true, focus: 0.48),
  'hr': AiRole('HR manager', 'staff-checkin', 'Looks after your staff', {'checkin': 'Notices who hasn’t checked in', 'wishes': 'Wishes staff on their birthday'}),
  'admissions': AiRole('Admissions officer', 'admission', 'Turns enquiries into admissions', {'enquiries': 'Follows up enquiries on WhatsApp', 'welcome': 'Welcomes new families'}),
  'academic': AiRole('Exam coordinator', 'books', 'Keeps exams and classwork on track', {'exams': 'Reminds families before exams', 'marks': 'Chases marks not entered', 'attendance': 'Chases unmarked attendance', 'homework': 'Chases missing homework'}),
  'transport': AiRole('Transport head', 'school-bus', 'Keeps buses and stops in order', {'papers': 'Warns before bus papers run out', 'stops': 'Finds bus children with no stop'}),
  'sales': AiRole('Sales & canvassing', 'loudspeaker', 'Brings in new families', {'winback': 'Wins back enquiries that went quiet', 'referrals': 'Asks happy parents to recommend you'}),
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
  'papers': AiJob('Bus papers running out', 'school-bus', _line('bus has papers ending within 30 days', 'buses have papers ending within 30 days'), (c) => 'Told ${_some(c, 'driver', 'drivers')} about bus papers', (school) => 'Hello, this is $school. Some papers for your bus have ended or are about to. Please bring them to the office so we can renew them.'),
  'stops': AiJob('No bus stop yet', 'house', _line('child takes the bus but has no stop', 'children take the bus but have no stop'), (c) => 'Asked ${_families(c)} for their bus stop', (school) => 'Dear parent, your child takes the school bus, but we don’t have their pick-up point yet. Please reply here with the stop nearest your home.${_thanks(school)}'),
  'winback': AiJob('Win back old enquiries', 'telephone', _line('family asked and then went quiet', 'families asked and then went quiet'), (c) => 'Wrote again to ${_families(c)}', (school) => 'Hello, this is $school. You asked us about admission some time ago. If you are still looking for a school, we would love to show you around. Would a visit this week suit you?'),
  'referrals': AiJob('Ask for recommendations', 'loudspeaker', _line('happy family to ask', 'happy families to ask'), (c) => 'Asked ${_families(c)} to recommend the school', (school) => 'Dear parent, thank you for being part of $school. If friends or neighbours are looking for a school for their child, please tell them about us, or share their number here and we will call them.${_thanks(school)}'),
};

// What came of a job, once something did
String cameOf(DbRow d) {
  final good = d['good'] as num? ?? 0;
  if (good == 0) return '';
  return switch (d['job']) {
    'fees' || 'due' => '${_n.format(good)} paid since, ₹${_n.format(d['rupees'] ?? 0)}',
    'enquiries' || 'winback' => '${_n.format(good)} registered since',
    'checkin' => '${_n.format(good)} checked in after',
    _ => '${_n.format(good)} replied',
  };
}

// The month in up to three figures: (figure, words)
List<(String, String)> monthFigures(Map m) => [
  for (final (k, sign, one, many) in const [
    ('done', '', 'task done', 'tasks done'),
    ('people', '', 'person reached', 'people reached'),
    ('paid', '₹', 'paid after reminders', 'paid after reminders'),
    ('registered', '', 'registered since', 'registered since'),
    ('replied', '', 'parent replied', 'parents replied'),
    ('arrived', '', 'checked in after', 'checked in after'),
  ])
    if ((m[k] as num? ?? 0) > 0) ('$sign${_n.format(m[k])}', m[k] == 1 ? one : many),
].take(3).toList();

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

// One of them: since when, this month, and what was done with what came of it
Future<DbRow> Function(String schoolId, String role) aiHistory = (schoolId, role) async => DbRow.from(await db.rpc('ai_history', params: {'p_school': schoolId, 'p_role': role}) as Map);

Future<void> Function(String schoolId, String job, List<String> ids, String? body) runAiJob = (schoolId, job, ids, body) async {
  final r = await db.rpc('ai_staff_run', params: {'p_school': schoolId, 'p_job': job, 'p_ids': ids, 'p_body': body}) as Map;
  if (r['batch'] != null) unawaited(db.functions.invoke('push-message', body: {'batch': r['batch']}).then((_) {}, onError: (_) {}));
};

Future<void> Function(String schoolId, String role, String name, int price) hireAi = (schoolId, role, name, price) async =>
    await db.rpc('ai_hire', params: {'p_school': schoolId, 'p_role': role, 'p_name': name, 'p_price': price});

Future<String> Function(String schoolId, String role, String name) nameAi = (schoolId, role, name) async =>
    await db.rpc('ai_rename', params: {'p_school': schoolId, 'p_role': role, 'p_name': name}) as String;

Future<void> Function(String schoolId, String role) letGoAi = (schoolId, role) async => await db.rpc('ai_let_go', params: {'p_school': schoolId, 'p_role': role});
