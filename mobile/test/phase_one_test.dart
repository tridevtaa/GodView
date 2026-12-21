import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/api.dart' as api;
import 'package:godview/data/app_state.dart';
import 'package:godview/data/models.dart';
import 'package:godview/parent/parent_api.dart';
import 'package:godview/parent/parent_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('same grade code can have different labels for siblings', () {
    final parent = ParentState(phone: '9999999999');
    parent.gradesBySchool = {
      'a': {'5': Grade('5', 'Class Five', 5)},
      'b': {'5': Grade('5', 'Year 5', 5)},
    };
    Child child(String school) => Child(
          student: Student({'school_id': school}, {'class': '5'}, null),
          school: {'id': school},
        );
    expect(parent.classText(child('a')), 'Class Five');
    expect(parent.classText(child('b')), 'Year 5');
    expect(parent.classText(child('c')), 'Grade 5');
  });

  test('a late inbox response cannot overwrite newer totals', () async {
    SharedPreferences.setMockInitialValues({});
    final original = api.staffInbox;
    addTearDown(() => api.staffInbox = original);
    final pending = Completer<List<DbRow>>();
    api.staffInbox = (_) => pending.future;
    final member = Membership(role: 'owner', school: School({'id': 'a'}));
    final app = AppState(
      user: const User(id: 'u', appMetadata: {}, userMetadata: {}, aud: 'authenticated', createdAt: '2026-01-01'),
      membership: member,
      memberships: [member],
    );
    final old = app.refreshInbox();
    await app.refreshInbox([{'unread': 2}]);
    pending.complete([]);
    await old;
    expect(app.inboxCount, 1);
  });
}
