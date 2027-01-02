import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions, SignedUrlSuccess;

import 'api.dart';
import 'models.dart';

// The AI staff's words, as on the web (frontend/src/data/aiEmployee.js): the
// eight roles and their jobs. Who can be hired, the prices and who each job is
// for are decided in the database
// (supabase/migrations/20261231100000_ai_roles.sql).
final _n = NumberFormat.decimalPattern('en_IN');
String _some(num x, String one, String many) => '${_n.format(x)} ${x == 1 ? one : many}';
String _families(num c) => _some(c, 'family', 'families');
String monthly(num price) => '₹${_n.format(price)}/month';

class AiRole {
  const AiRole(this.title, this.about, this.does, [this.pic]);
  final String title, about; // about: the one line under their title
  final Map<String, String> does; // their jobs, as their page says them
  final String? pic; // until there is a portrait
}

const aiRoles = <String, AiRole>{
  'receptionist': AiRole('Receptionist', 'Looks after parents and visitors', {'absent': 'Asks why a child is away', 'away': 'Lists who to call after 3 days away', 'replies': 'Chases replies parents wait for', 'visitors': 'Signs out forgotten visitors', 'birthdays': 'Wishes children on their birthday', 'report': 'Reports how fast parents get an answer'}),
  'accountant': AiRole('Accountant', 'Gets fees paid on time', {'upi': 'Checks UPI payments parents report', 'fees': 'Reminds about overdue fees', 'owed': 'Lists who to call about old dues', 'due': 'Says when fees are due soon', 'mail': 'Collects statements and bills from email', 'report': 'Reports what came in and what is due'}),
  'hr': AiRole('HR manager', 'Looks after your staff', {'cover': 'Finds cover when a teacher is away', 'checkin': 'Notices who hasn’t checked in', 'details': 'Finds gaps in staff records', 'wishes': 'Wishes staff on their birthday', 'report': 'Reports who comes on time'}),
  'admissions': AiRole('Admissions officer', 'Turns enquiries into admissions', {'enquiries': 'Follows up enquiries on WhatsApp', 'tests': 'Reminds families before a test', 'forms': 'Asks for missing admission papers', 'welcome': 'Welcomes new families', 'report': 'Reports seats filled and left'}),
  'academic': AiRole('Academics head', 'Keeps exams and classwork on track', {'exams': 'Reminds families before exams', 'low': 'Warns families below 75% attendance', 'fell': 'Spots children whose marks fell', 'marks': 'Chases marks not entered', 'attendance': 'Chases unmarked attendance', 'homework': 'Chases missing homework', 'report': 'Reports attendance and homework'}),
  'transport': AiRole('Transport head', 'Keeps buses and stops in order', {'papers': 'Warns before bus papers run out', 'stops': 'Finds bus children with no stop', 'report': 'Reports how full the buses are'}),
  'sales': AiRole('Sales & canvassing', 'Brings in new families', {'calls': 'Lists new parents to call', 'canvass': 'Follows up your canvassing list', 'winback': 'Wins back enquiries that went quiet', 'referrals': 'Asks happy parents to recommend you', 'funnel': 'Builds your admissions funnel', 'leads': 'Reports new positive leads'}),
  'office': AiRole('Admin head', 'Keeps the paperwork in order', {'docs': 'Finds missing student documents', 'renew': 'Warns before school papers run out', 'cbse': 'Checks CBSE for new circulars', 'mail': 'Reads notices in the school’s email', 'report': 'Reports what is still missing'}, 'certificate'),
};

// What they watch rather than get ready: on their page as a report. Its picture
const aiWatch = <String, String>{'report': 'results', 'funnel': 'results', 'leads': 'flag', 'renew': 'certificate', 'cbse': 'loudspeaker', 'mail': 'email'};

// What Gmail is asked to forward to begin with; braces mean "any of these"
const mailSearch = '{from:gov.in from:nic.in subject:statement}';

class AiJob {
  const AiJob(this.title, this.pic, this.line, this.done, [this.body]) : say = null, results = const {};
  // Calls: someone here phones them. say: the words to start with; results: how
  // a call can go
  const AiJob.calls(this.title, this.pic, this.line, this.done, this.say, this.results) : body = null;
  final String title, pic;
  final String Function(DbRow job) line;
  final String Function(num count) done;
  final String Function(String school)? body, say; // body: the words, when there are any to change
  final Map<String, String> results;
}

String _thanks(String school) => '\n\nThank you,\n$school';
String Function(DbRow) _line(String one, String many) => (j) => _some(j['count'] as num, one, many);

