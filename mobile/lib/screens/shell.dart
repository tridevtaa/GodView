import 'package:flutter/material.dart';

import '../data/app_state.dart';
import 'academics.dart';
import 'fees.dart';
import 'home.dart';
import '../push.dart';
import '../widgets/tab_bar.dart';
import 'messages.dart';
import 'notices.dart';
import 'students.dart';

// The signed-in app: one screen per tab, and the floating tab bar the web
// app has on phones.
class Shell extends StatefulWidget {
  const Shell({super.key});

  static void goTo(BuildContext context, String tab) => context.findAncestorStateOfType<_ShellState>()?.go(tab);

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String key = 'home';
  final _built = <String>{'home'}; // tabs opened so far (the rest wait)

  void go(String k) => setState(() {
        key = k;
        _built.add(k);
      });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Push.start(onOpen: _open, onShown: _shown));
  }

  @override
  void dispose() {
    Push.stopListening();
    super.dispose();
  }

  // Where a tapped notification leads: a conversation, the noticeboard, or
  // a section (the everyday reminders).
  void _open(PushTarget to) {
    if (!mounted) return;
    final app = AppScope.of(context);
    final nav = Navigator.of(context);
    if (to.thread != null) {
      nav.push(MaterialPageRoute(builder: (_) => ChatScreen(app: app, studentId: to.thread!)));
    } else if (to.notice != null) {
      nav.push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
    } else {
      nav.popUntil((r) => r.isFirst);
      go(switch (to.go) {
        'attendance' || 'homework' => 'academics',
        'fees' || 'payment-log' => app.seesFees ? 'fees' : 'home',
        'requests' => app.classroom ? 'messages' : 'home',
        _ => 'home',
      });
    }
  }

  // One that came while the app was open: a note at the bottom, to open it.
  void _shown(String title, String body, PushTarget? to) {
    if (!mounted) return;
    final app = AppScope.of(context);
    if (to?.thread != null) app.refreshInbox();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text([title, body].where((x) => x.isNotEmpty).join(': '), maxLines: 2, overflow: TextOverflow.ellipsis),
        action: to == null ? null : SnackBarAction(label: 'Open', onPressed: () => _open(to)),
        duration: const Duration(seconds: 5),
      ));
  }

  static const _all = [
    ('home', Icons.home_outlined, Icons.home_rounded, 'Home'),
    ('students', Icons.school_outlined, Icons.school_rounded, 'Students'),
    ('fees', Icons.currency_rupee_rounded, Icons.currency_rupee_rounded, 'Fees'),
    ('academics', Icons.fact_check_outlined, Icons.fact_check_rounded, 'Academics'),
    ('messages', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Messages'),
  ];

  static Widget _screen(String k) => switch (k) {
        'students' => const StudentsScreen(),
        'fees' => const FeesScreen(),
        'academics' => const AcademicsScreen(),
        'messages' => const MessagesScreen(),
        _ => const HomeScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tabs = _all.where((t) => switch (t.$1) { 'fees' => app.seesFees, 'academics' => app.seesAttendance || app.seesResults || app.classroom, 'messages' => app.classroom, _ => true }).toList();
    final tab = tabs.indexWhere((t) => t.$1 == key).clamp(0, tabs.length - 1);
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : go('home'),
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(index: tab, children: [for (final t in tabs) _built.contains(t.$1) ? _screen(t.$1) : const SizedBox()]),
        bottomNavigationBar: PillTabBar(
          index: tab,
          onTap: (i) => go(tabs[i].$1),
          items: [for (final t in tabs) TabItem(t.$2, t.$3, t.$4, badge: t.$1 == 'messages' ? app.inboxCount : 0)],
        ),
      ),
    );
  }
}
