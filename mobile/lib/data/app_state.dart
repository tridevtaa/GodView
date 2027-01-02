import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import 'ai_employee.dart' show waNews;
import 'api.dart';
import 'models.dart';

// Everything a signed-in staff member's screens share: who they are, which
// school and session are open, and that session's students.
class AppState extends ChangeNotifier {
  AppState({required this.user, required this.memberships, required this.membership}) {
    useAccent(membership.school.raw['theme_color'] as String?);
  }

  final User user;
  final List<Membership> memberships;
  Membership membership;

  List<AcademicSession> sessions = [];
  AcademicSession? session;
  Map<String, Grade> grades = {};
  List<Student>? students; // null until the first load
  Map<String, int> perms = {};
  List<DbRow> classTeacherOf = []; // teachers: classes they mark attendance for
  // Keep IDs only for the signed-in school and current session.
  final _recent = <String>[];
  void rememberStudent(String id) {
    _recent.remove(id);
    _recent.insert(0, id);
    if (_recent.length > 8) _recent.removeLast();
    notifyListeners();
  }

  List<Student> get recentStudents {
    final byId = {for (final s in students ?? const <Student>[]) if (s.status != 'left' && _recent.contains(s.id)) s.id: s};
    return _recent.map((id) => byId[id]).whereType<Student>().toList();
  }

  int inboxCount = 0; // conversations with unread messages or open requests
  int waCount = 0; // who waits for an answer on the school's WhatsApp
  String? error;
  bool loading = false;

  School get school => membership.school;
  String get role => membership.role;
  bool get leads => role != 'teacher';
  int level(String area) => perms[area] ?? defaultLevel(role, area);
  // Demi, the assistant: Premium schools.
  bool get hasDemi => school.raw['plan'] == 'premium' && level('assistant') >= 1;
  // The school's AI employee: for the people who run it, who the owner names.
  // (No ai_name at all: the database doesn't have her yet.)
  bool get hasEmployee => (isAdmin || role == 'principal') && school.raw.containsKey('ai_name');
  String? get employeeName => school.raw['ai_name'] as String?;
  void setEmployeeName(String name) {
    school.raw['ai_name'] = name;
    notifyListeners();
  }

  bool get seesFees => level('fees') >= 1;
  bool get collectsFees => level('fees') >= 2;
  // Teachers mark only the classes they're class teacher of; leads see all.
  bool get seesAttendance => (leads || classTeacherOf.isNotEmpty) && level('attendance') >= 1;
  bool get marksAttendance => level('attendance') >= 2;
  bool get isAdmin => role == 'owner' || role == 'admin';
  String get email => (user.email ?? '').toLowerCase();
  // Entering marks: teachers for their classes, the office for any class.
  bool get writesResults => level('results') >= 2;
  // The principal and academic head: every class's results, read only.
  bool get reviewsResults => !writesResults && leads && level('results') >= 1;
  bool get seesResults => writesResults || reviewsResults;
  // Principal, accountant, academic head and receptionist: the whole school, read only.
  bool get readsAll => role == 'principal' || role == 'accountant' || role == 'academic_head' || role == 'receptionist';
  // Homework and parent chats (not the accountant, academic head or receptionist).
  bool get classroom => role != 'accountant' && role != 'academic_head' && role != 'receptionist';
  // Teachers give homework; leads read it, as on the web.
  bool get givesHomework => role == 'teacher';
  bool get writesMessages => classroom && !readsAll;
  bool get seesNotices => level('notices') >= 1;
  // The Planner, as on the web: owners and admins keep the calendar; teachers
  // and admins add exams and syllabus for their classes; a class's timetable
  // is set by admins or that class's own class teacher. The principal,
  // accountant and academic head read.
  bool get editsCalendar => isAdmin;
  // Adding and editing students: owners and admins, as on the web.
  bool get editsStudents => isAdmin && session != null;
  bool get writesPlanner => !readsAll;
  bool setsTimetable(String klass, String section) =>
      !readsAll && (isAdmin || classTeacherOf.any((c) => c['class'] == klass && ('${c['section'] ?? ''}'.isEmpty || c['section'] == section)));
  bool get postsNotices => level('notices') >= 2;
  String get displayName =>
      membership.fullName ?? (user.userMetadata?['full_name'] as String?) ?? (user.userMetadata?['name'] as String?) ?? user.email ?? '';

  static const _chosenKey = 'godview.school';

