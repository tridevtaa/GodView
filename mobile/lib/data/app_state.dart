import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'models.dart';

// Everything a signed-in staff member's screens share: who they are, which
// school and session are open, and that session's students.
class AppState extends ChangeNotifier {
  AppState({required this.user, required this.memberships, required this.membership});

  final User user;
  final List<Membership> memberships;
  Membership membership;

  List<AcademicSession> sessions = [];
  AcademicSession? session;
  Map<String, Grade> grades = {};
  List<Student>? students; // null until the first load
  Map<String, int> perms = {};
  List<DbRow> classTeacherOf = []; // teachers: classes they mark attendance for
  String? error;
  bool loading = false;

  School get school => membership.school;
  String get role => membership.role;
  bool get leads => role != 'teacher';
  int level(String area) => perms[area] ?? defaultLevel(role, area);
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
  bool get seesNotices => level('notices') >= 1;
  bool get postsNotices => level('notices') >= 2;
  String get displayName =>
      membership.fullName ?? (user.userMetadata?['full_name'] as String?) ?? (user.userMetadata?['name'] as String?) ?? user.email ?? '';

  static const _chosenKey = 'godview.school';

  static Future<String?> chosenSchool() async => (await SharedPreferences.getInstance()).getString(_chosenKey);

  Future<void> switchSchool(Membership m) async {
    membership = m;
    sessions = [];
    session = null;
    grades = {};
    perms = {};
    classTeacherOf = [];
    students = null;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString(_chosenKey, m.school.id);
    await load();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final schoolId = school.id;
      final results = await Future.wait([listSessions(schoolId), listGrades(schoolId).catchError((_) => <Grade>[]), myPermissions(schoolId, role)]);
      sessions = results[0] as List<AcademicSession>;
      grades = {for (final g in results[1] as List<Grade>) g.code: g};
      perms = results[2] as Map<String, int>;
      session = currentSession(sessions);
      if (!leads && session != null) {
        classTeacherOf = await myClassTeacherOf(schoolId, session!.id, user.email ?? '').catchError((_) => <DbRow>[]);
      }
      if (session == null) {
        students = [];
      } else {
        final list = await loadStudents(schoolId, session!.id);
        list.sort(_byClass);
        students = list;
        loading = false;
        notifyListeners();
        await addPhotoLinks(list);
      }
    } catch (e) {
      error = 'Couldn’t load students. Check your internet and try again.';
    }
    loading = false;
    notifyListeners();
  }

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
