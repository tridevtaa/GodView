import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'format.dart';
import 'models.dart';

// Reads the same tables and database functions as the web app's
// frontend/src/data/api.js. The database's rules decide what each role sees.

SupabaseClient get db => Supabase.instance.client;

const _page = 1000; // PostgREST returns at most this many rows per request

Future<List<DbRow>> _all(PostgrestTransformBuilder<List<DbRow>> Function() build) async {
  final rows = <DbRow>[];
  for (var from = 0;; from += _page) {
    final data = await build().range(from, from + _page - 1);
    rows.addAll(data);
    if (data.length < _page) return rows;
  }
}

// Oldest school first: someone in two schools opens their original one
// until they switch.
Future<List<Membership>> listMemberships(String email) async {
  final rows = await db.from('school_members').select('role, full_name, school:schools(*)').eq('email', email.toLowerCase());
  final list = rows
      .where((r) => r['school'] != null)
      .map((r) => Membership(role: r['role'] as String, fullName: r['full_name'] as String?, school: School(Map<String, dynamic>.from(r['school'] as Map))))
      .toList();
  list.sort((a, b) => '${a.school.raw['created_at']}'.compareTo('${b.school.raw['created_at']}'));
  return list;
}

// Newest first; the current one is the session today falls in.
Future<List<AcademicSession>> listSessions(String schoolId) async {
  final rows = await db.from('academic_sessions').select('id, name, starts_on, ends_on').eq('school_id', schoolId);
  return rows.map(AcademicSession.new).toList()..sort((a, b) => b.name.compareTo(a.name));
}

AcademicSession? currentSession(List<AcademicSession> sessions) {
  final today = localDay();
  for (final s in sessions) {
    if (s.startsOn != null && s.endsOn != null && s.startsOn!.compareTo(today) <= 0 && today.compareTo(s.endsOn!) <= 0) return s;
  }
  return sessions.isEmpty ? null : sessions.first;
}

Future<List<Grade>> listGrades(String schoolId) async {
  final rows = await db.from('school_grades').select('*').eq('school_id', schoolId).order('sort').order('code');
  return rows
      .map((r) => Grade('${r['code']}', '${r['label'] ?? r['code']}', (r['sort'] as num?) ?? 0, [for (final x in (r['sections'] as List?) ?? const []) '$x']))
      .toList();
}

Future<T?> _quiet<T>(Future<T> f) => f.then<T?>((v) => v).catchError((_) => null);

// Students enrolled in a session, with that session's class and fee totals.
// Office roles use two fast database functions (one access check for the
// whole list); teachers fall back to the normal reads, checked row by row.
Future<List<Student>> loadStudents(String schoolId, String sessionId) async {
  final fast = await Future.wait([
    _quiet(db.rpc('session_students', params: {'session': sessionId})),
    _quiet(db.rpc('session_fee_totals', params: {'session': sessionId})),
  ]);
  List<DbRow> rows(Object? v) => v is List ? v.map((e) => Map<String, dynamic>.from(e as Map)).toList() : <DbRow>[];
  var enrolments = rows(fast[0]);
  var dues = rows(fast[1]);
  if (enrolments.isEmpty) {
    enrolments = await _all(() => db
        .from('student_enrolments')
        .select('class, section, stream, roll_no, status, student:students(*, private:student_private(*))')
        .eq('school_id', schoolId)
        .eq('session_id', sessionId)
        .order('student_id'));
  }
  if (dues.isEmpty) {
    // Optional: when fees can't be read, students still load.
    dues = await _quiet(_all(() => db
            .from('fee_student_totals')
            .select('student_id, billed, paid, balance, due_now, next_due_date')
            .eq('school_id', schoolId)
            .eq('session_id', sessionId)
            .order('student_id'))) ??
        [];
  }
  final duesBy = {for (final d in dues) d['student_id']: d};
  return enrolments
      .where((e) => e['student'] != null)
      .map((e) {
        final s = Map<String, dynamic>.from(e['student'] as Map);
        return Student(s, e, duesBy[s['id']]);
      })
      .toList();
}

// ------------------------------------------------ adding and editing ---

// Where each field is saved, as the web's personMapping.js: students (seen by
// the student's teachers), student_private (the office only) and this
// session's enrolment. Fields here use the column names.
const _studentCols = {
  'admission_no', 'name', 'gender', 'dob', 'father_name', 'mother_name', 'admission_date', 'admission_type', 'remarks', 'status', 'left_on', //
  'aadhaar_doc_path', 'birth_cert_path', 'transfer_cert_path', 'transfer_cert_pending',
};
const _privateCols = {
  'parent_phone', 'father_phone', 'mother_phone', 'email', 'category', 'religion', 'srn', 'aadhaar_last4', 'admission_category', //
  'transport_route', 'pickup_point', 'uses_bus', 'bus_stop_id',
};
const _enrolCols = {'class', 'section', 'stream', 'roll_no', 'status'};

