import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../theme.dart';
import 'academics.dart';
import 'fees.dart';
import 'home.dart';
import 'messages.dart';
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
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Container(
            height: 62,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: C.border),
              boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 20, offset: Offset(0, 6))],
            ),
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: Semantics(
                      selected: tab == i,
                      button: true,
                      label: tabs[i].$1 == 'messages' && app.inboxCount > 0 ? '${tabs[i].$4}, ${app.inboxCount} unread' : tabs[i].$4,
                      child: InkResponse(
                        onTap: () => go(tabs[i].$1),
                        radius: 32,
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 52,
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: tab == i ? C.brandSoft : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Badge(
                              isLabelVisible: tabs[i].$1 == 'messages' && app.inboxCount > 0,
                              label: Text('${app.inboxCount}'),
                              backgroundColor: C.danger,
                              child: Icon(tab == i ? tabs[i].$3 : tabs[i].$2, color: tab == i ? C.brand : C.text2, size: 25),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
