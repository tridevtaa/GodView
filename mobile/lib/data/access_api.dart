import 'api.dart';
import 'models.dart';

// App access: who can sign in, as what, and what each role or person can do.
// Owners only; the database checks every change (the website's TeamPage.jsx
// uses the same tables). Variables, so previews can stand in.

class AccessData {
  AccessData({required this.members, this.classes = const [], this.requests = const [], this.classRequests = const [], this.exports = const [], Map<String, Map<String, int>>? roles, this.exceptions = const {}}) : roles = roles ?? {};
  final List<DbRow> members;
  final List<DbRow> classes; // each teacher's classes this session
  final List<DbRow> requests, classRequests, exports; // waiting for an answer
  final Map<String, Map<String, int>> roles; // role: { area: level }, where the owner set one
  final Map<String, Map<String, int>> exceptions; // email: { area: level }

  int roleLevel(String role, String area) => roles[role]?[area] ?? defaultLevel(role, area);
  int get waiting => requests.length + classRequests.length + exports.length;
}

Future<AccessData> Function(String schoolId, String? sessionId) loadAccess = (id, session) async {
  final got = await Future.wait<List<DbRow>>([
    db.from('school_members').select('*').eq('school_id', id).order('email'),
    if (session == null) Future.value(<DbRow>[]) else db.from('teacher_classes').select('*').eq('school_id', id).eq('session_id', session).order('class'),
    db.from('access_requests').select('*').eq('school_id', id).eq('status', 'pending').order('created_at'),
    db.from('class_allocation_requests').select('*').eq('school_id', id).eq('status', 'pending').order('created_at'),
    db.from('export_requests').select('*').eq('school_id', id).eq('status', 'pending').order('created_at'),
    db.from('role_permissions').select('role, area, level').eq('school_id', id),
    db.from('member_permissions').select('email, area, level').eq('school_id', id),
  ]);
  Map<String, Map<String, int>> levels(List<DbRow> rows, String by) {
    final out = <String, Map<String, int>>{};
    for (final r in rows) {
      (out['${r[by]}'] ??= {})['${r['area']}'] = (r['level'] as num).toInt();
    }
    return out;
  }

  return AccessData(members: got[0], classes: got[1], requests: got[2], classRequests: got[3], exports: got[4], roles: levels(got[5], 'role'), exceptions: levels(got[6], 'email'));
};

// classes: a teacher's, as the owner left them (null when they asked for none)
Future<void> Function(String id, String role, List<DbRow>? classes) approveAccess = (id, role, classes) => db.rpc('approve_access_request', params: {'request': id, 'as_role': role, 'classes': ?classes});
Future<void> Function(String id, List<DbRow> classes) approveClasses = (id, classes) => db.rpc('approve_class_allocation', params: {'request': id, 'classes': classes});

// table: the kind of request; decided: approved or rejected
Future<void> Function(String table, String id, String decided, String me) decideRequest = (table, id, decided, me) async {
  final rows = await db.from(table).update({'status': decided, 'decided_by': me, 'decided_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id).select('id');
  _changed(rows);
};

// The database quietly skips rows someone may not change; say so instead of
// showing it as done.
void _changed(List<DbRow> rows) {
  if (rows.isEmpty) throw StateError('nothing changed');
}

Future<void> Function(String schoolId, String email, String role, String name, String designation) addStaffAccess = (id, email, role, name, designation) => db
    .from('school_members')
    .insert({'school_id': id, 'email': email.trim().toLowerCase(), 'role': role, 'full_name': _text(name), 'designation': _text(designation)});
String? _text(String s) => s.trim().isEmpty ? null : s.trim();

Future<void> Function(String schoolId, String email, String role) setStaffRole = (id, email, role) async =>
    _changed(await db.from('school_members').update({'role': role}).eq('school_id', id).eq('email', email).select('email'));

// They can't sign in; their staff profile stays.
Future<void> Function(String schoolId, String email) removeStaffAccess = (id, email) async =>
    _changed(await db.from('school_members').delete().eq('school_id', id).eq('email', email).select('email'));

Future<void> Function(String schoolId, String role, String area, int level) saveRoleLevel = (id, role, area, level) =>
    db.from('role_permissions').upsert({'school_id': id, 'role': role, 'area': area, 'level': level}, onConflict: 'school_id,role,area');

// level null: back to the role's setting.
Future<void> Function(String schoolId, String email, String area, int? level) saveMemberLevel = (id, email, area, level) => level == null
    ? db.from('member_permissions').delete().eq('school_id', id).eq('email', email).eq('area', area)
    : db.from('member_permissions').upsert({'school_id': id, 'email': email, 'area': area, 'level': level}, onConflict: 'school_id,email,area');

Future<void> Function(String schoolId, String sessionId, String email, String klass, String? section) addTeacherClass = (id, session, email, klass, section) =>
    db.from('teacher_classes').insert({'school_id': id, 'session_id': session, 'email': email, 'class': klass, 'section': section});
Future<void> Function(String id) removeTeacherClass = (id) async => _changed(await db.from('teacher_classes').delete().eq('id', id).select('id'));
Future<void> Function(String id, bool on) setClassTeacher = (id, on) async => _changed(await db.from('teacher_classes').update({'is_class_teacher': on}).eq('id', id).select('id'));

Future<String> Function(String path) staffDocumentUrl = (path) => db.storage.from('staff-documents').createSignedUrl(path, 600);