// Empty text is saved as no value; Aadhaar keeps its last 4 digits only.
Object? _clean(String column, Object? v) {
  if (v is! String) return v;
  final t = v.trim();
  if (t.isEmpty) return column == 'gender' ? '' : null;
  if (column == 'aadhaar_last4') {
    final d = t.replaceAll(RegExp(r'\D'), '');
    return d.length >= 4 && !RegExp(r'^0+$').hasMatch(d) ? d.substring(d.length - 4) : null;
  }
  return t;
}

({DbRow student, DbRow private, DbRow enrolment}) _split(Map<String, Object?> fields) {
  final student = <String, dynamic>{}, private = <String, dynamic>{}, enrolment = <String, dynamic>{};
  fields.forEach((k, v) {
    final c = _clean(k, v);
    if (_enrolCols.contains(k)) enrolment[k] = k == 'status' ? (c ?? 'active') : (k == 'class' ? c ?? '' : c);
    if (_studentCols.contains(k)) student[k] = c;
    if (_privateCols.contains(k)) private[k] = c;
  });
  return (student: student, private: private, enrolment: enrolment);
}

// A new student in this session. [id] is made first so documents can be
// uploaded to their final place before the student is saved.
Future<Student> Function(String schoolId, String sessionId, String id, Map<String, Object?> fields) addStudent = _addStudent;

Future<Student> _addStudent(String schoolId, String sessionId, String id, Map<String, Object?> fields) async {
  final p = _split(fields);
  final saved = await db.from('students').insert({...p.student, 'id': id, 'school_id': schoolId}).select().single();
  if (p.private.values.any((v) => v != null)) {
    await db.from('student_private').upsert({...p.private, 'student_id': id, 'school_id': schoolId}, onConflict: 'student_id');
  }
  final enrol = {'class': '', ...p.enrolment, 'student_id': id, 'session_id': sessionId, 'school_id': schoolId};
  await db.from('student_enrolments').insert(enrol);
  return Student({...saved, 'private': p.private}, enrol, null);
}

// Saves only [changes]. Leaving (status "left") dates it today, as the web.
Future<Student> Function(String schoolId, String sessionId, Student s, Map<String, Object?> changes) updateStudent = _updateStudent;

Future<Student> _updateStudent(String schoolId, String sessionId, Student s, Map<String, Object?> changes) async {
  final p = _split(changes);
  final student = {...p.student};
  if (p.enrolment.containsKey('status')) {
    student['status'] = p.enrolment['status'];
    student['left_on'] = p.enrolment['status'] == 'left' ? localDay() : null;
  }
  if (student.isNotEmpty) await db.from('students').update(student).eq('id', s.id);
  if (p.private.isNotEmpty) {
    await db.from('student_private').upsert({...p.private, 'student_id': s.id, 'school_id': schoolId}, onConflict: 'student_id');
  }
  if (p.enrolment.isNotEmpty) await db.from('student_enrolments').update(p.enrolment).eq('student_id', s.id).eq('session_id', sessionId);
  return s.edited({...student, ...p.private}, p.enrolment);
}

// Bus routes with their stops in order.
Future<List<DbRow>> Function(String schoolId) listRoutes = _listRoutes;

Future<List<DbRow>> _listRoutes(String schoolId) async {
  final rows = await db.from('bus_routes').select('id, name, sort, stops:bus_stops(id, name, sort, created_at)').eq('school_id', schoolId).order('sort').order('name');
  return [
    for (final r in rows)
      {
        ...r,
        'stops': [...((r['stops'] as List?) ?? const [])]..sort((a, b) {
          final x = ((a['sort'] as num?) ?? 0).compareTo((b['sort'] as num?) ?? 0);
          return x != 0 ? x : '${a['created_at']}'.compareTo('${b['created_at']}');
        }),
      },
  ];
}

// A photo of an Aadhaar card, birth certificate or transfer certificate, at
// <school>/students/<student>/<kind>.<ext> like the web.
Future<String> Function(String schoolId, String studentId, String kind, Uint8List bytes, String type) uploadStudentDocument = _uploadStudentDocument;

Future<String> _uploadStudentDocument(String schoolId, String studentId, String kind, Uint8List bytes, String type) async {
  final ext = type == 'image/png' ? 'png' : 'jpg';
  final path = '$schoolId/students/$studentId/$kind.$ext';
  await db.storage.from('student-documents').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type == 'image/png' ? type : 'image/jpeg', upsert: true));
  return path;
}

