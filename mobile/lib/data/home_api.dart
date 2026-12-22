import 'package:supabase_flutter/supabase_flutter.dart' show CountOption;

import 'api.dart';
import 'models.dart';

// What Home's cards load for themselves. Variables, so previews can stand in
// for the database.

const _page = 1000; // PostgREST's most rows a request

Future<List<DbRow>> Function(String schoolId) homeAdmissions = (id) async {
  final out = <DbRow>[];
  while (true) {
    final rows = await db.from('admissions').select('id, stage, name, follow_up, parent_phone, admitted_on, test_on, test_result').eq('school_id', id).order('id').range(out.length, out.length + _page - 1);
    out.addAll(rows);
    if (rows.length < _page) return out;
  }
};

Future<List<DbRow>> Function(String schoolId) homeSeats = (id) async => await db.from('school_grades').select('code, seats').eq('school_id', id);

// One row for each day a student was marked absent.
Future<List<DbRow>> Function(String sessionId, String from) homeAbsences = (session, from) async {
  final out = <DbRow>[];
  while (true) {
    final rows = await db
        .from('attendance')
        .select('student_id, day')
        .eq('session_id', session)
        .eq('status', 'absent')
        .gte('day', from)
        .order('day')
        .order('student_id')
        .range(out.length, out.length + _page - 1);
    out.addAll(rows);
    if (rows.length < _page) return out;
  }
};

// How many marks there are between two days, and how many of them are away.
Future<({int marked, int away})> Function(String sessionId, String from, String to) homeShare = (session, from, to) async {
  final got = await Future.wait([
    db.from('attendance').count(CountOption.exact).eq('session_id', session).gte('day', from).lte('day', to),
    db.from('attendance').count(CountOption.exact).eq('session_id', session).gte('day', from).lte('day', to).inFilter('status', ['absent', 'leave']),
  ]);
  return (marked: got[0], away: got[1]);
};

Future<List<DbRow>> Function(String sessionId) homeClassFees = (session) async => [for (final r in await db.rpc('fee_class_summary', params: {'session': session}) as List) DbRow.from(r as Map)];

Future<List<DbRow>> Function(String schoolId) homeLatestPayments = (id) async =>
    await db.from('fee_payments').select('id, amount, student:students(name)').eq('school_id', id).eq('status', 'success').order('created_at', ascending: false).limit(4);

Future<List<DbRow>> Function(String studentId) homeRequests = (id) async =>
    await db.from('parent_requests').select('id, kind, subject, status, created_at').eq('student_id', id).order('created_at', ascending: false).limit(10);

Future<List<DbRow>> Function(List<String> studentIds) homeFamilyDues = (ids) async =>
    await db.from('fee_invoice_balances').select('id, student_id, balance, due_date').inFilter('student_id', ids).gt('balance', 0.009).order('id');

Future<List<DbRow>> _every(Future<List<DbRow>> Function(int from, int to) page) async {
  final out = <DbRow>[];
  while (true) {
    final rows = await page(out.length, out.length + _page - 1);
    out.addAll(rows);
    if (rows.length < _page) return out;
  }
}

List<DbRow> _rows(Object? got) => [for (final r in got as List? ?? const []) DbRow.from(r as Map)];
String _me() => (db.auth.currentUser?.email ?? '').toLowerCase();

Future<List<DbRow>> Function(String sessionId, String after, String until) homeUpcomingDues = (session, after, until) => _every(
  (a, b) async => await db.from('fee_invoice_balances').select('id, student_id, balance, due_date').eq('session_id', session).gt('balance', 0.009).gt('due_date', after).lte('due_date', until).order('id').range(a, b),
);

Future<List<DbRow>> Function(String schoolId, String since) homeCancelled = (id, since) async => await db
    .from('fee_payments')
    .select('id, amount, cancel_reason, student:students(name)')
    .eq('school_id', id)
    .eq('status', 'cancelled')
    .gte('cancelled_at', since)
    .order('cancelled_at', ascending: false);

Future<List<DbRow>> Function(String sessionId) homeConcessions = (session) =>
    _every((a, b) async => await db.from('fee_invoices').select('id, student_id, concession, head:fee_heads(name)').eq('session_id', session).gt('concession', 0).order('id').range(a, b));

// Open transport dues: fees named for the bus, or set by stop (the website's
// transportBalances).
Future<List<DbRow>> Function(String schoolId, String sessionId) homeTransportDues = (id, session) async {
  final got = await Future.wait<List<DbRow>>([
    db.from('fee_heads').select('id, name').eq('school_id', id),
    db.from('fee_schedule').select('head_id').eq('session_id', session).not('stop_id', 'is', null),
  ]);
  final named = RegExp(r'transport|\bbus\b|\bvan\b|conveyance', caseSensitive: false);
  final heads = {for (final h in got[0]) if (named.hasMatch('${h['name']}')) '${h['id']}', for (final l in got[1]) '${l['head_id']}'}.toList();
  if (heads.isEmpty) return const [];
  return _every((a, b) async => await db.from('fee_invoice_balances').select('id, student_id, balance, due_date').eq('session_id', session).inFilter('head_id', heads).gt('balance', 0).order('id').range(a, b));
};

