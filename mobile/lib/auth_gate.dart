import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/api.dart';
import 'data/app_state.dart';
import 'data/models.dart';
import 'env.dart';
import 'parent/parent_app.dart';
import 'parent/parent_state.dart';
import 'push.dart' as push;
import 'screens/shell.dart';
import 'theme.dart';

// Signed out: the welcome screen. Signed in: find the person's school
// (school_members), then open the app, or say they don't have access yet.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

enum _Status { loading, signedOut, checking, member, denied, parent, stuck }

class _AuthGateState extends State<AuthGate> {
  _Status status = _Status.loading;
  AppState? app;
  ParentState? parent;
  String? current; // the user id already resolved (token refreshes re-fire)
  String error = '';
  late final StreamSubscription<AuthState> sub;

  @override
  void initState() {
    super.initState();
    sub = db.auth.onAuthStateChange.listen((s) => resolve(s.session), onError: (_) => setState(() => status = _Status.signedOut));
    resolve(db.auth.currentSession);
  }

  @override
  void dispose() {
    sub.cancel();
    super.dispose();
  }

  Future<void> resolve(Session? session) async {
    final u = session?.user;
    if (u == null) {
      current = null;
      app = null;
      parent = null;
      return setState(() => status = _Status.signedOut);
    }
    if (current == u.id) return;
    current = u.id;
    // Parents sign in with a phone number and no email.
    if ((u.email ?? '').isEmpty) {
      return setState(() {
        parent = ParentState(phone: u.phone ?? '');
        status = _Status.parent;
      });
    }
    setState(() => status = _Status.checking);
    try {
      // One quiet retry before asking the person to try again.
      Future<List<Membership>> load() => listMemberships(u.email!).timeout(const Duration(seconds: 10));
      final list = await load().catchError((_) => load());
      if (list.isEmpty) return setState(() => status = _Status.denied);
      final chosen = await AppState.chosenSchool();
      final m = list.firstWhere((m) => m.school.id == chosen, orElse: () => list.first);
      final state = AppState(user: u, memberships: list, membership: m);
      setState(() {
        app = state;
        status = _Status.member;
      });
      state.load();
    } catch (_) {
      current = null;
      setState(() => status = _Status.stuck);
    }
  }

  Future<void> signIn() async {
    setState(() => error = '');
    try {
      await db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: authRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
        queryParams: {'prompt': 'select_account'},
      );
    } catch (_) {
      setState(() => error = 'Sign-in failed. Please try again.');
    }
  }

  Future<void> signOut() => push.signOut();

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case _Status.member:
        return AppScope(state: app!, child: const Shell());
      case _Status.signedOut:
        return _Welcome(onSignIn: signIn, error: error);
      case _Status.loading:
      case _Status.checking:
        return const _Message(busy: true, text: 'Checking access…');
      case _Status.denied:
        return _Message(
          title: 'No access yet',
          text: 'This Google account isn’t part of a school on Godview. Ask your school to add you, or send a join request at godview.in.',
          action: OutlinedButton(onPressed: signOut, child: const Text('Use another account')),
        );
      case _Status.parent:
        return ParentScope(state: parent!, child: const ParentShell());
      case _Status.stuck:
        return _Message(
          title: 'Couldn’t reach Godview',
          text: 'Check your internet and try again.',
          action: Column(mainAxisSize: MainAxisSize.min, children: [
            FilledButton(onPressed: () => resolve(db.auth.currentSession), child: const Text('Try again')),
            const SizedBox(height: 8),
            TextButton(onPressed: signOut, child: const Text('Sign out')),
          ]),
        );
    }
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onSignIn, required this.error});
  final VoidCallback onSignIn;
  final String error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Align(
                alignment: Alignment.centerLeft,
                child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.asset('assets/logo.png', width: 64, height: 64, fit: BoxFit.cover)),
              ),
              const SizedBox(height: 20),
              const Text('Godview', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              const Text('Your school, in one place.', style: TextStyle(fontSize: 16, color: C.text3)),
              const Spacer(flex: 2),
              FilledButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ParentSignIn())),
                child: const Text('I’m a parent'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: onSignIn, child: const Text('School staff: continue with Google')),
              if (error.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(error, textAlign: TextAlign.center, style: const TextStyle(color: C.danger)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({this.title, required this.text, this.action, this.busy = false});
  final String? title;
  final String text;
  final Widget? action;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (busy) const Padding(padding: EdgeInsets.only(bottom: 16), child: CircularProgressIndicator(strokeWidth: 2.5)),
              if (title != null) Text(title!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              if (title != null) const SizedBox(height: 8),
              Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.text3, height: 1.4)),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ]),
          ),
        ),
      ),
    );
  }
}