// Signed links to uploaded photos, kept for the life of the app so the same
// link keeps hitting the image cache.
const _photoBucket = 'photos';
const _signedFor = 60 * 60 * 12; // seconds
final _signed = <String, (String, DateTime)>{};

Future<void> addPhotoLinks(List<Student> people) async {
  final now = DateTime.now();
  final missing = <String>{};
  for (final p in people) {
    final path = p.photoPath;
    if (path == null) continue;
    final hit = _signed[path];
    if (hit != null && hit.$2.difference(now).inHours >= 3) {
      p.photoSrc = hit.$1;
    } else {
      missing.add(path);
    }
  }
  final list = missing.toList();
  for (var i = 0; i < list.length; i += 500) {
    try {
      final signed = await db.storage.from(_photoBucket).createSignedUrlsResult(list.sublist(i, (i + 500).clamp(0, list.length)), _signedFor);
      for (final s in signed.whereType<SignedUrlSuccess>()) {
        _signed[s.path] = (s.signedUrl, now.add(const Duration(seconds: _signedFor)));
      }
    } catch (_) {
      // Photos are extra: initials show instead.
    }
  }
  for (final p in people) {
    final hit = p.photoPath == null ? null : _signed[p.photoPath];
    if (hit != null) p.photoSrc = hit.$1;
  }
}

// ---------------------------------------------------------- permissions ---

// Off (0), View (1) or Edit (2) per area, as the owner set them (the
// database enforces them; the app only shows what each person can use).
const areas = ['fees', 'admissions', 'certificates', 'transport', 'staff', 'students', 'attendance', 'results', 'notices', 'assistant'];

int defaultLevel(String role, String area) {
  // Demi is for everyone (at Premium schools), until the owner says otherwise.
  if (role == 'owner' || role == 'admin' || area == 'assistant') return 2;
  const byRole = {
    'principal': {'notices': 2, 'admissions': 1, 'staff': 1, 'students': 1, 'attendance': 1, 'results': 1},
    'accountant': {'fees': 2, 'transport': 1, 'students': 1, 'notices': 1},
    'academic_head': {'results': 1, 'notices': 1},
    'receptionist': {'admissions': 2, 'certificates': 2, 'students': 2, 'transport': 1, 'notices': 1},
    'teacher': {'attendance': 2, 'results': 2, 'notices': 2},
  };
  return byRole[role]?[area] ?? 0;
}

Future<Map<String, int>> myPermissions(String schoolId, String role) async {
  final levels = {for (final a in areas) a: defaultLevel(role, a)};
  try {
    final data = await db.rpc('my_permissions', params: {'p_school': schoolId});
    if (data is Map) data.forEach((k, v) => levels['$k'] = (v as num?)?.toInt() ?? 0);
  } catch (_) {
    // The role's defaults until the settings load.
  }
  return levels;
}

// The classes this teacher is class teacher of this session.
Future<List<DbRow>> myClassTeacherOf(String schoolId, String sessionId, String email) async {
  final rows = await db.from('teacher_classes').select('class, section, is_class_teacher').eq('school_id', schoolId).eq('session_id', sessionId).eq('email', email.toLowerCase());
  return rows.where((r) => r['is_class_teacher'] == true).toList();
}

// ----------------------------------------------------------- attendance ---

// Marks already saved for a day (the caller's students only).
Future<List<DbRow>> _loadAttendance(String sessionId, String day) =>
    _all(() => db.from('attendance').select('student_id, status, marked_by, marked_at').eq('session_id', sessionId).eq('day', day).order('student_id'));

// Replaces any earlier mark for the day.
Future<void> saveAttendance(String schoolId, String sessionId, String day, Map<String, String> marks) async {
  if (marks.isEmpty) return;
  await db.from('attendance').upsert(
    [for (final e in marks.entries) {'student_id': e.key, 'status': e.value, 'day': day, 'school_id': schoolId, 'session_id': sessionId}],
    onConflict: 'student_id,day',
  );
}

// Students with an approved leave covering the day.
Future<Set<String>> _leaveOn(String sessionId, String day) async {
  final rows = await db.rpc('leave_on', params: {'session': sessionId, 'p_day': day});
  return {for (final r in (rows as List? ?? const [])) '${(r as Map)['student_id']}'};
}

// Leads: each class's marks for the day.
Future<List<DbRow>> monthlyRegister(String sessionId,String day) {
  final d=DateTime.parse(day);
  String first(int add)=>DateTime(d.year,d.month+add).toIso8601String().substring(0,10);
  return _all(()=>db.from('attendance').select('student_id, day, status').eq('session_id',sessionId)
      .gte('day',first(0)).lt('day',first(1)).order('day').order('student_id'));
}

Future<List<DbRow>> _attendanceOverview(String sessionId, String day) async {
  final rows = await db.rpc('attendance_overview', params: {'session': sessionId, 'p_day': day});
  return [for (final r in (rows as List? ?? const [])) Map<String, dynamic>.from(r as Map)];
}