const _went = {'good': 'Interested', 'later': 'Later', 'missed': 'No answer', 'no': 'Said no'};

final aiJobs = <String, AiJob>{
  'calls': AiJob.calls('New parents to call', 'telephone', _line('family to call today', 'families to call today'), (c) => 'Called ${_families(c)}', (school) => 'Hello, this is $school. You asked about admission. Can I answer any questions, or book a visit for you?', _went),
  'canvass': AiJob.calls('Your canvassing list', 'memo', _line('family to call today', 'families to call today'), (c) => 'Called ${_families(c)} from your list', (school) => 'Hello, this is $school. Admissions are open for the new session. Are you looking for a school for your child?', _went),
  'owed': AiJob.calls('Old dues to call about', 'telephone', (j) => '${_families(j['count'] as num)} to call · ₹${_n.format(j['rupees'] ?? 0)}', (c) => 'Called ${_families(c)} about old dues', (school) => 'Hello, this is $school. Some school fees have been due for over two months. When would it suit you to pay?', const {'good': 'Will pay', 'later': 'Later', 'missed': 'No answer'}),
  'away': AiJob.calls('Away for 3 days', 'telephone', _line('family to call today', 'families to call today'), (c) => 'Called ${_families(c)} about a long absence', (school) => 'Hello, this is $school. Your child has been away for three days. Is everything all right?', const {'good': 'Spoke to them', 'later': 'Later', 'missed': 'No answer'}),
  // Each one decided on its own (screens/ai_check.dart)
  'upi': AiJob('UPI payments to check', 'rupee', (j) => '${_some(j['count'] as num, 'payment', 'payments')} · ₹${_n.format(j['rupees'] ?? 0)}', (c) => 'Checked ${_some(c, 'UPI payment', 'UPI payments')}'),
  'cover': AiJob('Lessons without a teacher', 'teacher', _line('lesson today needs someone', 'lessons today need someone'), (c) => 'Found cover for ${_some(c, 'lesson', 'lessons')}'),
  'fell': AiJob('Marks that fell', 'results', _line('child is down 10 points', 'children are down 10 points'), (c) => 'Wrote to ${_families(c)} about marks', (school) => 'Dear parent, your child’s marks came down in the last exam. You can see them under Results in the app. Please talk to them about it, and write to us here if something is making school hard. We will help them catch up.${_thanks(school)}'),
  'low': AiJob('Attendance below 75%', 'attendance', _line('child is below 75%', 'children are below 75%'), (c) => 'Attendance warning to ${_families(c)}', (school) => 'Dear parent, your child’s attendance over the last two months is below 75%, which the board asks for in the exam classes. Please help them come every day, and tell us here if something is stopping them.${_thanks(school)}'),
  'details': AiJob('Gaps in staff records', 'id-card', _line('staff member to remind', 'staff to remind'), (c) => 'Asked ${_n.format(c)} staff for their details'),
  'tests': AiJob('Tests coming up', 'pencil', _line('child has a test in the next 2 days', 'children have a test in the next 2 days'), (c) => 'Test reminder to ${_families(c)}', (school) => 'Hello, this is $school. A reminder that your child’s admission test is in the next two days. Please come 15 minutes early.'),
  'forms': AiJob('Admission papers missing', 'certificate', _line('registered child has papers missing', 'registered children have papers missing'), (c) => 'Asked ${_families(c)} for admission papers', (school) => 'Hello, this is $school. To finish your child’s admission we still need some papers, such as the birth certificate or Aadhaar card. Please send or bring a copy.'),
  'docs': AiJob('Student documents missing', 'certificate', _line('child has documents missing', 'children have documents missing'), (c) => 'Asked ${_families(c)} for documents', (school) => 'Dear parent, our records are missing a document for your child, such as the birth certificate or Aadhaar card. Please send a copy to the school office this week.${_thanks(school)}'),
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

// Emails dealt with, in the history
const mailJobs = {'notice': 'Dealt with a notice', 'statement': 'Dealt with a bank statement', 'accounts': 'Dealt with an email', 'other': 'Dealt with an email', 'chat': ''};

// What came of a job, once something did
String cameOf(DbRow d) {
  final good = d['good'] as num? ?? 0;
  if (good == 0) return '';
  return switch (d['job']) {
    'fees' || 'due' => '${_n.format(good)} paid since, ₹${_n.format(d['rupees'] ?? 0)}',
    'calls' || 'canvass' => '${_n.format(good)} interested',
    'owed' => '${_n.format(good)} will pay',
    'away' => '${_n.format(good)} spoken to',
    'enquiries' || 'winback' || 'forms' || 'tests' => '${_n.format(good)} registered since',
    'checkin' => '${_n.format(good)} checked in after',
    'upi' => '${_n.format(good)} confirmed',
    _ => '${_n.format(good)} replied',
  };
}

// The month in up to three figures: (figure, words)
List<(String, String)> monthFigures(Map m) => [
  for (final (k, sign, one, many) in const [
    ('called', '', 'call made', 'calls made'),
    ('keen', '', 'interested', 'interested'),
    ('done', '', 'task done', 'tasks done'),
    ('paid', '₹', 'paid after reminders', 'paid after reminders'),
    ('people', '', 'person reached', 'people reached'),
    ('registered', '', 'registered since', 'registered since'),
    ('replied', '', 'parent replied', 'parents replied'),
    ('arrived', '', 'checked in after', 'checked in after'),
  ])
    if ((m[k] as num? ?? 0) > 0) ('$sign${_n.format(m[k])}', m[k] == 1 ? one : many),
].take(3).toList();

// Which of their clips plays next: any but the one that just did
final _random = Random();
int nextClip(int now, int count) {
  if (count < 2) return 1;
  final pick = 1 + _random.nextInt(now > 0 ? count - 1 : count);
  return now > 0 && pick >= now ? pick + 1 : pick;
}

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

Future<void> Function(String schoolId, String job, List<String> ids, String? body, {bool whatsapp}) runAiJob = (schoolId, job, ids, body, {whatsapp = false}) async {
  final r = await db.rpc(whatsapp ? 'wa_job' : 'ai_staff_run', params: {'p_school': schoolId, 'p_job': job, 'p_ids': ids, 'p_body': body}) as Map;
  if (r['batch'] != null) unawaited(db.functions.invoke('push-message', body: {'batch': r['batch']}).then((_) {}, onError: (_) {}));
};

// The jobs they may do by themselves and how each is set, for owners and admins
Future<List<DbRow>> Function(String schoolId) aiAutos = (schoolId) async => List<DbRow>.from(await db.rpc('ai_auto_list', params: {'p_school': schoolId}) as List);
Future<void> Function(String schoolId, DbRow a) setAuto = (schoolId, a) async => await db.rpc('ai_auto_set', params: {
  'p_school': schoolId, 'p_job': a['job'], 'p_on': a['on'], 'p_at': a['at'], 'p_after': a['after'], 'p_every': a['every'], 'p_whatsapp': a['whatsapp'] == true, 'p_body': a['body'],
});

int _mins(String at) => int.parse(at.substring(0, 2)) * 60 + int.parse(at.substring(3, 5));

// "09:30" as "9:30 am"
String autoClock(String at) {
  final h = _mins(at) ~/ 60, m = _mins(at) % 60;
  return '${h % 12 == 0 ? 12 : h % 12}${m == 0 ? '' : ':$m'} ${h < 12 ? 'am' : 'pm'}';
}

// Every half hour there is to choose from
List<String> autoTimes(String early, String late) => [for (var t = _mins(early); t <= _mins(late); t += 30) '${'${t ~/ 60}'.padLeft(2, '0')}:${t % 60 == 0 ? '00' : '30'}'];

// When it goes, in one line
String autoRule(DbRow a) {
  final at = autoClock('${a['at']}');
  String days(Object? n) => n == 1 ? '1 day' : '$n days';
  if (a['everys'] != null) return '$at, from ${days(a['after'])} late, then every ${days(a['every'])}';
  if (a['afters'] != null) return '$at, ${days(a['after'])} before';
  return '$at ${switch (a['days']) { 'school' => 'on school days', 'week' => 'Monday to Saturday', _ => 'every day' }}';
}

// Who it is about now, as the jobs' lines take it
DbRow autoNow(DbRow a) => DbRow.from((a['found'] as Map?)?['${a['after']}'] as Map? ?? a['now'] as Map? ?? const {'count': 0, 'rupees': 0});

// What each of them has to tell: figures, drawings and lists (role: only theirs)
Future<List<DbRow>> Function(String schoolId, [String? role]) aiBrief = (schoolId, [role]) async => List<DbRow>.from(await db.rpc('ai_brief', params: {'p_school': schoolId, 'p_role': role}) as List);

// UPI payments to check, with what is odd about each
Future<List<DbRow>> Function(String schoolId) aiUpi = (schoolId) async => List<DbRow>.from(await db.rpc('ai_upi', params: {'p_school': schoolId}) as List);

// Today's lessons without their teacher and who is free; who is away; who takes them
Future<DbRow> Function(String schoolId) aiCover = (schoolId) async => DbRow.from(await db.rpc('ai_cover', params: {'p_school': schoolId}) as Map);
Future<void> Function(String schoolId, String email, bool away) setAway = (schoolId, email, away) async => await db.rpc('ai_away_set', params: {'p_school': schoolId, 'p_email': email, 'p_away': away});
Future<void> Function(String schoolId, List<Map<String, dynamic>> covers, {bool whatsapp}) setCover = (schoolId, covers, {whatsapp = false}) async => await db.rpc(whatsapp ? 'wa_cover' : 'ai_cover_set', params: {'p_school': schoolId, 'p_covers': covers});

// How a call from their list went: good, later, missed or no
Future<void> Function(String schoolId, String job, String person, String result) callDone = (schoolId, job, person, result) async =>
    await db.rpc('ai_call_done', params: {'p_school': schoolId, 'p_job': job, 'p_person': person, 'p_result': result});

Future<Map> Function(String schoolId, List<Map<String, String>> rows) addCanvassList = (schoolId, rows) async => await db.rpc('add_canvass_list', params: {'p_school': schoolId, 'p_rows': rows}) as Map;

// until: yyyy-MM-dd
Future<void> Function(String schoolId, String? id, String name, String until) saveSchoolPaper = (schoolId, id, name, until) async =>
    id == null ? await db.from('school_papers').insert({'school_id': schoolId, 'name': name, 'until': until}) : await db.from('school_papers').update({'name': name, 'until': until}).eq('id', id);
Future<void> Function(String id) removeSchoolPaper = (id) async => await db.from('school_papers').delete().eq('id', id);

// The school's own email address, what came to it for whom, and one email
Future<DbRow> Function(String schoolId) schoolMail = (schoolId) async => DbRow.from(await db.rpc('ai_mail', params: {'p_school': schoolId}) as Map);
Future<DbRow> Function(String id) readMail = (id) async => DbRow.from(await db.rpc('ai_mail_read', params: {'p_id': id}) as Map);
Future<void> Function(String id, String to) moveMail = (id, to) async => await db.rpc('ai_mail_move', params: {'p_id': id, 'p_to': to});
Future<String?> Function(String schoolId, String what) mailAddress = (schoolId, what) async => await db.rpc('ai_mail_address', params: {'p_school': schoolId, 'p_do': what}) as String?;
Future<String> Function(String path) mailFileUrl = (path) => db.storage.from('school-mail').createSignedUrl(path, 1800);
// day: yyyy-MM-dd. Staff see it, parents don't
Future<void> Function(String schoolId, String title, String day, String note) addMailDay = (schoolId, title, day, note) async =>
    await db.from('calendar_events').insert({'school_id': schoolId, 'title': title.length > 120 ? title.substring(0, 120) : title, 'kind': 'other', 'starts_on': day, 'note': note, 'for_parents': false});

// The school's WhatsApp: who waits for an answer, one chat, and answering it.
// last: the newest message that was seen, so nobody answers past another.
Future<DbRow> Function(String schoolId) schoolChats = (schoolId) async => DbRow.from(await db.rpc('wa_box', params: {'p_school': schoolId}) as Map);
// How many wait, and who wrote last. Null without a number.
Future<DbRow?> Function(String schoolId) waNews = (schoolId) async => switch (await db.rpc('wa_news', params: {'p_school': schoolId})) { final Map r => DbRow.from(r), _ => null };
Future<DbRow> Function(String id) readChat = (id) async {
  final c = DbRow.from(await db.rpc('wa_chat', params: {'p_id': id}) as Map);
  final files = [for (final m in c['messages'] as List) if ((m as Map)['file'] != null) m];
  if (files.isEmpty) return c;
  final links = await db.storage.from('school-whatsapp').createSignedUrlsResult([for (final m in files) '${(m['file'] as Map)['path']}'], 3600);
  for (final (i, m) in files.indexed) {
    if (links[i] case SignedUrlSuccess(:final signedUrl)) m['url'] = signedUrl;
  }
  return c;
};
// file: name and path, added with addChatFile
Future<void> Function(String id, String last, String body, {Map<String, String>? file}) replyChat = (id, last, body, {file}) async =>
    await db.rpc('wa_reply', params: {'p_id': id, 'p_last': last, 'p_body': body, 'p_file': ?file});
// What a payment QR and receipts for this family need; null without access to fees
Future<DbRow?> Function(String id) chatPapers = (id) async => switch (await db.rpc('wa_papers', params: {'p_id': id})) { final Map r => DbRow.from(r), _ => null };
Future<String> Function(String schoolId, String chatId, Uint8List bytes, String type) addChatFile = (schoolId, chatId, bytes, type) async {
  final hex = [for (var i = 0, r = Random.secure(); i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  final path = '$schoolId/$chatId/out-${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}.${type == 'image/png' ? 'png' : 'jpg'}';
  await db.storage.from('school-whatsapp').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
  return path;
};
// The morning brief on the caller's own WhatsApp: what to send to get it, and the end of it
Future<DbRow> Function(String schoolId) askBrief = (schoolId) async => DbRow.from(await db.rpc('wa_brief_ask', params: {'p_school': schoolId}) as Map);
Future<void> Function(String schoolId) endBrief = (schoolId) async => await db.rpc('wa_brief_off', params: {'p_school': schoolId});
Future<void> Function(String id, String last) chatDone = (id, last) async => await db.rpc('wa_done', params: {'p_id': id, 'p_last': last});
Future<void> Function(String id, String role) moveChat = (id, role) async => await db.rpc('wa_move', params: {'p_id': id, 'p_role': role});

String answered(num families) => 'Answered ${_families(families)} on WhatsApp';
// A reminder in the words WhatsApp approved, as the first family will get it
String waWords(String words, DbRow? person) => words
    .replaceFirst('{{child}}', '${person?['name'] ?? 'your child'}')
    .replaceFirst('{{amount}}', _n.format((person?['rupees'] as num? ?? 0).round()))
    .replaceFirst('{{teacher}}', '${person?['name'] ?? 'there'}'.split(' ').first)
    .replaceFirst('{{what}}', '${person?['sub'] ?? ''}');

// A pasted canvassing list, one family on each line, as on the web: the number
// wherever it stands, the first words as the name, a class if there is one.
final _phone = RegExp(r'^(?:\+?91|0)?([6-9]\d{9})$'), _phoneIn = RegExp(r'(?:\+?91[\s-]*|0)?([6-9](?:[\s-]?\d){9})(?!\d)');
final _class = RegExp(r'^(pre[- ]?(nursery|school|primary)|play[- ]?(group|school|way)?|nursery|nur|l\.?k\.?g\.?|u\.?k\.?g\.?|kg ?[12]?|prep|(class|grade|std)\b.*|(\d{1,2}|[ivx]{1,4}) ?(st|nd|rd|th)?)$', caseSensitive: false);
({List<Map<String, String>> rows, int bad}) canvassRows(String text) {
  final rows = <Map<String, String>>[];
  var bad = 0;
  for (final (at, line) in text.split('\n').indexed) {
    final words = [for (final w in line.split(RegExp(r'[,;\t|]'))) if (w.trim().isNotEmpty) w.trim()];
    if (words.isEmpty) continue;
    String? phone;
    final rest = <String>[];
    for (final w in words) {
      final whole = _phone.firstMatch(w.replaceAll(RegExp(r'[\s().-]'), '')), inside = whole == null ? _phoneIn.firstMatch(w) : null;
      if (phone == null && whole != null) {
        phone = whole[1];
      } else if (phone == null && inside != null) {
        phone = inside[1]!.replaceAll(RegExp(r'\D'), '');
        rest.addAll([for (final x in w.replaceFirst(inside[0]!, '|').split('|')) if (x.trim().isNotEmpty) x.trim()]);
      } else {
        rest.add(w);
      }
    }
    if (phone == null) {
      if (at > 0) bad++;
      continue;
    }
    final nameAt = rest.indexWhere((w) => !_class.hasMatch(w) && RegExp(r'\p{L}{2}', unicode: true).hasMatch(w));
    final cls = rest.indexed.where((e) => _class.hasMatch(e.$2) && (e.$1 > nameAt || !RegExp(r'^\d+$').hasMatch(e.$2))).firstOrNull;
    rows.add({'name': nameAt < 0 ? '' : rest[nameAt], 'phone': phone, 'class': cls?.$2 ?? ''});
  }
  return (rows: rows, bad: bad);
}

Future<void> Function(String schoolId, String role, String name, int price) hireAi = (schoolId, role, name, price) async =>
    await db.rpc('ai_hire', params: {'p_school': schoolId, 'p_role': role, 'p_name': name, 'p_price': price});

Future<String> Function(String schoolId, String role, String name) nameAi = (schoolId, role, name) async =>
    await db.rpc('ai_rename', params: {'p_school': schoolId, 'p_role': role, 'p_name': name}) as String;

Future<void> Function(String schoolId, String role) letGoAi = (schoolId, role) async => await db.rpc('ai_let_go', params: {'p_school': schoolId, 'p_role': role});
