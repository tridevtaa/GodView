import 'dart:async';
import 'data/widget_sync.dart';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SignOutScope;

import 'data/accounts.dart';
import 'data/api.dart';
import 'theme.dart' show useMyAccent;

// Notifications on this phone, as the Play app has them: Firebase hands us a
// token, the database keeps it against whoever is signed in
// (save_native_push_token), and the push-message function sends to it. Only
// Android for now; the iPhone needs Apple's push key first.
//
// A tapped notification carries the same link the web uses: ?thread= (a
// conversation), ?notice= (the noticeboard) or ?go= (a section).

const _tokenKey = 'godview.pushToken';

class PushTarget {
  const PushTarget({this.thread, this.notice, this.go, this.child, this.chat, this.brief = false});
  final String? thread, notice, go, child, chat; // child: which of a parent's children; chat: one on the school's WhatsApp
  final bool brief; // the AI staff: play today's brief

  static PushTarget? fromUrl(Object? url) {
    if (url is! String || url.isEmpty) return null;
    final q = Uri.parse(Uri.parse('https://godview.in').resolve(url).toString()).queryParameters;
    if (q['thread'] != null) return PushTarget(thread: q['thread']);
    if (q['notice'] != null) return PushTarget(notice: q['notice'], child: q['child']);
    if (q['go'] != null) return PushTarget(go: q['go'], child: q['child'], chat: q['chat'], brief: q['brief'] == '1');
    return null;
  }
}

class Push {
  static bool _ready = false;
  static bool get available => _ready;
  static Future<bool> registered() async {
    if (!_ready) return false;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized && (await SharedPreferences.getInstance()).containsKey(_tokenKey);
  }
  static Future<void> unsubscribe() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token != null) {
      await db.rpc('drop_push_subscription', params: {'p_endpoint': token});
      await prefs.remove(_tokenKey);
    }
    stopListening();
  }
  static final _subs = <StreamSubscription>[];

  // Once, before the app starts. Quietly off where Firebase isn't set up.
  static Future<void> init() async {
    if (!Platform.isAndroid) return;
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (_) {}
  }

  // After sign-in: ask (Android 13 and later show a prompt), save this
  // phone's token, and follow taps. onOpen gets where a tap should go;
  // onShown, a notification that came while the app was open.
  static Future<void> start({required void Function(PushTarget) onOpen, required void Function(String title, String body, PushTarget?) onShown}) async {
    if (!_ready) return;
    stopListening();
    final fm = FirebaseMessaging.instance;
    try {
      final perm = await fm.requestPermission();
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      // The registration token, as the Play app saves: push-message sends
      // to it (FCM v1 "token"). The newer register()/onRegistered give an
      // installation ID that only works once Firebase's direct-send is on.
      // ignore: deprecated_member_use
      final token = await fm.getToken();
      if (token != null) await _save(token);
      // ignore: deprecated_member_use
      _subs.add(fm.onTokenRefresh.listen(_save));
    } catch (_) {
      return; // no Google Play services, offline: the app works without
    }
    _subs.add(FirebaseMessaging.onMessageOpenedApp.listen((m) {
      final to = PushTarget.fromUrl(m.data['url']);
      if (to != null) onOpen(to);
    }));
    _subs.add(FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n != null) onShown(n.title ?? '', n.body ?? '', PushTarget.fromUrl(m.data['url']));
    }));
    // Opened from a notification while the app was closed.
    final first = await fm.getInitialMessage();
    final to = PushTarget.fromUrl(first?.data['url']);
    if (to != null) onOpen(to);
  }

  static Future<void> _save(String token) async {
    await db.rpc('save_native_push_token', params: {'p_token': token, 'p_platform': 'android'});
    await (await SharedPreferences.getInstance()).setString(_tokenKey, token);
  }

  static void stopListening() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  // Switched to another account: the last one's notifications stop here. The
  // next account's own start() saves this phone for them. [jwt]: the last
  // account's, as someone else is signed in by now.
  static Future<void> release(String jwt) async {
    if (!_ready) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
      if (token == null) return;
      await prefs.remove(_tokenKey);
      await db.rpc('drop_push_subscription', params: {'p_endpoint': token}).setHeader('Authorization', 'Bearer $jwt');
    } catch (_) {}
  }

  // Before signing out: this phone stops getting the school's notifications.
  static Future<void> stop() async {
    stopListening();
    if (!_ready) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null) return;
    try {
      await db.rpc('drop_push_subscription', params: {'p_endpoint': token});
      await prefs.remove(_tokenKey);
    } catch (_) {}
  }
}

// Signs out, after taking this phone off the notification list.
Future<void> signOut({bool thisDeviceOnly = false}) async {
  // A slow network shouldn't keep the person signed in.
  await Push.stop().timeout(const Duration(seconds: 4), onTimeout: () {}).catchError((_) {});
  useMyAccent(null);
  WidgetSync.clear();
  final me = db.auth.currentUser?.id;
  try {
    await db.auth.signOut(scope: thisDeviceOnly ? SignOutScope.local : SignOutScope.global);
  } catch (_) {
    await db.auth.signOut(scope: SignOutScope.local);
  }
  await Accounts.forget(me);
}
