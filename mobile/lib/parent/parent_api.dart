import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/models.dart';

// What the parent side reads and writes (as the web's ParentApp does).
// The database decides what each parent may see: only their own children.

// "+91" and the last ten digits.
String toIndian(String ten) => '+91${ten.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^.*(?=\d{10}$)'), '')}';

// Mobile and password. Parents who chose their own password sign in with it
// directly. Otherwise it's a one-time login code from the school, checked
// by the parent-password-login function, which locks a
// number after 5 wrong tries and hands back a one-time key to sign in with.
// Throws 'wrong', 'locked', 'custom' or 'error'.
Future<void> parentPasswordLogin(String ten, String password) async {
  final phone = toIndian(ten);
  try {
    await db.auth.signInWithPassword(phone: phone, password: password);
    return;
  } on AuthException {
    // Not their own password: try it as a login code below.
  } catch (_) {
    throw 'error';
  }
  final DbRow data;
  try {
    final res = await db.functions.invoke('parent-password-login', body: {'phone': phone, 'password': password});
    data = Map<String, dynamic>.from(res.data as Map);
  } catch (_) {
    throw 'error';
  }
  if (data['result'] != 'ok') throw '${data['result'] ?? 'error'}';
  try {
    await db.auth.signInWithPassword(phone: '${data['phone']}', password: '${data['key']}');
  } catch (_) {
    throw 'error';
  }
}

// Whether the signed-in parent has chosen their own password yet.
Future<bool> parentHasOwnPassword() async => (await db.auth.getUser()).user?.userMetadata?['custom_password'] == true;

// After this, login codes from the school stop working for them.
Future<void> setParentPassword(String password) async => await db.auth.updateUser(UserAttributes(password: password, data: {'custom_password': true}));

// One of the parent's children, with their school and newest class.
class Child {
  Child({required this.student, required this.school, this.sessionId, this.sessionName, this.sessionStart});
  final Student student;
  final DbRow school;
  final String? sessionId, sessionStart;
  final String? sessionName;
  String get id => student.id;
  String get name => student.name;
  String get first => name.split(' ').first;
  String get schoolId => '${student.raw['school_id']}';
  String get schoolName => '${school['short_name'] ?? school['name'] ?? ''}'.trim();
  String? get schoolPhone => (school['phone'] as String?)?.trim().isEmpty ?? true ? null : (school['phone'] as String).trim();
}

List<String> linkedChildIds(List<DbRow> profile) => {
  for (final row in profile)
    for (final child in row['children'] as List)
      child['id'] as String,
}.toList();

