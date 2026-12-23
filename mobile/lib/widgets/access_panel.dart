import 'package:flutter/material.dart';

import '../data/empty_pics.dart';
import '../theme.dart';
import 'common.dart';
import 'logo_splash.dart';

// Sign-in precedes school selection. Keep the neutral palette local.
// pic: 'login' or 'join' (the badge and key), or one of our pictures by name.
// The website's JoinPage.jsx is the same page.
final accessInk = accentFor('onyx').deep;
const _surface = Color(0xFFF5F5F6);
const _weight = TextStyle(fontFamily: 'Montserrat', fontSize: 16, fontWeight: FontWeight.w600);

class AccessPanel extends StatelessWidget {
  const AccessPanel({
    super.key,
    required this.title,
    required this.detail,
    required this.children,
    this.step,
    this.compact = false,
    this.pic,
  });
  final String title, detail;
  final List<Widget> children;
  final int? step;
  final bool compact;
  final String? pic;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom - MediaQuery.paddingOf(context).vertical;
    final short = height < 600;
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: C.border),
    );
    final theme = base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: accessInk,
        onPrimary: Colors.white,
        secondary: accessInk,
        onSurface: C.text,
        surface: C.surface,
        primaryContainer: _surface,
        onPrimaryContainer: C.text,
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        border: edge,
        enabledBorder: edge,
        focusedBorder: edge.copyWith(borderSide: BorderSide(color: accessInk, width: 1.6)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: C.text3),
      ),
      textSelectionTheme: TextSelectionThemeData(cursorColor: accessInk, selectionColor: Colors.black12, selectionHandleColor: accessInk),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accessInk, textStyle: _weight.copyWith(fontSize: 14)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 54),
          backgroundColor: accessInk,
          foregroundColor: Colors.white,
          textStyle: _weight,
          disabledBackgroundColor: const Color(0xFFE9E9EC),
          disabledForegroundColor: const Color(0xFF656568),
        ),
      ),
    );
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: C.surface,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 490),
              child: CustomScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
                      child: Row(
                        children: [
                          const GodviewMark(),
                          const SizedBox(width: 8),
                          const Text('Godview', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, letterSpacing: -.6)),
                          const Spacer(),
                          if (step != null)
                            Semantics(
                              label: 'Staff signup, step $step of 3',
                              child: Row(
                                children: [
                                  for (var i = 1; i <= 3; i++)
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 240),
                                      width: i == step ? 24 : 7,
                                      height: 7,
                                      margin: const EdgeInsets.only(left: 5),
                                      decoration: BoxDecoration(
                                        color: i <= step! ? accessInk : C.border,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(24, short ? 0 : 14, 24, short ? 12 : 38),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (!compact && pic != null && height >= 460) ...[
                            if (pic == 'login' || pic == 'join')
                              SizedBox(
                                height: short ? 68 : 138,
                                child: FittedBox(child: _BadgeArt(login: pic == 'login')),
                              )
                            else
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: short ? 26 : 38),
                                child: Center(child: ScenePic(lookOf(pic!), size: short ? 64 : 104)),
                              ),
                            SizedBox(height: short ? 12 : 26),
                          ],
                          Semantics(
                            header: true,
                            liveRegion: true,
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -1.1),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              detail,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15, height: 1.48, color: C.text3),
                            ),
                          ),
                          ...children,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AccessButton extends StatelessWidget {
  const AccessButton(this.label, {super.key, required this.onPressed, required this.busy});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.text3))
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: Text(label, textAlign: TextAlign.center)),
              const SizedBox(width: 10),
              const Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
  );
}

class StaffBadge extends StatelessWidget {
  const StaffBadge({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [const Color(0xFF424347), accessInk]),
      borderRadius: BorderRadius.circular(21),
      boxShadow: const [BoxShadow(color: Color(0x34000000), offset: Offset(0, 12), blurRadius: 22, spreadRadius: -8)],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: CustomPaint(painter: const _Rings(), child: child),
    ),
  );
}

class _Rings extends CustomPainter {
  const _Rings();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x24FFFFFF)
      ..strokeWidth = .8;
    for (var i = 0; i < 18; i++) {
      canvas.drawCircle(Offset(size.width * .99 + i * .9, size.height * .96), size.height * .28 + i * 5, paint);
    }
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => false;
}

// A miniature version of the badge that fills in on the profile step.
class _BadgeArt extends StatelessWidget {
  const _BadgeArt({required this.login});
  final bool login;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: SizedBox(
        width: 200,
        height: 138,
        child: Stack(
          children: [
            Positioned(
              left: 16,
              top: 13,
              child: Transform.rotate(
                angle: -.13,
                child: StaffBadge(
                  child: SizedBox(
                    width: 148,
                    height: 99,
                    child: Stack(
                      children: [
                        Align(
                          alignment: const Alignment(0, -.8),
                          child: Container(
                            width: 30,
                            height: 5,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                        if (login) ...[
                          const Positioned(left: 18, top: 38, child: Icon(Icons.lock_rounded, color: Colors.white, size: 32)),
                          const Positioned(
                            left: 57,
                            top: 41,
                            child: Text('••••••', style: TextStyle(color: Colors.white, letterSpacing: 2, fontSize: 18, height: 1.5)),
                          ),
                        ] else ...[
                          const Positioned(left: 18, top: 34, child: Icon(Icons.account_circle_rounded, color: Colors.white, size: 43)),
                          for (var i = 0; i < 2; i++)
                            Positioned(
                              left: 68,
                              top: 46 + i * 14,
                              child: Container(
                                width: i == 0 ? 46 : 29,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i == 0 ? Colors.white : Colors.white54,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: -1,
              bottom: 0,
              child: Transform.rotate(angle: .17, child: Image.asset('assets/icons/key.webp', width: 94, height: 94)),
            ),
          ],
        ),
      ),
    ),
  );
}