// ----------------------------------------------------------------- fees ---

Future<DbRow?> _feeSessionSummary(String sessionId) async {
  final rows = await db.rpc('fee_session_summary', params: {'session': sessionId});
  final list = rows as List? ?? const [];
  return list.isEmpty ? null : Map<String, dynamic>.from(list.first as Map);
}

// Payments received between two days, newest first.
Future<List<DbRow>> _feeCollection(String schoolId, String from, String to) => _all(() => db
    .from('fee_payments')
    .select('id, student_id, amount, method, reference, paid_on, receipt_no, collected_by, received_by, student:students(name, admission_no)')
    .eq('school_id', schoolId)
    .eq('status', 'success')
    .gte('paid_on', from)
    .lte('paid_on', to)
    .order('paid_on', ascending: false)
    .order('receipt_no', ascending: false));

final _heads = <String, Map<String, String>>{};

Future<Map<String, String>> feeHeadNames(String schoolId) async {
  if (_heads[schoolId] case final hit?) return hit;
  final rows = await db.from('fee_heads').select('id, name').eq('school_id', schoolId);
  return _heads[schoolId] = {for (final r in rows) '${r['id']}': '${r['name']}'};
}

// Every due and payment for one student (all sessions).
Future<(List<Due>, List<Payment>)> _studentLedger(String schoolId, String studentId) async {
  final results = await Future.wait([
    _all(() => db.from('fee_invoice_balances').select('*').eq('student_id', studentId).order('due_date')),
    _all(() => db.from('fee_payments').select('*, allocations:fee_allocations(amount, invoice_id)').eq('student_id', studentId).order('paid_on', ascending: false)),
    feeHeadNames(schoolId),
  ]);
  final heads = results[2] as Map<String, String>;
  final dues = (results[0] as List<DbRow>).map((d) => Due(d, heads['${d['head_id']}'] ?? 'Fee')).toList()..sort(Due.payOrder);
  final payments = (results[1] as List<DbRow>).map(Payment.new).toList();
  return (dues, payments);
}

// Records a payment; returns the receipt number. dues: the dues being paid
// for, paid first (else the oldest first). The device details go to the
// owner's payment log, as from the web app.
Future<List<String>> recordPayment(
  String studentId, {
  required num amount,
  required String method,
  String? reference,
  required String paidOn,
  String? note,
  required String collectedBy,
  required String requestId,
  ({String method, num amount, String? reference})? second,
  List<String> dues = const [],
}) async {
  final rows = await db.rpc(second == null ? 'record_payment' : 'record_split_payment', params: {
    if (second != null) ...{
      'p_second_method': second.method, 'p_second_amount': second.amount, 'p_second_reference': second.reference,
    },
    'p_student': studentId,
    'p_amount': amount,
    'p_method': method,
    'p_reference': (reference ?? '').trim().isEmpty ? null : reference!.trim(),
    'p_paid_on': paidOn,
    'p_note': (note ?? '').trim().isEmpty ? null : note!.trim(),
    'p_collected_by': collectedBy.trim(),
    'p_device': {...deviceInfo(), 'payment_request_id': requestId},
    if (dues.isNotEmpty) 'p_dues': dues,
  });
  final list = rows as List? ?? const [];
  if (list.length != (second == null ? 1 : 2) || list.any((r)=>r['receipt_no']==null)) throw StateError('Missing confirmation');
  return [for (final r in list) '${r['receipt_no']}'];
}

Map<String, Object?> deviceInfo() {
  final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
  final size = view == null ? null : view.physicalSize / view.devicePixelRatio;
  return {
    'app': '${Platform.operatingSystem} app (flutter)',
    'platform': '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    'mobile': Platform.isAndroid || Platform.isIOS,
    'screen': size == null ? null : '${size.width.round()}x${size.height.round()}',
    'pixel_ratio': view?.devicePixelRatio,
    'language': Platform.localeName,
    'time_zone': DateTime.now().timeZoneName,
    'local_time': DateTime.now().toString(),
  };
}

// -------------------------------------------------------------- results ---

// Every mark this session the caller can see, with who entered it.
Future<List<DbRow>> _sessionResults(String sessionId) =>
    _all(() => db.from('exam_results').select('id, student_id, exam, subject, marks, max_marks, entered_by, updated_by, updated_at').eq('session_id', sessionId).order('id'));

// One test's marks (exam + subject), to fill the marks sheet.
Future<List<DbRow>> _testResults(String sessionId, String exam, String subject) async =>
    await db.from('exam_results').select('student_id, marks, max_marks').eq('session_id', sessionId).eq('exam', exam.trim()).eq('subject', subject.trim());

