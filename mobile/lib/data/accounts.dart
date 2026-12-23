import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../push.dart';
import '../theme.dart' show useMyAccent;
import 'api.dart';
import 'widget_sync.dart';

// The accounts signed in on this phone, so people can switch between them
// without signing out (like Instagram; the website keeps the same list in
// data/accounts.js). Each is saved with its newest session every time that
// is renewed (AuthGate). One whose sign-in has ended keeps its name here
// and asks them to log in again.
class SavedAccount {
  const SavedAccount({required this.id, required this.name, required this.sub, required this.parent, this.session});
  final String id, name, sub;
  final bool parent;
  final String? session;

  factory SavedAccount.of(Session s) {
    final u = s.user, meta = u.userMetadata ?? const {};
    final parent = (u.email ?? '').isEmpty;
    final d = (u.phone ?? '').replaceAll(RegExp(r'\D'), '');
    final ten = d.length > 10 ? d.substring(d.length - 10) : d;
    return SavedAccount(
      id: u.id,
      name: parent ? (ten.length == 10 ? '${ten.substring(0, 5)} ${ten.substring(5)}' : ten) : '${meta['full_name'] ?? meta['name'] ?? u.email}',
      sub: parent ? 'Parent' : u.email!,
      parent: parent,
      session: jsonEncode(s.toJson()),
    );
  }
  factory SavedAccount.from(Map<String, dynamic> j) =>
      SavedAccount(id: '${j['id']}', name: '${j['name']}', sub: '${j['sub']}', parent: j['parent'] == true, session: j['session'] as String?);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'sub': sub, 'parent': parent, 'session': session};
  SavedAccount ended() => SavedAccount(id: id, name: name, sub: sub, parent: parent);
}

enum Switched { yes, loginAgain, offline }

class Accounts {
  static const _key = 'godview.accounts';
  static const _max = 6;

  // One change at a time, so two saves never lose each other's.
  static Future<void> _last = Future.value();
  static Future<void> _change(List<SavedAccount> Function(List<SavedAccount>) f) => _last = _last.then((_) async {
    try {
      final next = f(await all()).take(_max);
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode([for (final a in next) a.toJson()]));
    } catch (_) {}
  });

  static Future<List<SavedAccount>> all() async {
    try {
      final text = (await SharedPreferences.getInstance()).getString(_key);
      return [for (final j in jsonDecode(text ?? '[]') as List) SavedAccount.from(Map<String, dynamic>.from(j as Map))];
    } catch (_) {
      return [];
    }
  }

  static Future<List<SavedAccount>> others([String? id]) async {
    await _last;
    return [for (final a in await all()) if (a.id != id) a];
  }

  static Future<void> save(Session s) {
    final a = SavedAccount.of(s);
    return _change((l) => [a, for (final x in l) if (x.id != a.id) x]);
  }

  static Future<void> forget(String? id) => _change((l) => [for (final x in l) if (x.id != id) x]);

  // Signed out for good, not just hidden (best effort).
  static Future<void> remove(SavedAccount a) async {
    await forget(a.id);
    try {
      final jwt = (jsonDecode(a.session!) as Map)['access_token'] as String;
      await db.auth.admin.signOut(jwt, scope: SignOutScope.local);
    } catch (_) {}
  }

  // Opens another account. AuthGate sees the new person and opens their
  // app; if it can't be opened, the one that was open stays.
  static Future<Switched> open(SavedAccount a) async {
    if (a.session == null) return Switched.loginAgain;
    final before = db.auth.currentSession;
    if (before != null) await save(before);
    try {
      await db.auth.recoverSession(a.session!);
    } on AuthRetryableFetchException {
      return Switched.offline;
    } on AuthException {
      // Their sign-in has ended, which also closed the open one: bring it back.
      await _change((l) => [for (final x in l) x.id == a.id ? x.ended() : x]);
      if (before != null) await db.auth.recoverSession(jsonEncode(before.toJson())).then((_) {}, onError: (_) {});
      return Switched.loginAgain;
    } catch (_) {
      return Switched.offline;
    }
    if (before != null && before.user.id != a.id) {
      useMyAccent(null);
      unawaited(WidgetSync.clear());
      unawaited(Push.release(before.accessToken));
    }
    return Switched.yes;
  }
}

String? currentUserId() {
  try {
    return db.auth.currentUser?.id;
  } catch (_) {
    return null; // previews and tests run without a backend
  }
}
