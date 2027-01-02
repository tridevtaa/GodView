import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/ph.dart';

import '../data/app_state.dart';
import 'academics.dart';
import 'ai_employee.dart';
import 'fees.dart';
import 'home.dart';
import '../push.dart';
import '../widgets/tab_bar.dart';
import 'messages.dart';
import 'more.dart';
import 'staff_access.dart' show openStaffAccess;
import 'notices.dart';
import 'planner.dart';
import 'live_search.dart';
import 'student_fees.dart';
import 'student_form.dart';
import 'students.dart';
import '../widgets/kept_nav.dart';
import '../widgets/quick_actions.dart';
import '../widgets/student_picker.dart';
import '../data/widget_sync.dart';
import 'dart:async';

// The signed-in app: one screen per tab, and the floating tab bar the web
// app has on phones.
class Shell extends StatefulWidget {
  const Shell({super.key});

  static void goTo(BuildContext context, String tab, [String? view]) => context.findAncestorStateOfType<_ShellState>()?.go(tab, view);

  // What a pull past Home's left edge opens (Demi, at Premium schools).
  static void setLeftEdge(BuildContext context, VoidCallback? f) {
    final shell = context.findAncestorStateOfType<_ShellState>();
    if (shell != null) shell.leftEdge = f;
  }

  // The same, from a tap (More, Search).
  static void askDemi(BuildContext context) => context.findAncestorStateOfType<_ShellState>()?.leftEdge?.call();

  // Where to open a page so the bars stay: the tabs' own navigator.
  static NavigatorState nav(BuildContext context) {
    final shell = context is StatefulElement && context.state is _ShellState ? context.state as _ShellState : context.findAncestorStateOfType<_ShellState>();
    return shell?._nav.currentState ?? Navigator.of(context);
  }

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String key = 'home';
  // The tabs side by side: a swipe moves between them. Each is built the
  // first time it shows, then kept.
  final _pages = PageController();
  List<String> _pageKeys = const ['home'];
  VoidCallback? leftEdge;
  double _pull = 0;
  bool _pulled = false;
  final _search = GlobalKey<LiveSearchState>();
  bool searching = false;
  final _nav = GlobalKey<NavigatorState>();
  int depth = 1; // pages open in the tabs' navigator

  // A context inside the tabs' navigator, for opening pages and sheets.
  BuildContext get _inside => _nav.currentContext ?? context;