// The latest exam marks went in for, and the students who have any marks in
// it (the ones this person can see). Null before any marks this session.
Future<(String, Set<String>)?> _latestExam(String sessionId) async {
  final top = await db.from('exam_results').select('exam').eq('session_id', sessionId).order('updated_at', ascending: false).limit(1);
  if (top.isEmpty) return null;
  final exam = '${top.first['exam']}';
  final rows = await _all(() => db.from('exam_results').select('student_id').eq('session_id', sessionId).eq('exam', exam).order('id'));
  return (exam, {for (final r in rows) '${r['student_id']}'});
}

Future<List<DbRow>> _studentResults(String studentId, String sessionId) async =>
    await db.from('exam_results').select('*').eq('student_id', studentId).eq('session_id', sessionId).order('exam').order('subject');

// marks: student id -> marks as typed. Blank (absent, not entered) is left
// alone, as on the web.
Future<void> saveClassResults(String schoolId, String sessionId, String exam, String subject, num maxMarks, Map<String, String> marks) async {
  final list = [
    for (final e in marks.entries)
      if (e.value.trim().isNotEmpty)
        {'school_id': schoolId, 'session_id': sessionId, 'student_id': e.key, 'exam': exam.trim(), 'subject': subject.trim(), 'marks': num.parse(e.value), 'max_marks': maxMarks},
  ];
  if (list.isEmpty) return;
  await db.from('exam_results').upsert(list, onConflict: 'student_id,session_id,exam,subject');
}

// Staff names by email, for "entered by" and the like.
final _names = <String, Map<String, String>>{};
Future<Map<String, String>> _staffNames(String schoolId) async {
  if (_names[schoolId] != null) return _names[schoolId]!;
  final rows = await db.from('school_members').select('email, full_name').eq('school_id', schoolId);
  return _names[schoolId] = {
    for (final r in rows)
      if ((r['full_name'] as String?)?.trim().isNotEmpty ?? false) r['email'] as String: (r['full_name'] as String).trim(),
  };
}

// -------------------------------------------------------------- notices ---

// Pinned first, then newest. The database decides which each person sees.
Future<List<Notice>> _listNotices(String schoolId) async {
  final rows = await db.from('notices').select('*').eq('school_id', schoolId).order('pinned', ascending: false).order('created_at', ascending: false).limit(100);
  return rows.map(Notice.new).toList();
}

Future<Notice> postNotice(String schoolId, DbRow fields) async {
  final saved = Notice(await db.from('notices').insert({'school_id': schoolId, ...fields}).select().single());
  // Tell the school (push), without waiting.
  unawaited(db.functions.invoke('push-message', body: {'notice': saved.id}).then((_) {}, onError: (_) {}));
  return saved;
}

Future<Notice> updateNotice(String id, DbRow changes) async => Notice(await db.from('notices').update(changes).eq('id', id).select().single());

Future<void> deleteNotice(Notice n) async {
  await db.from('notices').delete().eq('id', n.id);
  if (n.imagePath != null) await _quiet(db.storage.from(_noticeImages).remove([n.imagePath!]));
}

const _noticeImages = 'notice-images';
const noticeImageDays = 30; // pictures go this long after posting

String newPaymentRequestId() => _uuid();

String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

// The picture comes already shrunk by the picker (1600 px, JPEG). Returns
// its path in the school's folder.
Future<String> uploadNoticeImage(String schoolId, Uint8List bytes, String name) async {
  final ext = name.toLowerCase().split('.').last;
  final (type, end) = switch (ext) {
    'png' => ('image/png', 'png'),
    'webp' => ('image/webp', 'webp'),
    _ => ('image/jpeg', 'jpg'),
  };
  final path = '$schoolId/${_uuid()}.$end';
  await db.storage.from(_noticeImages).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
  return path;
}

Future<void> removeNoticeImage(String? path) async {
  if (path != null) await _quiet(db.storage.from(_noticeImages).remove([path]));
}

// Once a visit: the database takes expired pictures off their notices, and
// the files go here (as the web does).
final _tidied = <String>{};
Future<void> clearExpiredNoticeImages(String schoolId) async {
  if (!_tidied.add(schoolId)) return;
  try {
    final data = await db.rpc('take_expired_notice_images', params: {'school': schoolId});
    final paths = [
      for (final r in (data as List? ?? const []))
        if (r is String) r else if (r is Map && r['take_expired_notice_images'] != null) '${r['take_expired_notice_images']}',
    ];
    if (paths.isNotEmpty) await db.storage.from(_noticeImages).remove(paths);
  } catch (_) {}
}

