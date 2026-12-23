import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/accounts.dart';
import 'data/api.dart';
import 'data/app_state.dart';
import 'data/models.dart';
import 'env.dart';
import 'parent/parent_app.dart';
import 'parent/parent_state.dart';
import 'push.dart' as push;
import 'screens/shell.dart';
import 'screens/two_step.dart';
import 'screens/staff_signup.dart';
import 'widgets/access_panel.dart';
import 'widgets/account_switcher.dart';
import 'widgets/logo_splash.dart';

// Signed out: the welcome screen. Signed in: find the person's school
// (school_members), then open the app, or say they don't have access yet.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

enum _Status { loading, signedOut, checking, twoStep, member, denied, parent, stuck }

class _AuthGateState extends State<AuthGate> {
  _Status status = _Status.loading;
  AppState? app;
  ParentState? parent;
  String? current; // the user id already resolved (token refreshes re-fire)
  String error = '';
  String twoStepMode = 'code';
  late final StreamSubscription<AuthState> sub;
  // The logo plays to the end once, however quickly access is known.
  bool introDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(introLength + const Duration(milliseconds: 150), () => mounted ? setState(() => introDone = true) : null);
    // Home's film opens on this frame; have it ready before the splash ends.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? precacheImage(const AssetImage('assets/hero_poster.jpg'), context) : null);
    // An auth error (a failed refresh, a bad sign-in link) only sends them
    // to the welcome screen if there's no session left, and then forgets
    // who was signed in, so the next sign-in is never mistaken for a repeat.
    sub = db.auth.onAuthStateChange.listen((s) {
      // Logged in from Add account, even as the same person: close it.
      if (s.event == AuthChangeEvent.signedIn && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      resolve(s.session);
    }, onError: (_) => resolve(db.auth.currentSession));
    resolve(db.auth.currentSession);
  }

  @override
  void dispose() {
    sub.cancel();
    super.dispose();
  }

  Future<void> resolve(Session? session) async {
    if (!mounted) return;
    final u = session?.user;
    if (u == null) {
      current = null;
      app = null;
      parent = null;
      // Close any page left open on top (Account, More), so the sign-in screen shows.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      return setState(() => status = _Status.signedOut);
    }
    unawaited(Accounts.save(session!)); // the newest, for switching back
    // Already open for this person (a token refresh re-fires): nothing to do.
    // Not when a screen without them shows (welcome, or couldn't check).
    if (current == u.id && status != _Status.signedOut && status != _Status.stuck) return;
    // Another person's pages don't stay open on top.
    Navigator.of(context).popUntil((r) => r.isFirst);
    current = u.id;
    bool stale() => !mounted || current != u.id || db.auth.currentUser?.id != u.id;
    // Parents sign in with a phone number and no email.
    if ((u.email ?? '').isEmpty) {
      return setState(() {
        parent = ParentState(phone: u.phone ?? '');
        status = _Status.parent;
      });
    }
    setState(() => status = _Status.checking);
    try {
      // Two-step login: their code, or (owners, Godview admins) set it up.
      final step = await twoStepState().timeout(const Duration(seconds: 10));
      if (stale()) return;
      if (step != 'ok') {
        return setState(() {
          twoStepMode = step;
          status = _Status.twoStep;
        });
      }
      // One quiet retry before asking the person to try again.
      Future<List<Membership>> load() => listMemberships(u.email!).timeout(const Duration(seconds: 10));
      final list = await load().catchError((_) => load());
      if (stale()) return;
      if (list.isEmpty) return setState(() => status = _Status.denied);
      final chosen = await AppState.chosenSchool();
      if (stale()) return;
      final m = list.firstWhere((m) => m.school.id == chosen, orElse: () => list.first);
      final state = AppState(user: u, memberships: list, membership: m);
      setState(() {
        app = state;
        status = _Status.member;
      });
      state.load();
    } catch (_) {
      if (stale()) return;
      current = null;
      setState(() => status = _Status.stuck);
    }
  }

  Future<void> signIn() async {
    setState(() => error = '');
    try {
      await googleSignIn();
    } catch (_) {
      setState(() => error = 'Sign-in failed. Please try again.');
    }
  }

  Future<void> signOut() => push.signOut();

  @override
  Widget build(BuildContext context) {
    final splash = status == _Status.loading || (!introDone && status != _Status.stuck && status != _Status.denied);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: KeyedSubtree(
        // The welcome screen carries on from the splash's last frame, so no fade.
        // Each account gets its own screens (switching between two parents).
        key: ValueKey(splash || status == _Status.signedOut ? 'splash' : (status, current)),
        child: splash ? const LogoSplash() : _screen(),
      ),
    );
  }

  Widget _screen() {
    switch (status) {
      case _Status.member:
        return AppScope(state: app!, child: Builder(builder: (context) => Shell(key: ValueKey(AppScope.of(context).school.id))));
      case _Status.signedOut:
        return Welcome(onSignIn: signIn, error: error);
      case _Status.twoStep:
        return TwoStep(
          mode: twoStepMode,
          onSignOut: signOut,
          // The same person, now at aal2: look again.
          onDone: () {
            current = null;
            resolve(db.auth.currentSession);
          },
        );
      case _Status.loading:
      case _Status.checking:
        return CheckingAccess(
          email: db.auth.currentUser?.email ?? '',
          name: db.auth.currentUser?.userMetadata?['full_name']?.toString() ?? '',
          onSwitch: () => showAccounts(context, signOut),
          onSignOut: () => push.signOut(thisDeviceOnly: true),
        );
      case _Status.denied:
        return StaffSignup(
          key: ValueKey(current),
          user: db.auth.currentUser!,
          onSignOut: signOut,
          onRefresh: () {
            current = null;
            resolve(db.auth.currentSession);
          },
        );
      case _Status.parent:
        return ParentScope(state: parent!, child: const ParentShell());
      case _Status.stuck:
        return AccessPanel(
          pass: SchoolPass(name: 'Staff', caption: db.auth.currentUser?.email ?? '', picture: 'telephone'),
          title: 'Couldn’t reach Godview',
          detail: 'Check your internet and try again.',
          children: [
            const SizedBox(height: 26),
            FilledButton(onPressed: () => resolve(db.auth.currentSession), child: const Text('Try again')),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => showAccounts(context, signOut), child: const Text('Switch account')),
            TextButton(onPressed: () => push.signOut(thisDeviceOnly: true), child: const Text('Sign out')),
          ],
        );
    }
  }
}

