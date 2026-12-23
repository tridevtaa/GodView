import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';

import '../widgets/account_switcher.dart';
import '../widgets/ph.dart';

import '../push.dart' as push;
import '../data/widget_sync.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/kept_nav.dart';
import '../widgets/logo_splash.dart';
import '../widgets/tab_bar.dart';
import 'parent_api.dart';
import 'parent_home.dart';
import 'parent_more.dart';
import 'parent_state.dart';
import 'parent_tabs.dart';

// The parent app, as on the web (godview.in/parent): their child's Home,
// Fees, Homework and Messages. A parent with more than one child switches
// on Home.
class ParentShell extends StatefulWidget {
  const ParentShell({super.key});

  // For screens inside: switch tabs (e.g. Home's cards).
  static void goTo(BuildContext context, String tab) => context.findAncestorStateOfType<_ParentShellState>()?.go(tab);

  @override
  State<ParentShell> createState() => _ParentShellState();
}

class _ParentShellState extends State<ParentShell> with WidgetsBindingObserver {
  String key = 'home';
  final _built = <String>{'home'};
  final _nav = GlobalKey<NavigatorState>();
  int depth = 1; // pages open over the tabs
  bool? mustSetPassword; // first sign-in, on a login code from the school
  Timer? timer;
  String? seenChild;

  static const _tabs = [
    ('home', Ph.house, PhFill.house, 'Home', ''),
    ('fees', Ph.currencyInr, PhBold.currencyInr, 'Fees', 'fees'),
    ('results', Ph.chartBar, PhFill.chartBar, 'Results', 'results'),
    ('homework', Ph.books, PhFill.books, 'Homework', 'homework'),
    ('messages', Ph.paperPlaneTilt, PhFill.paperPlaneTilt, 'Messages', 'inbox'),
  ];

