import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/ai_employee.dart';
import 'package:godview/data/app_state.dart';
import 'package:godview/data/models.dart';
import 'package:godview/screens/ai_employee.dart';
import 'package:godview/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const people = [
    {'role': 'receptionist', 'name': 'Payal', 'status': 'working'},
    {'role': 'accountant', 'name': 'Arjun', 'status': 'working'},
    {'role': 'transport', 'name': 'Dev', 'status': 'working'},
    {'role': 'hr', 'name': 'Meera', 'price': 3000},
  ];
  const fees = {
    'role': 'accountant',
    'job': 'fees',
    'kind': 'parents',
    'count': 2,
    'rupees': 4000,
    'people': [
      {'id': 'a', 'name': 'Diya', 'rupees': 2500},
      {'id': 'b', 'name': 'Aarav', 'rupees': 1500},
    ],
  };
  const chat = {'id': 'c', 'name': 'Neha Kapoor', 'role': 'receptionist', 'sub': 'Class 3A', 'says': 'Is school open tomorrow?'};
  late List<DbRow> chats, jobs;
  late List<String> sent;
  late bool attachment;
  setUp(() {
    chats = [chat];
    jobs = [fees];
    sent = [];
    attachment = false;
    aiEmployeeJobs = (_) async => {'premium': true, 'staff': people, 'jobs': jobs};
    schoolMail = (_) async => {'admin': true, 'mails': []};
    schoolChats = (_) async => {'number': 'school', 'chats': chats};
    aiAutos = (_) async => [];
    aiBrief = (_, [role]) async => [
      {
        'role': 'transport',
        'figures': [
          {'k': 'stops', 'n': 64, 'of': 186},
        ],
      },
    ];
    readChat = (_) async => {
      'role': 'receptionist',
      'waiting': true,
      'draft': 'Yes.',
      'last': 'last-id',
      'until': DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
      'messages': [
        {'body': chat['says']},
      ],
      if (attachment) 'offer': {'what': 'receipt'},
    };
    replyChat = (id, last, body, {file}) async {
      sent.addAll([id, last, body]);
      chats = [];
    };
    runAiJob = (_, job, ids, body, {whatsapp = false}) async {
      sent.addAll([job, ...ids]);
      jobs = [];
    };
  });

  Future<void> desk(WidgetTester t, {String role = 'owner', double width = 402}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 874);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final user = User(id: 'u', appMetadata: const {}, userMetadata: const {}, aud: 'authenticated', createdAt: '2026-01-01', email: 'a@example.org');
    final school = School({'id': 's', 'name': 'School', 'slug': 'test', 'plan': 'premium', 'created_at': '2026-01-01'});
    final m = Membership(role: role, school: school, fullName: 'Admin');
    final app = AppState(user: user, memberships: [m], membership: m);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: godviewTheme(),
        home: EmployeeScreen(app: app),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label).last;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('A decision advances only after approval and keeps the actual recipient selection', (t) async {
    await desk(t);
    expect(find.text('Today’s brief'), findsNothing); // only one of them has something to tell
    expect(find.text('64 / 186'), findsOneWidget);
    await tap(t, 'Edit');
    await t.enterText(find.byType(TextField), 'Changed');
    await tap(t, 'Approve & send');
    expect(sent, ['c', 'last-id', 'Changed']);
    await tap(t, 'Review & send');
    await tap(t, 'Diya');
    await tap(t, 'Approve and send to 1');
    expect(sent, ['c', 'last-id', 'Changed', 'fees', 'b']);
    expect(find.text('All caught up'), findsOneWidget);
    await tap(t, 'Bus stops assigned');
    expect(find.text('View work & history'), findsOneWidget);
  });
  testWidgets('Attachments require a chat. Expanding and returning keeps the chosen job.', (t) async {
    attachment = true;
    await desk(t, width: 350);
    expect(find.text('Approve & send'), findsNothing);
    expect(find.text('Open chat'), findsOneWidget);
    await tap(t, 'Skip');
    await tap(t, 'Team activity ↗');
    await tap(t, 'Review');
    expect(find.text('Review & send'), findsOneWidget);
    expect(sent, isEmpty);
  });
  testWidgets('Admins can inspect their team without hiring controls', (t) async {
    await desk(t, role: 'admin');
    await tap(t, 'Team');
    expect(find.text('Hire'), findsNothing);
    expect(find.text('Arjun'), findsOneWidget);
    await t.tap(find.byTooltip('Connections'));
    await t.pumpAndSettle();
    expect(find.text('WhatsApp inbox'), findsOneWidget);
  });
}
