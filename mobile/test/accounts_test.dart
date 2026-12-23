import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/accounts.dart';
import 'package:godview/widgets/finish_request.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Session session(String id, {String? email, String? phone, String token = 'r'}) => Session(
  accessToken: 'a.b.c',
  refreshToken: token,
  tokenType: 'bearer',
  user: User(id: id, appMetadata: const {}, userMetadata: email == null ? const {} : const {'full_name': 'Priya'}, aud: 'authenticated', createdAt: '', email: email ?? '', phone: phone),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('accounts keep their newest session, and signing out forgets only one', () async {
    Accounts.save(session('p', email: 'p@x.in', token: 'old'));
    Accounts.save(session('q', phone: '919876543210'));
    Accounts.save(session('p', email: 'p@x.in', token: 'new'));
    final others = await Accounts.others('q');
    expect(others.map((a) => a.name), ['Priya']);
    expect(jsonDecode(others.single.session!)['refresh_token'], 'new');
    final parent = (await Accounts.others('p')).single;
    expect([parent.name, parent.sub, parent.parent], ['98765 43210', 'Parent', true]);
    await Accounts.forget('q');
    expect((await Accounts.all()).map((a) => a.id), ['p']);
    expect(await Accounts.open((await Accounts.all()).single.ended()), Switched.loginAgain);
  });

  test('all three documents are needed, and what the address proof is', () {
    final r = <String, dynamic>{};
    expect(documentsLeft(r), 3);
    r.addAll({'id_proof_path': 'a', 'address_proof_path': 'b', 'education_cert_path': 'c'});
    expect(documentsLeft(r), 1);
    r['address_proof_type'] = 'dl';
    expect(documentsLeft(r), 0);
  });
}