  ParentState get state => ParentScope.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    parentHasOwnPassword().then((own) => mounted ? setState(() => mustSetPassword = !own) : null, onError: (_) => mounted ? setState(() => mustSetPassword = false) : null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      state.load();
      _registration = _startPush(state.me);
      widgetTaps = WidgetSync.listen(_open);
    });
    // The red counts: every minute, and when the app comes back.
    timer = Timer.periodic(const Duration(minutes: 1), (_) => state.loadUnread());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) state.loadUnread();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    push.Push.stopListening();
    widgetTaps?.cancel();
    super.dispose();
  }

  Future<void>? _registration;

  Future<void> _startPush(String account) async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted && prefs.getBool('godview.push.off.$account') != true) {
      await push.Push.start(onOpen: _open, onShown: _shown);
    }
  }

  Future<void> togglePush(bool enabled, String account) async {
    final prefs = await SharedPreferences.getInstance();
    await _registration;
    if (!mounted) return;
    if (enabled) {
      await push.Push.start(onOpen: _open, onShown: _shown);
      if (!await push.Push.registered()) throw StateError('Not registered');
    } else {
      await push.Push.unsubscribe();
    }
    await prefs.setBool('godview.push.off.$account', !enabled);
  }

  void go(String k) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    _nav.currentState?.popUntil((r) => r.isFirst);
    setState(() {
      key = k;
      _built.add(k);
    });
    _enter();
  }

  // Opening a section marks it seen (and keeps when it was last seen, for New).
  void _enter() {
    final section = _tabs.firstWhere((t) => t.$1 == key).$5;
    if (section.isNotEmpty) state.enter(section);
  }

  StreamSubscription<Uri?>? widgetTaps;

  push.PushTarget? pendingTarget;

  void _open(push.PushTarget to) {
    if (state.children == null) {
      pendingTarget = to;
      return;
    }
    if (!mounted) return;
    final target = to.thread ?? to.child;
    if (target != null && state.children != null && !state.children!.any((c) => c.id == target)) return;
    if (target != null) state.pick(target);
    if (to.thread != null) {
      return go('messages');
    }
    if (to.notice != null) {
      go('home');
      return openNotices(context, state);
    }
    switch (to.go) {
      case 'datesheet':
        go('home');
        return openDatesheet(context, state);
      case 'calendar':
        go('home');
        return openCalendar(context, state);
      case 'timetable':
        go('home');
        return openDatesheet(context, state, 'timetable');
      case 'notices':
        go('home');
        return openNotices(context, state);
      case 'attendance':
        // This month's days, as from the attendance card on Home.
        go('home');
        final child = state.child;
        if (child == null) return;
        _nav.currentState?.push(MaterialPageRoute(builder: (_) => ChildAttendance(child: child)));
        return;
    }
    go(switch (to.go) {
      'fees' => 'fees',
      'results' => 'results',
      'homework' => 'homework',
      'requests' || 'inbox' => 'messages',
      _ => 'home',
    });
  }

  void _shown(String title, String body, push.PushTarget? to) {
    if (!mounted) return;
    state.loadUnread();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text([title, body].where((x) => x.isNotEmpty).join(': '), maxLines: 2, overflow: TextOverflow.ellipsis),
          action: to == null ? null : SnackBarAction(label: 'Open', onPressed: () => _open(to)),
          duration: const Duration(seconds: 5),
        ),
      );
  }

  static Widget _screen(String k) => switch (k) {
    'fees' => const ParentFees(),
    'results' => const ParentResults(),
    'homework' => const ParentHomework(),
    'messages' => const ParentMessages(),
    _ => const ParentHome(),
  };

  @override
  Widget build(BuildContext context) {
    final st = state;
    if (mustSetPassword == true) return SetPassword(required: true, onDone: () => setState(() => mustSetPassword = false));
    // A different child on screen: the open section counts as seen for them.
    if (st.childId != seenChild) {
      seenChild = st.childId;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _enter() : null);
    }
    final child = st.child;
    if (child == null && st.error == null && st.children == null) return const LogoSplash(intro: false);
    if (child == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: st.error != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: ErrorNote(st.error!, onRetry: st.load),
                  )
                : st.children == null
                ? const CircularProgressIndicator(strokeWidth: 2.5)
                : _NotLinked(phone: st.me),
          ),
        ),
      );
    }
    final pending = pendingTarget;
    if (pending != null) {
      pendingTarget = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(pending);
      });
    }
    final tab = _tabs.indexWhere((t) => t.$1 == key);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      canPop: tab == 0 && depth <= 1,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : (depth > 1 ? _nav.currentState?.maybePop() : go('home')),
      child: Scaffold(
        extendBody: true,
        body: KeptNav(
          navKey: _nav,
          room: (bottom > 0 ? bottom : 10.0) + 64 + 10,
          onDepth: (n) => setState(() => depth = n),
          child: IndexedStack(index: tab, children: [for (final t in _tabs) _built.contains(t.$1) ? _screen(t.$1) : const SizedBox()]),
        ),
        bottomNavigationBar: PillTabBar(
          index: tab,
          onTap: (i) => go(_tabs[i].$1),
          items: [for (final t in _tabs) TabItem(t.$2, t.$3, t.$4, badge: t.$5.isEmpty || t.$1 == key ? 0 : st.count(t.$5))],
        ),
      ),
    );
  }
}

String showPhone(String p) => p.replaceFirstMapped(RegExp(r'^\+?91(\d{5})(\d{5})$'), (m) => '+91 ${m[1]} ${m[2]}');

class _NotLinked extends StatelessWidget {
  const _NotLinked({required this.phone});
  final String phone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('We couldn’t find your child', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(
          '${showPhone(phone)} isn’t linked to a current student. If your child is at the school, ask the office to add this number as a parent in their profile, then log in again.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: C.text3, height: 1.4),
        ),
        const SizedBox(height: 20),
        OutlinedButton(onPressed: push.signOut, child: const Text('Use a different number')),
      ],
    ),
  );
}