class CheckingAccess extends StatelessWidget {
  const CheckingAccess({super.key, this.name = '', required this.email, required this.onSwitch, required this.onSignOut});
  final String name, email;
  final VoidCallback onSwitch, onSignOut;

  @override
  Widget build(BuildContext context) => AccessPanel(
    pass: SchoolPass(
      name: name.trim().isEmpty ? 'School staff' : name,
      caption: email,
      face: CircleAvatar(radius: 28, backgroundColor: Colors.white24, child: name.trim().isEmpty
          ? const Icon(Icons.person_rounded, size: 38, color: Colors.white)
          : Text(name.trim().characters.first.toUpperCase(), style: const TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.w700))),
      scanning: true,
    ),
    title: 'Checking access',
    detail: 'Finding your school and permissions…',
    children: [
      const SizedBox(height: 26),
      OutlinedButton(onPressed: onSwitch, child: const Text('Switch account')),
      TextButton(onPressed: onSignOut, child: const Text('Sign out and go back')),
    ],
  );
}

// Google, for staff. [hint]: the account to start with (logging in again).
Future<void> googleSignIn({String? hint}) => db.auth.signInWithOAuth(
  OAuthProvider.google,
  redirectTo: authRedirect,
  authScreenLaunchMode: LaunchMode.externalApplication,
  queryParams: hint == null ? {'prompt': 'select_account'} : {'login_hint': hint},
);

class Welcome extends StatelessWidget {
  const Welcome({super.key, required this.onSignIn, required this.error, this.adding = false});
  final VoidCallback onSignIn;
  final String error;
  final bool adding; // Add account: opened over someone's app

  @override
  Widget build(BuildContext context) {
    return LogoStage(
      intro: false,
      content: (context, shown, logoBottom) {
        // Each part rises into place a moment after the one above it.
        Widget rise(double from, Widget child) {
          final p = shown(from, from + 0.45);
          return Opacity(opacity: p, child: Transform.translate(offset: Offset(0, 18 * (1 - p)), child: child));
        }

        final bottom = MediaQuery.of(context).padding.bottom;
        return Stack(children: [
          Positioned(
            left: 28,
            right: 28,
            top: logoBottom + 22,
            child: Column(children: [
              rise(0.3, const Text('Godview', style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: -1.2, height: 1.1))),
              const SizedBox(height: 10),
              rise(0.38, const Text('Your school, in one place.', style: TextStyle(color: Color(0xA6FFFFFF), fontSize: 16, letterSpacing: 0.1))),
            ]),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: bottom + 24,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!adding) rise(0.42, const SavedAccounts()),
              rise(
                0.48,
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: splashIndigo,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1),
                    ),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ParentSignIn())),
                    child: const Text('I’m a parent'),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              rise(0.55, _GlassButton(onTap: onSignIn)),
              if (error.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(error, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFB4AB), fontWeight: FontWeight.w500)),
              ],
            ]),
          ),
          if (adding)
            Positioned(
              left: 12,
              top: MediaQuery.of(context).padding.top + 8,
              child: IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded, color: Colors.white)),
            ),
        ]);
      },
    );
  }
}

// Frosted glass over the indigo: staff sign in with Google.
class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: Material(
        color: Colors.white.withValues(alpha: 0.08),
        shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.22))),
        child: InkWell(
          onTap: onTap,
          splashColor: Colors.white.withValues(alpha: 0.08),
          child: const SizedBox(
            height: 56,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _GoogleG(size: 20),
              SizedBox(width: 12),
              Flexible(child: Text('Staff sign in or sign up', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w600))),
            ]),
          ),
        ),
      ),
    ),
  );
}

// Google's "G", drawn: on a small white disc so it reads on the dark glass.
class _GoogleG extends StatelessWidget {
  const _GoogleG({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size + 10,
    height: size + 10,
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    alignment: Alignment.center,
    child: CustomPaint(size: Size.square(size * 0.78), painter: _GPainter()),
  );
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.22;
    final r = (size.width - w) / 2;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    Paint p(int color) => Paint()
      ..color = Color(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    double deg(double d) => d * math.pi / 180;
    canvas.drawArc(rect, deg(-40), deg(-100), false, p(0xFFEA4335)); // red, top
    canvas.drawArc(rect, deg(-140), deg(-90), false, p(0xFFFBBC05)); // yellow, left
    canvas.drawArc(rect, deg(130), deg(-85), false, p(0xFF34A853)); // green, bottom
    canvas.drawArc(rect, deg(45), deg(-45), false, p(0xFF4285F4)); // blue, right
    canvas.drawRect(Rect.fromLTRB(c.dx, c.dy - w / 2, c.dx + r + w / 2, c.dy + w / 2), Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(_GPainter o) => false;
}
