import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

// Which cards Home shows, and their order: saved to the person's account, so
// it follows them to the website and other phones, with a copy here for a
// quick start. The rules match the website's (frontend/src/data/homeOrder.js
// and HomeWidgets.jsx): each has cards the other doesn't, and keeps them.

// Swapped for samples in tests.
Future<Map<String, dynamic>?> Function(String scope) fetchHomeLayout = (scope) async {
  final row = await db.from('home_layouts').select('layout').eq('scope', scope).maybeSingle();
  return (row?['layout'] as Map?)?.cast<String, dynamic>();
};

Future<void> Function(String scope, Map<String, dynamic> layout) storeHomeLayout = (scope, layout) async {
  await db.from('home_layouts').upsert({'scope': scope, 'layout': layout, 'updated_at': DateTime.now().toUtc().toIso8601String()}, onConflict: 'user_id,scope');
};

// The saved order, with any card it doesn't know put after the card that
// comes before it by default.
List<String> placeNew(List<String> order, List<String> keys) {
  final list = [...order];
  for (final (i, key) in keys.indexed) {
    if (list.contains(key)) continue;
    var at = 0;
    for (var j = i - 1; j >= 0; j--) {
      final found = list.indexOf(keys[j]);
      if (found >= 0) {
        at = found + 1;
        break;
      }
    }
    list.insert(at, key);
  }
  return list;
}

// A new order for the cards on this screen, keeping the others after the
// card they used to follow.
List<String> keepOthers(List<String> old, List<String> next) {
  final list = [...next];
  for (final (i, key) in old.indexed) {
    if (!list.contains(key)) list.insert(i == 0 ? 0 : list.indexOf(old[i - 1]) + 1, key);
  }
  return list;
}

List<String> pinFirst(List<String> keys, Set<String> pinned) => [...keys.where(pinned.contains), ...keys.where((k) => !pinned.contains(k))];

class HomeLayout {
  const HomeLayout([this.raw = const {}]);
  final Map<String, dynamic> raw; // as saved, with the website's card sizes

  List<String> get order => [for (final k in (raw['order'] as List?) ?? const []) '$k'];
  Set<String> get hidden => {for (final k in (raw['hidden'] as List?) ?? const []) '$k'};
  List<String> get pinned => [for (final k in (raw['pinned'] as List?) ?? const []) '$k'];
  Map<String, String> get sizes => {for (final e in ((raw['sizes'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'};
  bool small(String key) => sizes[key] == 'small'; // half as wide here; the website has more sizes
  num get at => (raw['at'] as num?) ?? 0;
  bool get custom => order.isNotEmpty || hidden.isNotEmpty;

  // Every card on this screen, in order, the hidden ones too.
  List<String> all(List<String> keys) => placeNew(order, keys).where(keys.contains).toList();
  // Pinned cards come first, the rest in their order.
  List<String> visible(List<String> keys) => pinFirst(all(keys).where((k) => !hidden.contains(k)).toList(), pinned.toSet());

  // [order] and [hidden] cover the cards in the Customise sheet; the rest of
  // [keys] (nothing to show today) keep their places.
  HomeLayout change(List<String> keys, {required List<String> order, required Set<String> hidden, Set<String>? pinned, Map<String, String>? sizes}) => HomeLayout({
    ...raw,
    'order': keepOthers(placeNew(this.order, keys), order),
    'hidden': [...this.hidden.where((k) => !order.contains(k)), ...hidden],
    if (pinned != null) 'pinned': [...this.pinned.where((k) => !order.contains(k)), ...order.where(pinned.contains)],
    if (sizes != null) 'sizes': {...this.sizes, ...sizes},
    'at': DateTime.now().millisecondsSinceEpoch,
  });

  // An empty layout rather than none, so other devices follow the reset.
  static HomeLayout reset() => HomeLayout({'order': <String>[], 'hidden': <String>[], 'sizes': <String, String>{}, 'pinned': <String>[], 'at': DateTime.now().millisecondsSinceEpoch});
}

String _local(String scope, String account) => 'godview.$scope.$account';

Future<HomeLayout?> readLocalLayout(String scope, String account) async {
  try {
    final text = (await SharedPreferences.getInstance()).getString(_local(scope, account));
    return text == null ? null : HomeLayout((jsonDecode(text) as Map).cast<String, dynamic>());
  } catch (_) {
    return null;
  }
}

Future<void> _writeLocal(String scope, String account, HomeLayout layout) async {
  try {
    await (await SharedPreferences.getInstance()).setString(_local(scope, account), jsonEncode(layout.raw));
  } catch (_) {
    // Storage is off: the account's copy does.
  }
}

// The newer of this phone's copy and the account's. A change made offline is
// sent up here.
Future<HomeLayout> syncHomeLayout(String scope, String account) async {
  final local = await readLocalLayout(scope, account);
  try {
    final row = await fetchHomeLayout(scope);
    if (row != null && (local == null || HomeLayout(row).at > local.at)) {
      final layout = HomeLayout(row);
      await _writeLocal(scope, account, layout);
      return layout;
    }
    if (local != null && (row == null || local.at > HomeLayout(row).at)) await storeHomeLayout(scope, local.raw);
  } catch (_) {
    // Offline: this phone's copy does.
  }
  return local ?? const HomeLayout();
}

// False when it's only on this phone for now.
Future<bool> saveHomeLayout(String scope, String account, HomeLayout layout) async {
  await _writeLocal(scope, account, layout);
  try {
    await storeHomeLayout(scope, layout.raw);
    return true;
  } catch (_) {
    return false;
  }
}