Future<List<DbRow>> Function() homeSchools = () async => _rows(await db.rpc('my_schools_overview'));
Future<List<DbRow>> Function(String sessionId) homeSyllabus = (session) async => _rows(await db.rpc('syllabus_progress', params: {'p_session': session}));
Future<DbRow?> Function(String studentId) homeChildBus = (id) async => _rows(await db.rpc('child_bus', params: {'p_student': id})).firstOrNull;

Future<(List<DbRow>, List<DbRow>)> Function(String schoolId) homeFleet = (id) async {
  final got = await Future.wait<List<DbRow>>([db.from('buses').select('*').eq('school_id', id), db.from('bus_routes').select('id, name, bus_id').eq('school_id', id)]);
  return (got[0], got[1]);
};

Future<List<DbRow>> Function(String schoolId, String since) homeCertificates = (id, since) async =>
    await db.from('student_certificates').select('id, student_id, kind, issued_on, cancelled_at').eq('school_id', id).gte('issued_on', since).order('created_at', ascending: false);

// ------------------------------------------------------------- awards ---

Future<List<DbRow>> Function({String? schoolId, String? studentId, String? since}) listAwards = ({schoolId, studentId, since}) async {
  var q = db.from('student_achievements').select('*');
  if (schoolId != null) q = q.eq('school_id', schoolId);
  if (studentId != null) q = q.eq('student_id', studentId);
  if (since != null) q = q.gte('won_on', since);
  return await q.order('won_on', ascending: false).order('created_at', ascending: false).limit(500);
};
Future<DbRow> Function(String schoolId, String studentId, {required String title, required String category, required String on}) addAward = (school, student, {required title, required category, required on}) async =>
    await db.from('student_achievements').insert({'school_id': school, 'student_id': student, 'title': title.trim(), 'category': category, 'won_on': on}).select().single();
Future<void> Function(String id) deleteAward = (id) async => await db.from('student_achievements').delete().eq('id', id);

// ------------------------------------------- homework handed in, syllabus ---

Future<List<DbRow>> Function(List<String> homeworkIds) listHandIns = (ids) async {
  final out = <DbRow>[];
  for (var i = 0; i < ids.length; i += 100) {
    final some = ids.skip(i).take(100).toList();
    out.addAll(await _every((a, b) async => await db.from('homework_handins').select('homework_id, student_id, late').inFilter('homework_id', some).order('homework_id').order('student_id').range(a, b)));
  }
  return out;
};

// state: 'in', 'late', or null for not yet.
Future<void> Function(String schoolId, String homeworkId, String studentId, String? state) setHandIn = (school, homework, student, state) async {
  if (state == null) {
    await db.from('homework_handins').delete().eq('homework_id', homework).eq('student_id', student);
    return;
  }
  await db.from('homework_handins').upsert({'school_id': school, 'homework_id': homework, 'student_id': student, 'late': state == 'late', 'marked_by': _me()}, onConflict: 'homework_id,student_id');
};

// Marks a unit done (or not); gives back the day, or null.
Future<String?> Function(String id, bool done) setSyllabusDone = (id, done) async => await db.rpc('set_syllabus_done', params: {'p_id': id, 'p_done': done}) as String?;

// ----------------------------------------------------------- visitors ---

// Everyone since a time, and anyone still signed in from before it.
Future<List<DbRow>> Function(String schoolId, DateTime since) listVisitors = (id, since) async =>
    await db.from('visitors').select('*').eq('school_id', id).or('in_at.gte.${since.toUtc().toIso8601String()},out_at.is.null').order('in_at', ascending: false).limit(500);
Future<DbRow> Function(String schoolId, {required String name, String phone, required String purpose, String meeting}) addVisitor = (id, {required name, phone = '', required purpose, meeting = ''}) async => await db
    .from('visitors')
    .insert({'school_id': id, 'name': name.trim(), 'phone': phone.trim().isEmpty ? null : phone.trim(), 'purpose': purpose, 'meeting': meeting.trim().isEmpty ? null : meeting.trim()})
    .select()
    .single();
Future<DbRow> Function(String id) signOutVisitor = (id) async => await db.from('visitors').update({'out_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id).select().single();
Future<void> Function(String id) deleteVisitor = (id) async => await db.from('visitors').delete().eq('id', id);