  static Future<String?> chosenSchool() async => (await SharedPreferences.getInstance()).getString(_chosenKey);

  int _loadId = 0;
  int _inboxId = 0;

  Future<void> switchSchool(Membership m) async {
    ++_inboxId;
    _recent.clear();
    membership = m;
    useAccent(m.school.raw['theme_color'] as String?);
    sessions = [];
    session = null;
    grades = {};
    perms = {};
    classTeacherOf = [];
    inboxCount = 0;
    waCount = 0;
    students = null;
    final refresh = load();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (school.id == m.school.id) await prefs.setString(_chosenKey, m.school.id);
    } catch (_) {
      // Preference storage is optional.
    }
    await refresh;
  }

  Future<void> load() async {
    final request = ++_loadId;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final schoolId = school.id;
      final results = await Future.wait([listSessions(schoolId), listGrades(schoolId).catchError((_) => <Grade>[]), myPermissions(schoolId, role)]);
      if (request != _loadId) return;
      sessions = results[0] as List<AcademicSession>;
      grades = {for (final g in results[1] as List<Grade>) g.code: g};
      perms = results[2] as Map<String, int>;
      final next = currentSession(sessions);
      if (session?.id != next?.id) _recent.clear();
      session = next;
      if (!leads && session != null) {
        final classes = await myClassTeacherOf(schoolId, session!.id, user.email ?? '').catchError((_) => <DbRow>[]);
        if (request != _loadId) return;
        classTeacherOf = classes;
      }
      if (classroom) unawaited(refreshInbox());
      unawaited(refreshWa());
      if (session == null) {
        students = [];
      } else {
        final list = await loadStudents(schoolId, session!.id);
        if (request != _loadId) return;
        list.sort(_byClass);
        students = list;
        loading = false;
        notifyListeners();
        await addPhotoLinks(list);
      }
    } catch (e) {
      if (request != _loadId) return;
      error = 'Couldn’t load students. Check your internet and try again.';
    }
    if (request != _loadId) return;
    loading = false;
    notifyListeners();
  }

  Future<void> refreshInbox([List<DbRow>? rows]) async {
    final request = ++_inboxId;
    try {
      rows ??= await staffInbox(school.id);
      if (request != _inboxId) return;
      final n = rows.where((t) => _int(t['unread']) > 0 || _int(t['open_requests']) > 0).length;
      if (n != inboxCount) {
        inboxCount = n;
        notifyListeners();
      }
    } catch (_) {}
  }

  // Gives back what it found: null if there is no number, or no answer now
  Future<DbRow?> refreshWa() async {
    final at = school.id;
    if (!hasEmployee || school.raw['plan'] != 'premium') return null;
    try {
      final r = await waNews(at);
      if (school.id != at) return null;
      final n = _int(r?['count'] ?? 0);
      if (n != waCount) {
        waCount = n;
        notifyListeners();
      }
      return r;
    } catch (_) {
      return null;
    }
  }

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  // "Grade 5" for "5", or the school's own name for the grade.
  String gradeLabel(String code) => grades[code]?.label ?? (RegExp(r'^\d+$').hasMatch(code) ? 'Grade $code' : code);

  String classText(String code, [String? section]) => section == null || section.isEmpty ? gradeLabel(code) : '${gradeLabel(code)} · $section';

  // The school's own order when it has one, else Nursery, KG, then 1 to 12.
  num gradeRank(String code) {
    final g = grades[code];
    if (g != null) return g.sort;
    if (RegExp(r'^nursery$', caseSensitive: false).hasMatch(code)) return -3;
    final kg = RegExp(r'^kg\s*(\d)$', caseSensitive: false).firstMatch(code);
    if (kg != null) return -3 + int.parse(kg.group(1)!);
    return int.tryParse(code) ?? 100;
  }

  // A student just added or edited, in its place on the list.
  void putStudent(Student s) {
    final list = [...?students]..removeWhere((x) => x.id == s.id);
    list
      ..add(s)
      ..sort(_byClass);
    students = list;
    notifyListeners();
  }

  int _byClass(Student a, Student b) {
    final r = gradeRank(a.klass).compareTo(gradeRank(b.klass));
    if (r != 0) return r;
    final s = (a.section ?? '').compareTo(b.section ?? '');
    if (s != 0) return s;
    final ra = int.tryParse(a.rollNo ?? ''), rb = int.tryParse(b.rollNo ?? '');
    if (ra != null && rb != null && ra != rb) return ra.compareTo(rb);
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
