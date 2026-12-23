import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import 'api.dart';
import 'models.dart';

// A staff member's own profile (the website's data/profile.js): their
// membership, their staff record when they have one, and for teachers their
// classes this session and any class request waiting. Variables, so
// previews can stand in.

class MyStaffProfile {
  MyStaffProfile({required this.member, this.staff, this.classes = const [], this.request});
  DbRow member;
  DbRow? staff;
  List<DbRow> classes;
  DbRow? request; // their latest class request

  List<DbRow>? get waiting => request?['status'] == 'pending' ? [for (final c in request!['classes'] as List? ?? const []) DbRow.from(c as Map)] : null;
}

Future<MyStaffProfile> Function(String schoolId, String email, String? sessionId) loadMyProfile = (school, email, session) async {
  final got = await Future.wait<List<DbRow>>([
    db.from('school_members').select('full_name, designation, phone, role').eq('school_id', school).eq('email', email).limit(1),
    db.rpc('my_staff_record', params: {'p_school': school}).then((r) => List<DbRow>.from(r as List)),
    if (session == null) Future.value(<DbRow>[]) else db.from('teacher_classes').select('id, class, section, is_class_teacher').eq('school_id', school).eq('session_id', session).eq('email', email),
    db.from('class_allocation_requests').select('*').eq('school_id', school).eq('email', email).order('created_at', ascending: false).limit(1),
  ]);
  final staff = got[1].firstOrNull;
  if (staff?['photo_path'] != null) {
    staff!['photo_src'] = await db.storage.from('photos').createSignedUrl('${staff['photo_path']}', 3600).then<String?>((u) => u, onError: (_) => null);
  }
  return MyStaffProfile(member: got[0].firstOrNull ?? {}, staff: staff, classes: got[2], request: got[3].firstOrNull);
};

Future<void> Function(String schoolId, Map<String, String> f) saveMyProfile = (school, f) => db.rpc('update_my_profile', params: {
  'p_school': school,
  'p_full_name': f['name'],
  'p_designation': f['designation'],
  'p_phone': f['phone'],
  'p_id_type': f['id_type'],
  'p_id_last4': f['id_last4'],
  'p_emergency_name': f['emergency_name'],
  'p_emergency_phone': f['emergency_phone'],
  'p_qualification': f['qualification'],
  'p_subjects': f['subjects'],
  'p_joining_date': (f['joining_date'] ?? '').isEmpty ? null : f['joining_date'],
});

Future<String> Function(String schoolId, String staffId, Uint8List jpeg) saveMyStaffPhoto = (school, staff, jpeg) async {
  final path = '$school/employees/$staff-${DateTime.now().millisecondsSinceEpoch}.jpg';
  await db.storage.from('photos').uploadBinary(path, jpeg, fileOptions: const FileOptions(contentType: 'image/jpeg'));
  await db.rpc('set_my_photo', params: {'p_school': school, 'p_path': path});
  return db.storage.from('photos').createSignedUrl(path, 3600);
};

// The whole list of classes they teach; the owner approves it.
Future<void> Function(String schoolId, List<DbRow> classes) requestMyClasses =
    (school, classes) => db.rpc('request_class_allocation', params: {'p_school_id': school, 'p_classes': classes, 'p_subjects': '', 'p_note': ''});