final _noticeLinks = <String, String>{};
Future<Map<String, String>> _noticeImageUrls(List<String> paths) async {
  final missing = paths.where((p) => !_noticeLinks.containsKey(p)).toSet().toList();
  if (missing.isNotEmpty) {
    try {
      final signed = await db.storage.from(_noticeImages).createSignedUrlsResult(missing, 60 * 60 * 24);
      for (final s in signed.whereType<SignedUrlSuccess>()) {
        _noticeLinks[s.path] = s.signedUrl;
      }
    } catch (_) {}
  }
  return {
    for (final p in paths)
      if (_noticeLinks[p] != null) p: _noticeLinks[p]!,
  };
}

String? logoUrl(String? path) => path == null || path.isEmpty ? null : db.storage.from('school-logos').getPublicUrl(path);

// The school's own Home film and its still (set by Godview admins).
String? heroUrl(String? path) => path == null || path.isEmpty ? null : db.storage.from('school-videos').getPublicUrl(path);

// ------------------------------------------------------------- homework ---

// Homework the signed-in staff member can see this session (their classes;
// everything for leads), newest first, with who it's for when not the class.
Future<List<DbRow>> _listHomework(String schoolId, String sessionId) async => await db
    .from('homework')
    .select('*, students:homework_students(student_id)')
    .eq('school_id', schoolId)
    .eq('session_id', sessionId)
    .order('created_at', ascending: false)
    .limit(300);

// For a class (section null: every section), or only studentIds in it.
Future<DbRow> addHomework(String schoolId, String sessionId,
    {required String klass, String? section, String? subject, required String body, String? dueDate, List<String> studentIds = const []}) async {
  final saved = await db
      .from('homework')
      .insert({
        'school_id': schoolId,
        'session_id': sessionId,
        'class': klass,
        'section': (section ?? '').isEmpty ? null : section,
        'subject': (subject ?? '').trim().isEmpty ? null : subject!.trim(),
        'body': body.trim(),
        'due_date': dueDate,
      })
      .select()
      .single();
  if (studentIds.isNotEmpty) {
    try {
      await db.from('homework_students').insert([for (final id in studentIds) {'homework_id': saved['id'], 'student_id': id, 'school_id': schoolId}]);
    } catch (_) {
      await _quiet(db.from('homework').delete().eq('id', saved['id'])); // don't leave it set for the whole class
      rethrow;
    }
  }
  return {...saved, 'students': [for (final id in studentIds) {'student_id': id}]};
}

Future<void> deleteHomework(String id) async => await db.from('homework').delete().eq('id', id);

// ------------------------------------------------------------- messages ---

// Every conversation the staff member can see, newest first, with unread
// parent messages and open requests.
Future<List<DbRow>> _staffInbox(String schoolId) async =>
    List<DbRow>.from(((await db.rpc('staff_inbox', params: {'school': schoolId})) as List).map((r) => Map<String, dynamic>.from(r as Map)));

// One child's conversation: messages and leave or certificate requests,
// oldest first.
Future<List<DbRow>> _loadThread(String studentId) async {
  final got = await Future.wait([
    db.from('messages').select('*').eq('student_id', studentId).order('created_at', ascending: false).limit(300),
    db.from('parent_requests').select('*').eq('student_id', studentId).order('created_at', ascending: false).limit(100),
  ]);
  return [
    for (final m in got[0]) {...m, 'type': 'message'},
    for (final r in got[1]) {...r, 'type': 'request'},
  ]..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
}

Future<DbRow> sendMessage(String studentId, String body) async {
  final saved = Map<String, dynamic>.from(await db.rpc('send_message', params: {'student': studentId, 'p_body': body}) as Map);
  // Tell the parents (push), without waiting.
  unawaited(db.functions.invoke('push-message', body: {'message': saved['id']}).then((_) {}, onError: (_) {}));
  return {...saved, 'type': 'message'};
}

Future<void> markThreadRead(String studentId) async => await db.rpc('mark_thread_read', params: {'student': studentId});

Future<void> answerRequest(String id, String status, String me) async => await db
    .from('parent_requests')
    .update({'status': status, 'response': null, 'handled_by': me, 'handled_at': DateTime.now().toUtc().toIso8601String()})
    .eq('id', id);

// A parent takes back a request still waiting for an answer.
Future<void> cancelRequest(String id) async => await db.rpc('cancel_request', params: {'request': id});

// Owners and admins: one message into many children's conversations; the
// server tells the parents once.
Future<void> sendBulkMessage(String schoolId, List<String> studentIds, String body) async {
  final batch = await db.rpc('send_bulk_message', params: {'p_school': schoolId, 'p_students': studentIds, 'p_body': body});
  unawaited(db.functions.invoke('push-message', body: {'batch': batch}).then((_) {}, onError: (_) {}));
}

// Swappable so previews (test/preview_test.dart) can show sample data.
// ----------------------------------------- syllabus, datesheet, timetable ---

