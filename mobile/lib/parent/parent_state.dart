import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, AuthRetryableFetchException, PostgrestException;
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
  bool loading = false;
  // "<child>:<section>" -> (unread, seen_at), from the database.
  Map<String, (int, String?)> unread = {};
  // When each section was last seen before this visit, to mark items New.
  final _since = <String, String?>{};

  Child? get child => children?.where((c) => c.id == childId).firstOrNull;

  static const _childKey = 'godview.child';

  static bool _temporary(Object e) =>
      e is SocketException || e is TimeoutException || e is AuthRetryableFetchException ||
      (e is PostgrestException && const {'502', '503', '504', 'PGRST000', 'PGRST001', 'PGRST002', 'PGRST003'}.contains(e.code));

  Future<void> load() async {
    final request = ++_familyRequest;
    loading = true;
    notifyListeners();
    try {
      // Retry this read only. A newer refresh always wins.
      Future<List<Child>> fetch() => parentFamily().timeout(const Duration(seconds: 12));
      List<Child> kids;
      try {
        kids = await fetch();
      } catch (e) {
        if (!_temporary(e)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 750));
        if (request != _familyRequest) return;
        kids = await fetch();
      }
      if (request != _familyRequest) return;
      final schools = kids.map((k) => k.schoolId).toSet();
      final labels = await Future.wait(
        schools.map((id) async {
          try {
            final grades = await listGrades(id).timeout(const Duration(seconds: 4));
            return MapEntry(id, {for (final g in grades) g.code: g});
          } catch (_) {
            return MapEntry(id, gradesBySchool[id] ?? <String, Grade>{});
          }
        }),
      );
      final prefs = await SharedPreferences.getInstance();
      if (request != _familyRequest) return;
      final saved = prefs.get(_childKey);
      final kept = saved is String ? saved : null;
      final badges = prefs.get(_badgeKey);
      muted = badges is List ? badges.whereType<String>().toSet() : {};
      gradesBySchool = Map.fromEntries(labels);
      error = null;
      children = kids;
      childId = kids.any((k) => k.id == (childId ?? kept)) ? (childId ?? kept) : kids.firstOrNull?.id;
      useAccent(child?.school['theme_color'] as String?);
    } catch (e, stack) {
      if (request != _familyRequest) return;
      if (kDebugMode) {
        // Never log account data, request URLs, response bodies or tokens.
        final code = switch (e) {
          PostgrestException() => e.code,
          AuthException() => e.statusCode,
          SocketException() => e.osError?.errorCode,
          _ => null,
        };
        final location = stack.toString().split('\n').where((line) => line.contains('package:godview/')).take(2).join(' ');
        debugPrint('Parent load failed: ${e.runtimeType} code=$code $location');
      }
      error = switch (e) {
        PostgrestException(code: '57014') => 'The school records took too long to load. Please try again.',
        _ when _temporary(e) => 'Couldn’t reach Godview. Check your connection and try again.',
        AuthException() => 'Couldn’t verify your sign-in. Please try again.',
        _ => 'Couldn’t load your children’s details. Please try again.',
      };
    }
    loading = false;
    notifyListeners();
    if (child != null) await loadUnread();
  }

  bool _readingBadges = false;

  Future<void> loadUnread() async {
    if (_readingBadges || loading || child == null) return;
    _readingBadges = true;
    try {
      final rows = await parentUnread();
      unread = {for (final r in rows) '${r['student_id']}:${r['section']}': ((r['unread'] as num?)?.toInt() ?? int.tryParse('${r['unread']}') ?? 0, r['seen_at'] as String?)};
      notifyListeners();
    } catch (_) {
      // Keep the last count if a refresh fails.
    } finally {
      _readingBadges = false;
    }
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
