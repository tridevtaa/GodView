import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../env.dart';
import '../push.dart';
import 'api.dart';

// The home screen widget (iPhone and Android) shows what Home shows: a ring
// (attendance) and up to three figures. Home saves them here when it loads,
// and links the phone once (a key for the widget function), so the widget
// also refreshes on its own about every 15 minutes with the app closed.
//
// iPhone: shared through the App Group below (ios/GodviewWidget reads it).
// Android: home_widget's shared preferences (GodviewWidget.kt reads them).

const _group = 'group.in.godview.app';
const _ios = 'GodviewWidget';
const _android = 'in.godview.godview.GodviewWidget';
// The other widgets: Fees, Attendance, Today's plan and Messages (or What's
// new, for parents). The widget function fills each in for the person.
const _cards = {
  'fees': ('GodviewFees', 'in.godview.godview.GodviewFeesWidget'),
  'attendance': ('GodviewAttendance', 'in.godview.godview.GodviewAttendanceWidget'),
  'plan': ('GodviewPlan', 'in.godview.godview.GodviewPlanWidget'),
  'messages': ('GodviewMessages', 'in.godview.godview.GodviewMessagesWidget'),
};
const _still = bool.fromEnvironment('PREVIEW');

// [go]: the page a tap on it opens, as a notification's (PushTarget.go).
class WidgetStat {
  const WidgetStat(this.label, this.value, this.go);
  final String label, value, go;
}

class WidgetSync {
  static String _last = '';
  static String _linked = '';

  // Gives this phone a widget key for this school (and, for parents, this
  // child), so the widget can refresh itself. Once per school or child.
  static Future<void> link({required String schoolId, String? studentId}) async {
    if (_still || kIsWeb) return;
    final scope = '$schoolId/${studentId ?? ''}';
    if (scope == _linked) return refresh();
    try {
      await HomeWidget.setAppGroupId(_group);
      final had = await HomeWidget.getWidgetData<String>('gv_key');
      if (had != null && had.isNotEmpty && await HomeWidget.getWidgetData<String>('gv_scope') == scope) {
        _linked = scope;
        await refresh();
        return;
      }
      final got = await db.functions.invoke('widget', body: {'action': 'link', 'school_id': schoolId, 'student_id': ?studentId, 'key': ?had});
      final key = (got.data as Map?)?['key'] as String?;
      if (key == null) return;
      await HomeWidget.saveWidgetData<String>('gv_key', key);
      await HomeWidget.saveWidgetData<String>('gv_scope', scope);
      await HomeWidget.saveWidgetData<String>('gv_api', '$supabaseUrl/functions/v1/widget');
      await HomeWidget.saveWidgetData<String>('gv_apikey', supabaseKey);
      _linked = scope;
      await refresh(force: true);
    } catch (_) {}
  }

  static DateTime _fetched = DateTime(2000);

  // The other widgets' figures, from the widget function (as the widgets
  // fetch them on their own), when Home loads: at most every 2 minutes.
  static Future<void> refresh({bool force = false}) async {
    if (_still || kIsWeb) return;
    final now = DateTime.now();
    if (!force && now.difference(_fetched) < const Duration(minutes: 2)) return;
    _fetched = now;
    try {
      final key = await HomeWidget.getWidgetData<String>('gv_key');
      if (key == null || key.isEmpty) return;
      final got = await db.functions.invoke('widget', body: {'key': key});
      final cards = (got.data as Map?)?['cards'];
      if (cards is! Map) return;
      for (final e in _cards.entries) {
        if (cards[e.key] is Map) await HomeWidget.saveWidgetData<String>('gv_card_${e.key}', jsonEncode(cards[e.key]));
      }
      await HomeWidget.saveWidgetData<String>('gv_fetched', '${now.millisecondsSinceEpoch}');
      for (final (ios, android) in _cards.values) {
        await HomeWidget.updateWidget(iOSName: ios, qualifiedAndroidName: android);
      }
    } catch (_) {
      _fetched = DateTime(2000);
    }
  }

  static String _images = '';