// What the signed-in staff member can see this session (the database keeps
// teachers to their classes).
Future<List<DbRow>> _listSyllabus(String schoolId, String sessionId) async =>
    await db.from('syllabus').select().eq('school_id', schoolId).eq('session_id', sessionId).order('created_at', ascending: false).limit(500);

// One unit of a subject for a class (section null = every section).
Future<DbRow> addSyllabusEntry(String schoolId, String sessionId, {required String klass, String? section, required String subject, required String unit, required String chapter, required String body}) async =>
    await db
        .from('syllabus')
        .insert({'school_id': schoolId, 'session_id': sessionId, 'class': klass, 'section': (section ?? '').isEmpty ? null : section, 'subject': subject.trim(), 'unit': unit.trim(), 'chapter': chapter.trim(), 'body': body.trim()})
        .select()
        .single();

Future<void> deleteSyllabusEntry(String id) async => await db.from('syllabus').delete().eq('id', id);

Future<List<DbRow>> _listDatesheet(String schoolId, String sessionId) async =>
    await db.from('datesheets').select().eq('school_id', schoolId).eq('session_id', sessionId).order('exam_date').limit(500);

Future<DbRow> addDatesheetEntry(String schoolId, String sessionId, {required String klass, String? section, required String examName, required String subject, required String examDate, String? startTime, String? notes}) async => await db
    .from('datesheets')
    .insert({
      'school_id': schoolId,
      'session_id': sessionId,
      'class': klass,
      'section': (section ?? '').isEmpty ? null : section,
      'exam_name': examName.trim(),
      'subject': subject.trim(),
      'exam_date': examDate,
      'start_time': (startTime ?? '').trim().isEmpty ? null : startTime!.trim(),
      'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
    })
    .select()
    .single();

Future<void> deleteDatesheetEntry(String id) async => await db.from('datesheets').delete().eq('id', id);

Future<List<DbRow>> _listTimetable(String schoolId, String sessionId) async =>
    await db.from('timetable_slots').select().eq('school_id', schoolId).eq('session_id', sessionId).order('day_of_week').order('period_no');

// Sets one period for a class (section is never null here: '' when the
// school doesn't split sections, so the upsert finds the same row).
Future<DbRow> saveTimetableSlot(String schoolId, String sessionId, {required String klass, required String section, required int day, required int period, required String subject, String? teacherEmail}) async => await db
    .from('timetable_slots')
    .upsert({
      'school_id': schoolId,
      'session_id': sessionId,
      'class': klass,
      'section': section,
      'day_of_week': day,
      'period_no': period,
      'subject': subject.trim(),
      'teacher_email': (teacherEmail ?? '').isEmpty ? null : teacherEmail,
    }, onConflict: 'school_id,session_id,class,section,day_of_week,period_no')
    .select()
    .single();

Future<void> deleteTimetableSlot(String schoolId, String sessionId, {required String klass, required String section, required int day, required int period}) async => await db
    .from('timetable_slots')
    .delete()
    .eq('school_id', schoolId)
    .eq('session_id', sessionId)
    .eq('class', klass)
    .eq('section', section)
    .eq('day_of_week', day)
    .eq('period_no', period);

// -------------------------------------------------------------- calendar ---

// The school's calendar from a year back to a year ahead (staff see every
// entry; parents only those meant for them).
Future<List<DbRow>> _listCalendar(String schoolId) async {
  final y = DateTime.now().year;
  return await db.from('calendar_events').select().eq('school_id', schoolId).gte('starts_on', '${y - 1}-01-01').lte('starts_on', '${y + 1}-12-31').order('starts_on').limit(1000);
}

DbRow _calendarRow(DbRow e) => {
      'title': '${e['title']}'.trim(),
      'kind': e['kind'],
      'starts_on': e['starts_on'],
      'ends_on': e['ends_on'] != null && e['ends_on'] != e['starts_on'] ? e['ends_on'] : null,
      'note': '${e['note'] ?? ''}'.trim(),
      'for_parents': e['for_parents'] ?? true,
    };

Future<DbRow> saveCalendarEvent(String schoolId, DbRow entry, {String? id}) async => id == null
    ? await db.from('calendar_events').insert({'school_id': schoolId, ..._calendarRow(entry)}).select().single()
    : await db.from('calendar_events').update(_calendarRow(entry)).eq('id', id).select().single();

Future<void> deleteCalendarEvent(String id) async => await db.from('calendar_events').delete().eq('id', id);

// ------------------------------------------------------- staff check-in ---

// Is check-in on for this school, and today's check-in/out for me:
// {enabled, radius, late_after, in_at, out_at}.
Future<DbRow> _checkinToday(String schoolId) async => Map<String, dynamic>.from(await db.rpc('checkin_today', params: {'p_school': schoolId}) as Map);

