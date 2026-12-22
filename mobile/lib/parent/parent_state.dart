import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../theme.dart';
import 'parent_api.dart';

// What a signed-in parent's screens share: their phone, their children,
// which child is open, and what's new for each (the red counts).
class ParentState extends ChangeNotifier {
  ParentState({required String phone}) : me = toIndian(phone);

  Set<String> muted = {};
  String get _badgeKey => 'godview.parent.badges.$me';

  Future<void> setBadge(String section, bool enabled) async {
    final next = {...muted};
    if (enabled) {
      next.remove(section);
    } else {
      next.add(section);
    }
    final ok = await (await SharedPreferences.getInstance()).setStringList(_badgeKey, next.toList());
    if (!ok) throw StateError('Preferences unavailable');
    muted = next;
    notifyListeners();
  }

  final String me; // +91…, how their messages are signed
  List<Child>? children; // null until loaded
  String? childId;
  Map<String, Map<String, Grade>> gradesBySchool = {};
  int _familyRequest = 0;
  String? error;
  // "<child>:<section>" -> (unread, seen_at), from the database.
  Map<String, (int, String?)> unread = {};
  // When each section was last seen before this visit, to mark items New.
  final _since = <String, String?>{};

  Child? get child => children?.where((c) => c.id == childId).firstOrNull;

  static const _childKey = 'godview.child';

  Future<void> load() async {
    final request = ++_familyRequest;
    error = null;
    notifyListeners();
    try {
      final kids = await parentFamily();
      final schools = kids.map((k) => k.schoolId).toSet();
      final labels = await Future.wait(
        schools.map((id) async {
          try {
            final grades = await listGrades(id);
            return MapEntry(id, {for (final g in grades) g.code: g});
          } catch (_) {
            return MapEntry(id, gradesBySchool[id] ?? <String, Grade>{});
          }
        }),
      );
      final prefs = await SharedPreferences.getInstance();
      final kept = prefs.getString(_childKey);
      muted = prefs.getStringList(_badgeKey)?.toSet() ?? {};
      if (request != _familyRequest) return;
      gradesBySchool = Map.fromEntries(labels);
      children = kids;
      childId = kids.any((k) => k.id == (childId ?? kept)) ? (childId ?? kept) : kids.firstOrNull?.id;
      useAccent(child?.school['theme_color'] as String?);
    } catch (_) {
      if (request != _familyRequest) return;
      error = 'Couldn’t load your children’s details. Check your internet and try again.';
    }
    notifyListeners();
    await loadUnread();
  }

  Future<void> loadUnread() async {
    try {
      final rows = await parentUnread();
      unread = {for (final r in rows) '${r['student_id']}:${r['section']}': ((r['unread'] as num?)?.toInt() ?? int.tryParse('${r['unread']}') ?? 0, r['seen_at'] as String?)};
      notifyListeners();
    } catch (_) {}
  }

  void pick(String id) {
    if (id == childId || (children != null && !children!.any((c) => c.id == id))) return;
    childId = id;
    useAccent(child?.school['theme_color'] as String?); // children can be at different schools
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setString(_childKey, id));
  }

  int count(String section, [String? id]) => muted.contains(section) ? 0 : unread['${id ?? childId}:$section']?.$1 ?? 0;
  int total(String id) => ['fees', 'results', 'homework', 'datesheet', 'inbox', 'notices'].fold(0, (t, s) => t + count(s, id));

  // Opening a section marks it seen; the time before is kept to show New.
  void enter(String section) {
    final id = childId;
    if (id == null) return;
    final key = '$id:$section';
    final was = unread[key];
    _since.putIfAbsent(key, () => was?.$2);
    if (was == null || (was.$1 == 0 && was.$2 != null)) return;
    unread = {...unread, key: (0, DateTime.now().toUtc().toIso8601String())};
    notifyListeners();
    markParentSeen(id, section).catchError((_) {});
  }

  // Newer than the parent's last visit to this section (never on a first
  // visit, when everything would be new).
  bool isNew(String section, Object? when) {
    final since = _since['$childId:$section'];
    return when != null && since != null && '$when'.compareTo(since) > 0;
  }

  String classText(Child c) {
    String gradeLabel(String code) => gradesBySchool[c.schoolId]?[code]?.label ?? (RegExp(r'^\d+$').hasMatch(code) ? 'Grade $code' : code);
    final s = c.student;
    if (s.klass.isEmpty) return '';
    return s.section == null ? gradeLabel(s.klass) : '${gradeLabel(s.klass)} · ${s.section}';
  }
}

class ParentScope extends InheritedNotifier<ParentState> {
  const ParentScope({super.key, required ParentState state, required super.child}) : super(notifier: state);

  static ParentState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ParentScope>()!.notifier!;
}