  // The school's logo (small, on every widget) and its building, cut out of
  // its hero still on the phone (ios/Runner/AppDelegate.swift, Cutout.kt),
  // small at the top right of medium and large widgets. The bundled building
  // when the school has no film of its own. Saved as files the widgets read
  // (gv_logo, gv_building), only when they change.
  static Future<void> images(Map<String, dynamic> school) async {
    if (_still || kIsWeb) return;
    final logo = logoUrl(school['logo_path'] as String?);
    final hero = heroUrl(school['hero_poster_path'] as String?);
    final key = 'cut3|$logo|$hero';
    if (key == _images) return;
    try {
      await HomeWidget.setAppGroupId(_group);
      if (await HomeWidget.getWidgetData<String>('gv_images') == key) {
        _images = key;
        return;
      }
      if (logo != null) {
        await HomeWidget.saveImage('gv_logo', ResizeImage(NetworkImage(logo), width: 120, height: 120, policy: ResizeImagePolicy.fit));
      } else {
        await HomeWidget.saveWidgetData<String>('gv_logo', '');
      }
      final building = hero == null ? null : await _cutout(hero);
      // Not cut yet (Android may still be fetching its model): try again next time.
      final done = hero == null || building != null;
      final ImageProvider picture = building != null ? MemoryImage(building) : const AssetImage('assets/hero_building.png');
      if (hero != null && building == null) {
        await HomeWidget.saveWidgetData<String>('gv_building', '');
      } else {
        await HomeWidget.saveImage('gv_building', ResizeImage(picture, width: 480, height: 480, policy: ResizeImagePolicy.fit));
      }
      if (done) {
        await HomeWidget.saveWidgetData<String>('gv_images', key);
        _images = key;
      }
      await HomeWidget.updateWidget(iOSName: _ios, qualifiedAndroidName: _android);
      for (final (ios, android) in _cards.values) {
        await HomeWidget.updateWidget(iOSName: ios, qualifiedAndroidName: android);
      }
    } catch (_) {}
  }

  static const _cutter = MethodChannel('in.godview.app/cutout');

  // PNG of the building alone, or null.
  static Future<Uint8List?> _cutout(String url) async {
    try {
      final client = HttpClient();
      final res = await (await client.getUrl(Uri.parse(url))).close();
      if (res.statusCode != 200) return null;
      final bytes = await consolidateHttpClientResponseBytes(res);
      client.close();
      return await _cutter.invokeMethod<Uint8List>('cut', bytes);
    } catch (_) {
      return null;
    }
  }

  // [ring] 0..1, or null when there's nothing to show yet (shows a dash);
  // [ringText] in it: present out of the total, as "212/239".
  static Future<void> save({
    required String title,
    required String ringLabel,
    required double? ring,
    required String ringText,
    required List<WidgetStat> stats,
    required int color,
  }) async {
    if (_still || kIsWeb) return;
    final data = <String, String>{
      'gv_title': title,
      'gv_ring_label': ringLabel,
      'gv_ring': ring == null ? '' : ring.clamp(0, 1).toStringAsFixed(3),
      'gv_ring_text': ring == null ? '–' : ringText,
      for (var i = 0; i < 3; i++) ...{
        'gv_s${i + 1}_label': i < stats.length ? stats[i].label : '',
        'gv_s${i + 1}_value': i < stats.length ? stats[i].value : '',
        'gv_s${i + 1}_go': i < stats.length ? stats[i].go : '',
      },
      'gv_color': '#${(color & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
    };
    final key = data.toString();
    if (key == _last) return; // nothing new
    _last = key;
    final now = DateTime.now();
    final h = now.hour % 12 == 0 ? 12 : now.hour % 12;
    data['gv_updated'] = 'Updated $h:${now.minute.toString().padLeft(2, '0')} ${now.hour < 12 ? 'am' : 'pm'}';
    try {
      await HomeWidget.setAppGroupId(_group);
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      await HomeWidget.updateWidget(iOSName: _ios, qualifiedAndroidName: _android);
    } catch (_) {
      _last = '';
    }
  }

  // A tap on the widget: the page it points at, opened like a notification.
  // Also when the tap started the app.
  static StreamSubscription<Uri?>? listen(void Function(PushTarget) onOpen) {
    if (_still || kIsWeb) return null;
    void open(Uri? uri) {
      final to = PushTarget.fromUrl(uri?.toString());
      if (to != null) onOpen(to);
    }
    HomeWidget.initiallyLaunchedFromHomeWidget().then(open, onError: (_) {});
    return HomeWidget.widgetClicked.listen(open);
  }

  // Signed out: the key is forgotten, and the widget asks them to open the app.
  static Future<void> clear() async {
    if (_still || kIsWeb) return;
    _last = '';
    _linked = '';
    try {
      await HomeWidget.setAppGroupId(_group);
      final key = await HomeWidget.getWidgetData<String>('gv_key');
      await HomeWidget.saveWidgetData<String>('gv_key', '');
      await HomeWidget.saveWidgetData<String>('gv_scope', '');
      if (key != null && key.isNotEmpty) {
        db.functions.invoke('widget', body: {'action': 'unlink', 'key': key}).ignore();
      }
      await HomeWidget.saveWidgetData<String>('gv_title', '');
      for (final k in _cards.keys) {
        await HomeWidget.saveWidgetData<String>('gv_card_$k', '');
      }
      for (final (ios, android) in _cards.values) {
        await HomeWidget.updateWidget(iOSName: ios, qualifiedAndroidName: android);
      }
      await HomeWidget.updateWidget(iOSName: _ios, qualifiedAndroidName: _android);
    } catch (_) {}
  }
}
