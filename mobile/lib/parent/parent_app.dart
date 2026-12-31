import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';

import '../widgets/access_panel.dart';
import '../widgets/account_switcher.dart';
import '../widgets/ph.dart';

import '../push.dart' as push;
import '../data/demi_asks.dart';
import '../data/widget_sync.dart';
import '../screens/demi.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart' show DemiFace;
import '../widgets/kept_nav.dart';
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

  // Demi, about this parent's own children (Premium schools).
  static void askDemi(BuildContext context) => context.findAncestorStateOfType<_ParentShellState>()?._askDemi();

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

  void _askDemi() {
    final child = state.child;
    if (child == null) return;
    openDemi(
      context,
      schoolId: child.schoolId,
      name: '',
      child: (child.id, child.name),
      pages: const [('home', 'Home'), ('fees', 'Fees'), ('results', 'Results'), ('homework', 'Homework'), ('datesheet', 'Datesheet'), ('inbox', 'Messages'), ('attendance', 'Attendance'), ('notices', 'Notices'), ('calendar', 'Calendar')],
      asks: demiAsks('parent'),
      onAct: (_, target, id) => _open(push.PushTarget(go: target, child: id)),
    );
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

  Future<void> _leave() => push.signOut(thisDeviceOnly: true);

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
    if (child == null) {
      if (st.children != null && st.error == null && !st.loading) return _NotLinked(phone: st.me);
      return FamilyAccess(
        phone: st.me, error: st.error, loading: st.loading, onRetry: st.load,
        onSwitch: () => showAccounts(context, _leave),
        onLeave: _leave,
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

// Account actions stay available even if loading or retrying never succeeds.
class FamilyAccess extends StatelessWidget {
  const FamilyAccess({super.key, required this.phone, required this.error, required this.loading, required this.onRetry, required this.onSwitch, required this.onLeave});
  final String phone;
  final String? error;
  final bool loading;
  final VoidCallback onRetry, onSwitch, onLeave;

  @override
  Widget build(BuildContext context) => AccessPanel(
    pass: SchoolPass(
      name: 'Family access',
      caption: maskedPhone(phone),
      picture: error == null ? 'backpack' : 'magnifier',
      scanning: loading || error == null,
    ),
    title: error == null ? 'Opening your family account' : 'Couldn’t load your children’s details',
    detail: error == null ? 'Checking your school records…' : error!.startsWith('Couldn’t load your children') ? 'Try again or choose another account.' : error!,
    children: [
      const SizedBox(height: 24),
      if (error != null) ...[
        AccessButton('Try again', busy: loading, onPressed: onRetry),
        const SizedBox(height: 10),
      ],
      OutlinedButton(onPressed: onSwitch, child: const Text('Switch account')),
      const SizedBox(height: 6),
      TextButton(onPressed: onLeave, child: const Text('Sign out and go back')),
    ],
  );
}

class _NotLinked extends StatelessWidget {
  const _NotLinked({required this.phone});
  final String phone;

  @override
  Widget build(BuildContext context) => AccessPanel(
    pass: SchoolPass(name: 'Family access', caption: maskedPhone(phone), picture: 'magnifier'),
    title: 'We couldn’t find your child',
    detail: 'This number isn’t linked to a current student. Ask the school office to add it, then log in again.',
    children: [
      const SizedBox(height: 26),
      AccessButton('Use a different number', busy: false, onPressed: () => push.signOut(thisDeviceOnly: true)),
      TextButton(onPressed: () => showAccounts(context, () => push.signOut(thisDeviceOnly: true)), child: const Text('Switch account')),
    ],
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: SchoolPass(
              name: st.children?.map((c) => c.first).join(', ') ?? 'Parent',
              caption: showPhone(st.me),
              face: st.child == null ? null : Photo(student: st.child!.student, size: 62),
            ),
          ),
          const Divider(),
          if (st.child?.school['plan'] == 'premium')
            ListTile(
              leading: const DemiFace(size: 26),
              title: const Text('Ask Demi'),
              onTap: () {
                Navigator.of(sheet).pop();
                shell?._askDemi();
              },
            ),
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
  Widget build(BuildContext context) => AccessPanel(
    pic: 'backpack',
    pass: SchoolPass(name: 'Family access', caption: maskedPhone(phone.text), picture: 'backpack'),
    title: 'Parent login',
    detail: 'Use the mobile number on file at school.',
    children: [
      const SizedBox(height: 26),
      AutofillGroup(
        child: Column(children: [
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            maxLength: 14,
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              counterText: '',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 17, right: 8),
                child: Text('+91', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.text2)),
              ),
              prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
            ),
            onChanged: (_) => setState(() => error = ''),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: password,
            obscureText: !show,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Password or code',
              suffixIcon: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton(onPressed: () => setState(() => show = !show), child: Text(show ? 'Hide' : 'Show')),
              ),
            ),
            onChanged: (_) => setState(() => error = ''),
            onSubmitted: (_) => _submit(),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      if (error.isNotEmpty)
        ErrorNote(error)
      else
        const Text(
          'First time? Enter the code from your school.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, height: 1.5, color: C.text3),
        ),
      const SizedBox(height: 20),
      AccessButton('Log in', onPressed: valid ? _submit : null, busy: busy),
      const SizedBox(height: 8),
      TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back')),
    ],
  );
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
  bool busy = false;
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
      if (!mounted) return;
      if (!widget.required) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed')));
      widget.onDone();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Couldn’t change the password. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = [
      TextField(
        controller: pw,
        obscureText: true,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.newPassword],
        decoration: const InputDecoration(labelText: 'New password'),
        onChanged: (_) => setState(() => error = ''),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: again,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        decoration: const InputDecoration(labelText: 'Type it again'),
        onChanged: (_) => setState(() => error = ''),
        onSubmitted: (_) => busy ? null : _save(),
      ),
      const SizedBox(height: 14),
      if (error.isNotEmpty)
        ErrorNote(error)
      else
        const Text('At least 8 characters.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.text3)),
      const SizedBox(height: 20),
    ];
    if (widget.required) {
      return AccessPanel(
        pic: 'login',
        title: 'Choose a password',
        detail: 'You’ll use it with your mobile number from now on.',
        children: [
          const SizedBox(height: 26),
          ...fields,
          AccessButton('Save and open', onPressed: pw.text.length >= 8 && again.text.isNotEmpty ? _save : null, busy: busy),
          const SizedBox(height: 8),
          const TextButton(onPressed: push.signOut, child: Text('Log out')),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: [
            const Text('After this, only the new password works.', style: TextStyle(color: C.text3, height: 1.4)),
            const SizedBox(height: 22),
            ...fields,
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