// action 'in' or 'out', from where the phone is. The database checks the
// distance; errors come back as their message (off, rough, too-far,
// already-in, not-in) with the metres in details.
Future<DbRow> staffCheck(String schoolId, String action, double lat, double lng, double accuracy) async => Map<String, dynamic>.from(
      await db.rpc('staff_check', params: {'p_school': schoolId, 'p_action': action, 'p_lat': lat, 'p_lng': lng, 'p_accuracy': accuracy}) as Map,
    );

// Everyone who signs in (not owners), with their check-ins from..to.
Future<List<DbRow>> _checkinRegister(String schoolId, String from, String to) async =>
    List<DbRow>.from(await db.rpc('staff_checkin_register', params: {'p_school': schoolId, 'p_from': from, 'p_to': to}) as List? ?? const []);

Future<DbRow> _checkinSettings(String schoolId) async =>
    await db.from('schools').select('checkin_enabled, checkin_radius_m, checkin_late_after, lat, lng').eq('id', schoolId).single();

Future<void> setCheckinSettings(String schoolId, {required bool enabled, required int radius, String? lateAfter}) async => await db.rpc(
      'set_checkin_settings',
      params: {'p_school': schoolId, 'p_enabled': enabled, 'p_radius': radius, 'p_late_after': (lateAfter ?? '').isEmpty ? null : lateAfter},
    );

Future<void> setSchoolLocation(String schoolId, double lat, double lng) async => await db.rpc('set_school_location', params: {'school': schoolId, 'lat': lat, 'lng': lng});

Future<List<DbRow>> Function(String sessionId, String day) loadAttendance = _loadAttendance;
Future<DbRow> Function(String schoolId) checkinToday = _checkinToday;
Future<List<DbRow>> Function(String schoolId, String sessionId) listSyllabus = _listSyllabus;
Future<List<DbRow>> Function(String schoolId, String sessionId) listDatesheet = _listDatesheet;
Future<List<DbRow>> Function(String schoolId, String sessionId) listTimetable = _listTimetable;
Future<List<DbRow>> Function(String schoolId) listCalendar = _listCalendar;
Future<List<DbRow>> Function(String schoolId, String from, String to) checkinRegister = _checkinRegister;
Future<DbRow> Function(String schoolId) checkinSettings = _checkinSettings;
Future<Set<String>> Function(String sessionId, String day) leaveOn = _leaveOn;
Future<List<DbRow>> Function(String sessionId, String day) attendanceOverview = _attendanceOverview;
Future<DbRow?> Function(String sessionId) feeSessionSummary = _feeSessionSummary;
Future<List<DbRow>> Function(String schoolId, String from, String to) feeCollection = _feeCollection;
Future<(List<Due>, List<Payment>)> Function(String schoolId, String studentId) studentLedger = _studentLedger;
Future<List<DbRow>> Function(String sessionId) sessionResults = _sessionResults;
Future<(String, Set<String>)?> Function(String sessionId) latestExam = _latestExam;
Future<List<DbRow>> Function(String sessionId, String exam, String subject) testResults = _testResults;
Future<List<DbRow>> Function(String studentId, String sessionId) studentResults = _studentResults;
Future<Map<String, String>> Function(String schoolId) staffNames = _staffNames;
Future<List<Notice>> Function(String schoolId) listNotices = _listNotices;
Future<Map<String, String>> Function(List<String> paths) noticeImageUrls = _noticeImageUrls;
Future<List<DbRow>> Function(String schoolId, String sessionId) listHomework = _listHomework;
Future<List<DbRow>> Function(String schoolId) staffInbox = _staffInbox;
Future<List<DbRow>> Function(String studentId) loadThread = _loadThread;

// The school's colour for the app (owners only; the database checks).
Future<void> Function(String schoolId, String key) setThemeColor = (schoolId, key) => db.from('schools').update({'theme_color': key}).eq('id', schoolId);

// The school's UPI ID for fees (owners only; see UpiSettingTile).
Future<DbRow> Function(String schoolId, String upiId, String upiName, String? merchantCode) setSchoolUpi = (schoolId, upiId, upiName, merchantCode) async {
  final id = upiId.trim();
  final name = upiName.trim();
  return Map<String, dynamic>.from(await db.from('schools').update({'upi_id': id.isEmpty ? null : id, 'upi_name': id.isEmpty || name.isEmpty ? null : name,
    if (merchantCode != null) 'upi_mcc': id.isEmpty || merchantCode.isEmpty ? null : merchantCode,
  }).eq('id', schoolId).select(merchantCode == null ? 'id, upi_id, upi_name' : 'id, upi_id, upi_name, upi_mcc').single());
};