  // Academics isn't a tab any more (Search took its place): it opens as a
  // page, from Home's cards, Search, quick actions and notifications.
  void go(String k, [String? view]) {
    if (k == 'academics') {
      final app = AppScope.of(context);
      _nav.currentState?.push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: AcademicsScreen(initial: view))));
      return;
    }
    _search.currentState?.close();
    _nav.currentState?.popUntil((r) => r.isFirst);
    setState(() => key = k);
    final i = _pageKeys.indexOf(k);
    if (i >= 0 && _pages.hasClients && _pages.page?.round() != i) _pages.jumpToPage(i);
  }

  // Past Home's left edge: Demi, once per pull.
  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.horizontal) return false;
    if (n is ScrollStartNotification) {
      _pull = 0;
      _pulled = false;
    } else if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null && n.metrics.pixels <= 0) {
      _pull -= n.overscroll;
      if (_pull > 56 && !_pulled && leftEdge != null) {
        _pulled = true;
        leftEdge!();
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Push.start(onOpen: _open, onShown: _shown);
      _widgetTaps = WidgetSync.listen(_open);
      _looks = Timer.periodic(const Duration(seconds: 30), (_) => _look());
    });
  }

  StreamSubscription<Uri?>? _widgetTaps;
  Timer? _looks;

  // Who just wrote on WhatsApp, while the app is open. Phones that get no
  // notifications are told here, once for each message.
  Future<void> _look() async {
    if (!mounted || (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) != AppLifecycleState.resumed) return;
    final app = AppScope.of(context), it = (await app.refreshWa())?['newest'] as Map?;
    if (it == null || Push.available) return;
    final prefs = await SharedPreferences.getInstance(), key = 'godview.waSeen:${app.school.id}';
    if (prefs.getString(key) == it['message']) return;
    await prefs.setString(key, '${it['message']}');
    _shown('${it['name']} on WhatsApp', '${it['says']}', PushTarget(go: 'ai-employee', chat: '${it['id']}'));
  }

  @override
  void dispose() {
    Push.stopListening();
    _widgetTaps?.cancel();
    _looks?.cancel();
    _pages.dispose();
    super.dispose();
  }

  // Where a tapped notification (or home screen widget) leads: a
  // conversation, the noticeboard, or a section.
  void _open(PushTarget to) {
    if (!mounted) return;
    final app = AppScope.of(context);
    final nav = _nav.currentState!;
    if (to.thread != null) {
      nav.push(MaterialPageRoute(builder: (_) => ChatScreen(app: app, studentId: to.thread!)));
    } else if (to.notice != null) {
      nav.push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
    } else {
      nav.popUntil((r) => r.isFirst);
      if (to.go == 'access' && app.role == 'owner') {
        go('home');
        openStaffAccess(nav.context, app);
        return;
      }
      if (to.go == 'ai-employee' && app.hasEmployee) {
        go('home');
        if (to.chat != null) {
          openWhatsApp(nav.context, app, chat: to.chat);
        } else {
          openEmployee(nav.context, app, brief: to.brief);
        }
        return;
      }
      if (to.go == 'attendance' && !app.seesAttendance) return go('home');
      if (to.go == 'attendance' || to.go == 'homework' || to.go == 'results') {
        go('home'); // over Home, so the tab bar doesn't point at another tab
        return go('academics', to.go);
      }
      if (to.go == 'timetable' || to.go == 'calendar') {
        go('home');
        return openPlanner(_inside, app, to.go!);
      }
      go(switch (to.go) {
        'fees' || 'payment-log' => app.seesFees ? 'fees' : 'home',
        'requests' || 'inbox' => app.classroom ? 'messages' : 'home',
        _ => 'home',
      });
    }
  }

  // One that came while the app was open: a note at the bottom, to open it.
  void _shown(String title, String body, PushTarget? to) {
    if (!mounted) return;
    final app = AppScope.of(context);
    if (to?.thread != null) app.refreshInbox();
    if (to?.chat != null) {
      unawaited(app.refreshWa());
      if (waOnScreen) return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text([title, body].where((x) => x.isNotEmpty).join(': '), maxLines: 2, overflow: TextOverflow.ellipsis),
        action: to == null ? null : SnackBarAction(label: 'Open', onPressed: () => _open(to)),
        duration: const Duration(seconds: 5),
      ));
  }

  // Outline at rest, filled when chosen (Phosphor, as one family).
  static const _all = [
    ('home', Ph.house, PhFill.house, 'Home'),
    ('students', Ph.graduationCap, PhFill.graduationCap, 'Students'),
    ('fees', Ph.currencyInr, PhBold.currencyInr, 'Fees'),
    ('messages', Ph.paperPlaneTilt, PhFill.paperPlaneTilt, 'Messages'),
    // As on the web: More at the end (Search is the bar above, beside the +).
    ('more', Ph.squaresFour, PhFill.squaresFour, 'More'),
  ];

  static Widget _screen(String k) => switch (k) {
        'students' => const StudentsScreen(),
        'fees' => const FeesScreen(),
        'messages' => const MessagesScreen(),
        _ => const HomeScreen(),
      };

  // The + menu, as on the web: what this person does most, by role.
  List<QuickAction> _actions(AppState app) {
    void push(Widget w) => _nav.currentState?.push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: w)));
    return [
      if (app.editsStudents) QuickAction('Add student', Ph.userPlus, () => openStudentForm(_inside, app)),
      if (app.collectsFees)
        QuickAction('Collect fee', Ph.currencyInr, () async {
          final s = await pickStudent(context, app, showDue: true);
          if (s != null && mounted) _nav.currentState?.push(MaterialPageRoute(builder: (_) => StudentFees(student: s, app: app, collectNow: true)));
        }),
      if (app.role == 'teacher' && app.classTeacherOf.isNotEmpty && app.marksAttendance) QuickAction('Mark attendance', Ph.checkSquareOffset, () => go('academics', 'attendance')),
      if (app.givesHomework) QuickAction('Give homework', Ph.books, () => go('academics', 'homework')),
      if (app.role == 'teacher' && app.writesResults) QuickAction('Add result', Ph.chartBar, () => go('academics', 'results')),
      if (app.role == 'teacher' || (app.isAdmin && app.writesPlanner)) QuickAction('Add exam', Ph.exam, () => openPlanner(_inside, app, 'datesheet')),
      if (app.postsNotices) QuickAction('Post notice', Ph.megaphone, () => push(ComposeNotice(app: app))),
      if (app.editsCalendar) QuickAction('Add to calendar', Ph.calendarPlus, () => openPlanner(_inside, app, 'calendar')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tabs = _all.where((t) => switch (t.$1) { 'fees' => app.seesFees, 'messages' => app.classroom, _ => true }).toList();
    final pages = tabs.where((t) => t.$1 != 'more').toList();
    _pageKeys = [for (final t in pages) t.$1];
    final tab = tabs.indexWhere((t) => t.$1 == key).clamp(0, tabs.length - 1);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final double lift = (bottom > 0 ? bottom : 10.0) + 64 + 9; // the tab bar (64), then a 9 gap
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final searchRoom = lift + 44 + 10; // the bars, with the search bar on top
    return PopScope(
      canPop: tabs[tab].$1 == 'home' && !searching && depth <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (searching) {
          _search.currentState?.close();
        } else if (depth > 1) {
          _nav.currentState?.maybePop();
        } else {
          go('home');
        }
      },
      child: Scaffold(
        extendBody: true,
        // The screens' own Scaffolds make room for the keyboard; this one
        // keeps its full height so the search bar can ride above it.
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          KeptNav(
            navKey: _nav,
            room: searchRoom,
            onDepth: (n) => setState(() => depth = n),
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: PageView(
                controller: _pages,
                physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
                onPageChanged: (i) {
                  if (i < pages.length && pages[i].$1 != key) setState(() => key = pages[i].$1);
                },
                children: [for (final t in pages) _Kept(key: ValueKey(t.$1), child: _screen(t.$1))],
              ),
            ),
          ),
          // Above the tab bar, as on the web's phones: the search bar, and the
          // + beside it. The + steps aside while searching or typing.
          Positioned.fill(
            child: LiveSearch(key: _search, app: app, lift: lift, keyboard: keyboard, onSearching: (v) => setState(() => searching = v)),
          ),
          Positioned.fill(child: QuickActions(actions: _actions(app), bottom: lift, hidden: keyboard > 0 || searching)),
        ]),
        bottomNavigationBar: PillTabBar(
          index: tab,
          onTap: (i) {
            if (tabs[i].$1 == 'more') {
              showMore(context, app);
            } else {
              go(tabs[i].$1);
            }
          },
          items: [for (final t in tabs) TabItem(t.$2, t.$3, t.$4, badge: t.$1 == 'messages' ? app.inboxCount : 0, action: t.$1 == 'more')],
        ),
      ),
    );
  }
}

// A tab kept alive once built, so swiping away doesn't lose its place.
class _Kept extends StatefulWidget {
  const _Kept({super.key, required this.child});
  final Widget child;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
