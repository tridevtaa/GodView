import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/models.dart';
import 'package:godview/data/signup_api.dart';
import 'package:godview/screens/staff_signup.dart';
import 'package:godview/screens/two_step.dart';
import 'package:godview/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Signup extends SignupApi {
  bool sent = false, approved = false;
  @override
  Future<String?> photo(String userId) async => null;

  @override
  bool isCurrent(String userId) => userId == 'staff';

  @override
  Future<List<DbRow>> requests() async => [
    if (sent) {'id': 'r1', 'status': approved ? 'approved' : 'pending', 'school_name': 'Mountain School'},
  ];

  @override
  Future<List<DbRow>> lookup(String code) async => [
    if (code == '12345678') {'school_name': 'Mountain School', 'staff_policy': 'Be kind.'},
  ];

  @override
  Future<Uint8List> pickPhoto() async => (await rootBundle.load('assets/logo.png')).buffer.asUint8List();

  @override
  Future<void> submit({
    required String userId,
    required Uint8List photo,
    required String code,
    required String name,
    required String job,
    required String phone,
    required String subjects,
    required bool agreed,
  }) async {
    expect([userId, code, name, job, agreed], ['staff', '12345678', 'Priya', 'Teacher', true]);
    sent = true;
  }
}

void main() {
  testWidgets('two-step login accepts a pasted code on a small phone', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: godviewTheme(),
        home: TwoStep(mode: 'code', onDone: () {}, onSignOut: () {}),
      ),
    );
    await t.pumpAndSettle();
    final field = find.byType(TextField);
    await t.enterText(field, '01234');
    await t.pump();
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.enterText(field, '012 345');
    await t.pump();
    expect(t.widget<TextField>(field).controller!.text, '012345');
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
  });

  testWidgets('staff must confirm their school, photo, job and policy before requesting approval', (t) async {
    _still(t);
    final api = _Signup();
    var refreshed = false;
    await t.pumpWidget(
      MaterialApp(
        theme: godviewTheme(),
        home: StaffSignup(
          user: const User(
            id: 'staff',
            appMetadata: {},
            userMetadata: {'full_name': 'Priya'},
            aud: 'authenticated',
            createdAt: '',
            email: 'staff@example.org',
          ),
          api: api,
          onSignOut: () {},
          onRefresh: () => refreshed = true,
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      final target = find.text(text).last;
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await t.enterText(find.byType(TextField), 'wrong');
    await tap('Find my school');
    expect(find.textContaining('No school found'), findsOneWidget);
    await t.enterText(find.byType(TextField), '12345678');
    await tap('Find my school');
    expect(find.text('Welcome, Priya!'), findsOneWidget);
    expect(find.text('Mountain School'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.text('Your profile'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tap('Add your photo');
    await tap('Job title');
    await tap('Teacher');
    await tap('Review request');
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tap('I agree to the school policy');
    await tap('Send request');
    expect(api.sent, isTrue);
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Almost in, Priya'), findsOneWidget);
    // It looks for the answer by itself, then opens
    api.approved = true;
    await t.pump(const Duration(seconds: 21));
    await t.pump();
    expect(find.text('You’re in, Priya!'), findsOneWidget);
    expect(refreshed, isFalse);
    await t.pump(const Duration(seconds: 4));
    expect(refreshed, isTrue);
  });

  testWidgets('a waiting teacher adds documents and details', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    _still(t);
    final api = _Waiting();
    await t.pumpWidget(
      MaterialApp(
        theme: godviewTheme(),
        home: StaffSignup(
          user: const User(id: 'staff', appMetadata: {}, userMetadata: {}, aud: 'authenticated', createdAt: '', email: 'staff@example.org'),
          api: api,
          onSignOut: () {},
          onRefresh: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
    // Their classes first
    expect(find.text('Your classes'), findsOneWidget);
    await t.tap(find.text('B'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(api.saved['requested_classes'], [{'class': '4', 'section': 'B', 'in_charge': false}]);
    expect(find.text('Add your documents'), findsOneWidget);
    for (final name in ['Aadhaar or PAN', 'Address proof', 'Education certificate']) {
      await t.tap(find.text(name));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a PDF'));
      await t.pumpAndSettle();
    }
    expect(find.text('Add your documents'), findsOneWidget); // which address proof?
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Driving licence').last);
    await t.pumpAndSettle();
    expect(find.text('Your documents'), findsOneWidget);
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Qualification'), 'B.Ed.');
    await t.enterText(find.widgetWithText(TextField, 'Emergency contact'), 'Sunita');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Finish')).onPressed, isNull); // no phone yet
    await t.enterText(find.widgetWithText(TextField, 'Their phone'), '98111');
    await t.pumpAndSettle();
    await t.tap(find.text('Finish'));
    await t.pumpAndSettle();
    // Only the waiting screen now, with a way back to change things
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Your documents'), findsNothing);
    expect(api.saved, containsPair('address_proof_type', 'dl'));
    expect(api.saved, containsPair('qualification', 'B.Ed.'));
    expect(api.saved.keys, containsAll(['id_proof_path', 'address_proof_path', 'education_cert_path']));
  });
}

// Motion off, so nothing on the waiting screen keeps moving
void _still(WidgetTester t) {
  t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

class _Waiting extends SignupApi {
  @override
  Future<String?> photo(String userId) async => null;
  final saved = <String, dynamic>{};
  @override
  bool isCurrent(String userId) => true;
  @override
  Future<List<DbRow>> requests() async => [
    {'id': 'r1', 'status': 'pending', 'school_name': 'Mountain School', 'designation': 'Teacher', 'needs_kyc': true, 'school_classes': [{'code': '4', 'label': 'Grade 4', 'sections': ['A', 'B']}], 'dob': '1992-04-03', 'joining_date': '2026-04-01'},
  ];
  @override
  Future<SignupDocument?> pickDocument(DocumentSource from) async => SignupDocument(Uint8List(4), 'pdf', 'application/pdf');
  @override
  Future<String> addDocument(String userId, String requestId, String kind, SignupDocument doc) async {
    final path = 'requests/$userId/$kind.${doc.ext}';
    saved['${kind}_path'] = path;
    return path;
  }

  @override
  Future<void> update(String requestId, DbRow details) async => saved.addAll(details);
}
