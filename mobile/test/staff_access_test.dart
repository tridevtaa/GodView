import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/access_api.dart';
import 'package:godview/data/app_state.dart';
import 'package:godview/data/models.dart';
import 'package:godview/screens/staff_access.dart';
import 'package:godview/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

AppState owner() {
  const user = User(id: 'u', appMetadata: {}, userMetadata: {}, aud: 'authenticated', createdAt: '2026-01-01', email: 'owner@example.com');
  final m = Membership(role: 'owner', school: School({'id': 's1', 'name': 'Demo', 'join_code': 'DEMO-1234'}), fullName: 'Owner');
  return AppState(user: user, memberships: [m], membership: m);
}

void main() {
  final calls = <String>[];
  setUp(() {
    calls.clear();
    loadAccess = (_, _) async => AccessData(
      members: [
        {'email': 'owner@example.com', 'full_name': 'Owner', 'role': 'owner'},
        {'email': 'ravi@example.com', 'full_name': 'Ravi', 'role': 'accountant'},
      ],
      requests: [
        {'id': 'r1', 'name': 'Neha', 'email': 'neha@example.com', 'designation': 'Front desk'},
      ],
      exceptions: {'ravi@example.com': {'transport': 2}},
    );
    approveAccess = (id, role, classes) async => calls.add('approve $id $role${classes == null ? '' : ' ${classes.map((c) => c['class']).join(',')}'}');
    decideRequest = (table, id, decided, me) async => calls.add('$table $id $decided $me');
    setStaffRole = (_, email, role) async => calls.add('role $email $role');
    removeStaffAccess = (_, email) async => calls.add('remove $email');
    saveMemberLevel = (_, email, area, level) async => calls.add('level $email $area $level');
    saveRoleLevel = (_, role, area, level) async => throw StateError('offline');
    addStaffAccess = (_, email, role, name, job) async => calls.add('add ${email.trim().toLowerCase()} $role');
  });

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: godviewTheme(), home: StaffAccessScreen(app: owner())));
    await t.pumpAndSettle();
  }

  test('The role offered comes from their job', () {
    expect(roleForJob('Vice Principal'), 'principal');
    expect(roleForJob('Academic coordinator'), 'academic_head');
    expect(roleForJob('Cashier'), 'accountant');
    expect(roleForJob('PRT Maths'), 'teacher');
    expect(roleForJob(null), 'teacher');
  });

  testWidgets('Join requests: approve with the offered role; rejecting asks first', (t) async {
    await open(t);
    await t.tap(find.text('Approve'));
    await t.pumpAndSettle();
    expect(calls, ['approve r1 receptionist']);
    calls.clear();
    await t.tap(find.text('Reject'));
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    await t.tap(find.text('Reject').last);
    await t.pumpAndSettle();
    expect(calls, ['access_requests r1 rejected owner@example.com']);
  });

  testWidgets('A teacher and their classes are approved together', (t) async {
    loadAccess = (_, _) async => AccessData(members: [], requests: [
      {'id': 'r2', 'name': 'Asha', 'email': 'asha@example.com', 'designation': 'Teacher', 'id_proof_path': 'a', 'address_proof_path': 'b', 'address_proof_type': 'dl', 'education_cert_path': 'c', 'requested_classes': [{'class': '4', 'section': 'A', 'in_charge': true}, {'class': '5', 'section': '', 'in_charge': false}]},
    ]);
    await open(t);
    expect(find.textContaining('class teacher'), findsOneWidget);
    await t.tap(find.text('Grade 5'));
    await t.pumpAndSettle();
    await t.tap(find.text('Approve'));
    await t.pumpAndSettle();
    expect(calls, ['approve r2 teacher 4']);
  });

  testWidgets('A person: role, levels and removing access', (t) async {
    await open(t);
    await t.tap(find.text('Ravi'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Staff: View'));
    await t.pumpAndSettle();
    await t.tap(find.text('Use role’s setting').first); // transport, above staff
    await t.pumpAndSettle();
    await t.tap(find.text('Accountant'));
    await t.pumpAndSettle();
    await t.tap(find.text('Principal'));
    await t.pumpAndSettle();
    await t.tap(find.text('Remove access'));
    await t.pumpAndSettle();
    expect(calls.where((c) => c.startsWith('remove')), isEmpty);
    await t.tap(find.text('Remove access').last);
    await t.pumpAndSettle();
    expect(calls, ['level ravi@example.com staff 1', 'level ravi@example.com transport null', 'role ravi@example.com principal', 'remove ravi@example.com']);
    expect(find.text('App access'), findsOneWidget);
  });

  testWidgets('A role change that fails goes back and says so', (t) async {
    await open(t);
    await t.tap(find.text('Roles'));
    await t.pumpAndSettle();
    bool on(String label) => t.getSemantics(find.bySemanticsLabel(label)).flagsCollection.isSelected.toString().contains('rue');
    expect(on('Fees: Edit'), isTrue);
    await t.tap(find.bySemanticsLabel('Fees: Off'));
    await t.pumpAndSettle();
    expect(on('Fees: Edit'), isTrue);
    expect(find.textContaining('didn’t go through'), findsOneWidget);
  });

  testWidgets('Adding someone checks the email', (t) async {
    await open(t);
    await t.tap(find.byIcon(Icons.person_add_alt_1_rounded));
    await t.pumpAndSettle();
    Future<void> give(String email) async {
      await t.enterText(find.byType(TextField).first, email);
      await t.tap(find.text('Give access'));
      await t.pumpAndSettle();
    }

    await give('nope');
    expect(find.text('Enter their Google email.'), findsOneWidget);
    await give('Ravi@example.com');
    expect(find.text('They already have access.'), findsOneWidget);
    await give('New@Example.com');
    expect(calls, ['add new@example.com teacher']);
  });
}