// The parent's menu: their number, Change password, Log out.
void showParentAccount(BuildContext context, ParentState st) {
  final shell = context.findAncestorStateOfType<_ParentShellState>();
  showModalBottomSheet<void>(
    isScrollControlled: true,
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    backgroundColor: C.surface,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
       child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundColor: C.brandSoft,
              child: Icon(Icons.phone_iphone_rounded, color: C.brand, size: 20),
            ),
            title: Text(showPhone(st.me), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(st.children?.map((c) => c.first).join(', ') ?? ''),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('My profile'),
            onTap: () {
              Navigator.of(sheet).pop();
              openProfile(context, st);
            },
          ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notification preferences'),
            onTap: () {
              Navigator.of(sheet).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _Notifications(st: st, shell: shell),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.lock_outline_rounded),
            title: const Text('Change password'),
            onTap: () {
              Navigator.of(sheet).pop();
              Navigator.of(context).push(MaterialPageRoute(builder: (page) => SetPassword(onDone: () => Navigator.of(page).pop())));
            },
          ),
          const Divider(),
          const AccountRows(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Log out'),
            onTap: () {
              Navigator.of(sheet).pop();
              push.signOut();
            },
          ),
          const SizedBox(height: 8),
        ],
       ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- sign in ---

// Mobile number the school has, and a password. The first time, that's a
// one-time login code the school sends (like K7M2-Q9XP).
class ParentSignIn extends StatefulWidget {
  const ParentSignIn({super.key});

  @override
  State<ParentSignIn> createState() => _ParentSignInState();
}

class _ParentSignInState extends State<ParentSignIn> {
  final phone = TextEditingController();
  final password = TextEditingController();
  bool show = false, busy = false;
  String error = '';

  static const _messages = {
    'wrong': 'That number and password didn’t match. First time? Use the login code the school sent you, like K7M2-Q9XP. Codes work once, for 14 days.',
    'locked': 'Too many tries for this number. Please wait 15 minutes and try again.',
    'custom': 'You’ve set your own password for this number. Use that one, or ask the school office for help.',
    'error': 'Couldn’t log in right now. Check your connection and try again.',
  };