Future<List<Child>> _parentFamily() async {
  // Scope both reads to this session's linked children. Asking PostgREST for
  // the entire student list used to evaluate access for every pupil.
  final profile = await db.rpc('my_guardian_profile').select('children');
  final ids = linkedChildIds(profile);
  if (ids.isEmpty) return [];
  final kids = await db
      .from('students')
      .select('id, name, admission_no, photo_path, school_id, enrolments:student_enrolments(class, section, status, session:academic_sessions(id, name, starts_on))')
      .inFilter('id', ids)
      .order('name');
  final schoolIds = {for (final k in kids) '${k['school_id']}'}.toList();
  const fields = 'id, name, short_name, logo_path, hero_video_path, hero_poster_path, theme_color, upi_id, upi_name, address, city, state, pincode, phone, phone_2, email';
  Future<List<DbRow>> schoolsForFamily() async {
    if (schoolIds.isEmpty) return [];
    try {
      return await db.from('schools').select('$fields, upi_mcc').inFilter('id', schoolIds);
    } on PostgrestException catch (e) {
      // Older deployments don't have merchant codes yet.
      if (e.code != '42703' || !e.message.contains('upi_mcc')) rethrow;
      return await db.from('schools').select(fields).inFilter('id', schoolIds);
    }
  }
  final schools = await schoolsForFamily();
  final bySchool = {for (final s in schools) '${s['id']}': s};
  final children = <Child>[];
  for (final k in kids) {
    // The newest session they're enrolled in.
    final enrolments = [for (final e in (k['enrolments'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)]
      ..sort((a, b) => '${(b['session'] as Map?)?['name']}'.compareTo('${(a['session'] as Map?)?['name']}'));
    final e = enrolments.firstOrNull ?? const <String, dynamic>{};
    final session = e['session'] as Map?;
    children.add(
      Child(
        student: Student(Map<String, dynamic>.from(k)..remove('enrolments'), {'class': e['class'], 'section': e['section'], 'status': 'active'}, null),
        school: bySchool['${k['school_id']}'] ?? const {},
        sessionId: session?['id'] as String?,
        sessionStart: session?['starts_on'] as String?,
        sessionName: session?['name'] as String?,
      ),
    );
  }
  // Keep the dashboard usable with initials if photo storage is slow.
  await addPhotoLinks([for (final c in children) c.student]).timeout(const Duration(seconds: 3), onTimeout: () {});
  return children;
}

List<DbRow> _rows(Object? data) => [for (final r in (data as List? ?? const [])) Map<String, dynamic>.from(r as Map)];

// Per child and section (fees, homework, inbox, notices…): how many things
// are new since the parent last looked, and when that was.
Future<List<DbRow>> _parentUnread() async => _rows(await db.rpc('parent_unread'));

Future<void> markParentSeen(String studentId, String section) async => await db.rpc('mark_parent_seen', params: {'student': studentId, 'p_section': section});

// This session's homework for the child (their class, or just for them).
Future<List<DbRow>> _childHomework(String studentId) async => _rows(await db.rpc('child_homework', params: {'student': studentId}));

// The month's marked days ({day, status}) for the child.
Future<List<DbRow>> _attendanceMonth(String studentId, String day) async => _rows(await db.rpc('attendance_month', params: {'student': studentId, 'month': day}));

// Leave or a certificate; it shows in the conversation as a card.
Future<void> createRequest(String studentId, {required String kind, required String subject, String? body, String? leaveFrom, String? leaveTo, String? certificateType}) async => await db.rpc(
  'create_request',
  params: {
    'p_student': studentId,
    'p_kind': kind,
    'p_subject': subject,
    'p_body': (body ?? '').trim().isEmpty ? null : body!.trim(),
    'p_leave_from': leaveFrom,
    'p_leave_to': leaveTo,
    'p_certificate_type': certificateType,
  },
);

// The exam schedule, the weekly timetable and the syllabus for the child.
Future<List<DbRow>> _childDatesheet(String studentId) async => _rows(await db.rpc('child_datesheet', params: {'student': studentId}));
Future<List<DbRow>> _childTimetable(String studentId) async => _rows(await db.rpc('child_timetable', params: {'student': studentId}));
Future<List<DbRow>> _childSyllabus(String studentId) async => _rows(await db.rpc('child_syllabus', params: {'student': studentId}));

// The school calendar for parents (holidays, exams, events, meetings) from
// last year to next, plus notices that carry a date.
Future<List<DbRow>> _schoolCalendar(String schoolId) async {
  final y = DateTime.now().year;
  return _rows(
    await db.from('calendar_events').select('*').eq('school_id', schoolId).eq('for_parents', true).gte('starts_on', '${y - 1}-01-01').lte('starts_on', '${y + 1}-12-31').order('starts_on').limit(1000),
  );
}

// The parent's own record: name, Parent ID, phone, email, ID (last 4),
// address, photo, and the children linked to them.
Future<DbRow?> _myGuardian() async {
  final rows = _rows(await db.rpc('my_guardian_profile'));
  if (rows.isEmpty) return null;
  final me = {
    ...rows.first,
    'children': [for (final r in rows) ...(r['children'] as List? ?? const [])],
  };
  final path = me['photo_path'] as String?;
  if (path != null && path.isNotEmpty) {
    try {
      me['photo_src'] = await db.storage.from('photos').createSignedUrl(path, 3600);
    } catch (_) {}
  }
  return me;
}

Future<void> saveMyGuardian({required String name, required String email, required String idType, required String idLast4, required String address}) async =>
    await db.rpc('update_my_guardian', params: {'p_name': name, 'p_email': email, 'p_id_type': idType, 'p_id_last4': idLast4, 'p_address': address});

// A new photo (already made small): uploaded, then set on their record.
Future<String> saveMyGuardianPhoto(DbRow me, Uint8List jpeg) async {
  final path = '${me['school_id']}/guardians/${me['id']}-${DateTime.now().millisecondsSinceEpoch}.jpg';
  await db.storage.from('photos').uploadBinary(path, jpeg, fileOptions: const FileOptions(contentType: 'image/jpeg'));
  await db.rpc('set_my_guardian_photo', params: {'p_school': me['school_id'], 'p_path': path});
  return db.storage.from('photos').createSignedUrl(path, 3600);
}

// Deletes the signed-in person's account (the delete-account function).
Future<void> deleteMyAccount() async => await db.functions.invoke('delete-account', body: {'confirm': 'DELETE'});

// Swappable so previews (test/preview_test.dart) can show sample data.
Future<List<Child>> Function() parentFamily = _parentFamily;
Future<List<DbRow>> Function() parentUnread = _parentUnread;
Future<List<DbRow>> Function(String studentId) childHomework = _childHomework;
Future<List<DbRow>> Function(String studentId, String day) attendanceMonth = _attendanceMonth;
Future<List<DbRow>> Function(String studentId) childDatesheet = _childDatesheet;
Future<List<DbRow>> Function(String studentId) childTimetable = _childTimetable;
Future<List<DbRow>> Function(String studentId) childSyllabus = _childSyllabus;
Future<List<DbRow>> Function(String schoolId) schoolCalendar = _schoolCalendar;
Future<DbRow?> Function() myGuardian = _myGuardian;