  String get digits {
    final d = phone.text.replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  bool get valid => RegExp(r'^[6-9]\d{9}$').hasMatch(digits) && password.text.trim().length >= 5;

  @override
  void dispose() {
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!valid || busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await parentPasswordLogin(digits, password.text.trim());
      // The sign-in opens the parent app (AuthGate); this screen goes.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = _messages['$e'] ?? _messages['error']!;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: C.appBg),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
          children: [
            const Text('Parent login', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            const SizedBox(height: 6),
            const Text('Use the mobile number the school has for you.', style: TextStyle(color: C.text3)),
            const SizedBox(height: 28),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              maxLength: 14,
              decoration: const InputDecoration(
                labelText: 'Mobile number',
                counterText: '',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 18, right: 6),
                  child: Text('+91', style: TextStyle(fontSize: 16, color: C.text2)),
                ),
                prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: password,
              obscureText: !show,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Password or login code',
                suffixIcon: IconButton(
                  tooltip: show ? 'Hide password' : 'Show password',
                  onPressed: () => setState(() => show = !show),
                  icon: Icon(show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                ),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text('First time? Use the login code your school sent you, like K7M2-Q9XP.', style: TextStyle(fontSize: 13, color: C.text3)),
            ),
            if (error.isNotEmpty) ...[const SizedBox(height: 16), ErrorNote(error)],
            const SizedBox(height: 24),
            FilledButton(onPressed: valid && !busy ? _submit : null, child: Text(busy ? 'Logging in…' : 'Log in')),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- password ---

// The parent's own password (8 or more characters). required: the first
// sign-in, which can't be skipped.
class SetPassword extends StatefulWidget {
  const SetPassword({super.key, this.required = false, required this.onDone});
  final bool required;
  final VoidCallback onDone;

  @override
  State<SetPassword> createState() => _SetPasswordState();
}

class _SetPasswordState extends State<SetPassword> {
  final pw = TextEditingController();
  final again = TextEditingController();
  bool busy = false, done = false;
  String error = '';

  @override
  void dispose() {
    pw.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (pw.text.length < 8) return setState(() => error = 'Use at least 8 characters.');
    if (pw.text != again.text) return setState(() => error = 'The two passwords don’t match.');
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await setParentPassword(pw.text);
      if (mounted) setState(() => done = true);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t change the password. Please try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.required;
    return Scaffold(
      appBar: req
          ? AppBar(
              backgroundColor: C.appBg,
              actions: [TextButton(onPressed: push.signOut, child: const Text('Log out'))],
            )
          : AppBar(title: const Text('Change password')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: done
              ? [
                  const Icon(Icons.check_circle_rounded, color: C.success, size: 44),
                  const SizedBox(height: 12),
                  Text(
                    req ? 'All set. Use this password next time you log in.' : 'Password changed. Use your new password next time you log in.',
                    style: const TextStyle(fontSize: 16, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: widget.onDone, child: Text(req ? 'Continue' : 'Done')),
                ]
              : [
                  if (req) const Text('Set your password', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                  if (req) const SizedBox(height: 8),
                  Text(
                    req
                        ? 'You logged in with a one-time code from the school. Choose your own password to keep your child’s details safe.'
                        : 'After this, only the new password works.',
                    style: const TextStyle(color: C.text3, height: 1.4),
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: pw,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: const InputDecoration(labelText: 'New password'),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: again,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: const InputDecoration(labelText: 'Type it again'),
                    onSubmitted: (_) => _save(),
                  ),
                  if (error.isNotEmpty) ...[const SizedBox(height: 14), ErrorNote(error)],
                  const SizedBox(height: 22),
                  FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Saving…' : 'Save password')),
                ],
        ),
      ),
    );
  }
}

class _Notifications extends StatefulWidget {
  const _Notifications({required this.st, required this.shell});
  final ParentState st;
  final _ParentShellState? shell;
  @override
  State<_Notifications> createState() => _NotificationsState();
}

class _NotificationsState extends State<_Notifications> {
  bool? enabled;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    push.Push.registered().then(
      (v) {
        if (mounted) setState(() => enabled = v);
      },
      onError: (_) {
        if (mounted) setState(() => enabled = false);
      },
    );
  }

  Future<void> change(String section, bool value) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (section == 'push') {
        await widget.shell!.togglePush(value, widget.st.me);
        enabled = value;
      } else {
        await widget.st.setBadge(section, value);
      }
    } catch (_) {
      error = section == 'push' ? 'Couldn’t update notifications. Check device permissions and your connection.' : 'Couldn’t save preferences.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const options = {'inbox': 'Messages and requests', 'fees': 'Fees', 'homework': 'Homework', 'results': 'Results', 'datesheet': 'Exams', 'notices': 'Notices'};
    return Scaffold(
      appBar: AppBar(title: const Text('Notification preferences')),
      body: ListView(
        children: [
          if (push.Push.available && widget.shell != null)
            SwitchListTile(
              title: const Text('Push notifications'),
              subtitle: const Text('For this account on this phone'),
              value: enabled ?? false,
              onChanged: busy || enabled == null ? null : (v) => change('push', v),
            )
          else
            const ListTile(title: Text('Push notifications unavailable on this device')),
          if (error != null)
            ListTile(
              title: Text(error!, style: const TextStyle(color: C.danger)),
            ),
          const Divider(),
          const ListTile(title: Text('Unread badges'), subtitle: Text('Choose which counts appear in the app for all your children. This does not change push delivery.')),
          for (final e in options.entries) SwitchListTile(title: Text(e.value), value: !widget.st.muted.contains(e.key), onChanged: busy ? null : (v) => change(e.key, v)),
        ],
      ),
    );
  }
}
