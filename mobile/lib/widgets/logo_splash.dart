import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'loader.dart';

// The opening screen: the Godview eye drawn in, then alive while the app
// checks who's signed in. The colours and shapes follow the app icon
// (../frontend/public/icon-512.png), measured on its 512 grid. The native
// launch screens (LaunchScreen.storyboard, launch_background.xml) are the
// same indigo, so the hand-over is seamless.

const splashIndigo = Color(0xFF1D2366);
const introLength = Duration(milliseconds: 1500);

// The splash: the logo drawn in at the centre, then spinning (loader.dart)
// while access is checked.
class LogoSplash extends StatelessWidget {
  const LogoSplash({super.key, this.text, this.intro = true});
  final String? text; // under the logo once it's drawn
  final bool intro; // false: start already drawn (a second loading screen)

  @override
  Widget build(BuildContext context) => LogoStage(intro: intro, text: text);
}

// The indigo stage with the living eye. With [content] (the welcome screen),
// the eye rises from the centre, where the splash left it, and [content]
// comes in below it.
class LogoStage extends StatefulWidget {
  const LogoStage({super.key, this.text, this.intro = true, this.content});
  final String? text;
  final bool intro;
  final Widget Function(BuildContext context, double Function(double from, double to) shown, double logoBottom)? content;

  @override
  State<LogoStage> createState() => _LogoStageState();
}

class _LogoStageState extends State<LogoStage> with TickerProviderStateMixin {
  late final intro = AnimationController(vsync: this, duration: introLength, value: widget.intro ? 0 : 1);
  late final idle = AnimationController(vsync: this, duration: spins ? spinLoop : const Duration(milliseconds: 4200));
  bool get spins => widget.content == null;
  bool handed = false; // the drawn logo has given way to the spinning one
  late final lift = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    if (widget.intro) {
      intro.forward().whenComplete(_live);
    } else {
      _live();
    }
    if (widget.content != null) lift.forward();
  }

  void _live() {
    if (!mounted) return;
    if (!spins) {
      idle.repeat();
      return;
    }
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    idle.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      handed = true;
      idle.repeat();
    });
  }

  @override
  void dispose() {
    intro.dispose();
    idle.dispose();
    lift.dispose();
    super.dispose();
  }

  // A part of the intro, eased: [from] to [to] are fractions of it.
  double _part(double from, double to, [Curve curve = Curves.easeOutCubic]) => curve.transform(((intro.value - from) / (to - from)).clamp(0.0, 1.0));
  double _lifted(double from, double to, [Curve curve = Curves.easeOutCubic]) => curve.transform(((lift.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: splashIndigo),
      child: Scaffold(
        backgroundColor: splashIndigo,
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: Listenable.merge([intro, idle, lift]),
            builder: (context, _) {
              final i = idle.value;
              final up = _lifted(0, 0.75, Curves.easeInOutCubic);
              final h = box.maxHeight;
              // From the centre and 210 wide (the splash) to the upper third.
              final size = 210 - 70 * up;
              final cy = h / 2 + (h * 0.31 - h / 2) * up;
              final glow = _part(0.35, 1, Curves.easeOut) * (0.85 + 0.15 * math.sin(i * 2 * math.pi));
              final text = widget.text == null ? 0.0 : _part(0.8, 1, Curves.easeOut);
              final ring = widget.content == null ? 0.0 : _lifted(0.4, 1, Curves.easeOut);
              return Stack(
                fit: StackFit.expand,
                children: [
                  // A soft light behind the eye, breathing slowly.
                  Opacity(
                    opacity: glow,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(center: Alignment(0, cy / h * 2 - 1), radius: 0.75, colors: const [Color(0xFF4A57B8), Color(0xFF2B3285), splashIndigo], stops: const [0, 0.45, 1]),
                      ),
                    ),
                  ),
                  // The welcome screen: a second light rising from below.
                  if (ring > 0)
                    Opacity(
                      opacity: ring,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(center: Alignment(0, 1.25), radius: 1.1, colors: [Color(0x553F7FE0), Color(0x00000000)]),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: cy - size,
                    height: size * 2,
                    child: Center(
                      child: CustomPaint(
                        size: Size.square(size * 2),
                        // With a child, CustomPaint takes the width it's given; keep it square.
                        painter: _OrbitPainter(shown: ring, turn: i),
                        child: Center(
                          child: Stack(alignment: Alignment.center, children: [
                            if (spins && (handed || i > 0)) CustomPaint(size: Size(size, size * 0.86), painter: SpinPainter(i, lit: true)),
                            if (!spins || (!handed && i < 0.06))
                              Opacity(
                                opacity: spins ? 1 - i / 0.06 : 1,
                                child: CustomPaint(
                                  size: Size.square(size),
                                  painter: _EyePainter(trace: _part(0, 0.38, Curves.easeInOutCubic), fill: _part(0.22, 0.5), open: _part(0.42, 0.7, Curves.easeOutBack), look: spins ? 0 : _look(i), blink: spins ? 0 : _blink(i)),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  if (text > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: MediaQuery.of(context).padding.bottom + 72,
                      child: Opacity(
                        opacity: text,
                        child: Text(
                          widget.text!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0.2),
                        ),
                      ),
                    ),
                  if (widget.content != null) widget.content!(context, _lifted, cy + size * 0.72),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // Where the eye looks through one idle loop: ahead, left, right, ahead.
  static double _look(double t) {
    double ease(double a, double b) => Curves.easeInOut.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
    return -ease(0.12, 0.22) + 2 * ease(0.4, 0.52) - ease(0.66, 0.76);
  }

  // One quick blink near the end of each loop.
  static double _blink(double t) {
    const a = 0.86, b = 0.93;
    if (t < a || t > b) return 0;
    return math.sin((t - a) / (b - a) * math.pi);
  }
}

// A faint orbit around the eye with one light moving along it.
class _OrbitPainter extends CustomPainter {
  _OrbitPainter({required this.shown, required this.turn});
  final double shown; // 0..1
  final double turn; // 0..1 round the orbit

  @override
  void paint(Canvas canvas, Size size) {
    if (shown <= 0) return;
    final c = size.center(Offset.zero);
    final r = size.height * 0.36;
    final rect = Rect.fromCenter(center: c, width: r * 2, height: r * 2);
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.10 * shown),
    );
    final a = turn * 2 * math.pi - math.pi / 2;
    final dot = c + Offset(math.cos(a) * r, math.sin(a) * r);
    canvas.drawCircle(
      dot,
      7,
      Paint()
        ..color = const Color(0xFF9FD3FF).withValues(alpha: 0.18 * shown)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(dot, 2.6, Paint()..color = const Color(0xFFCFE9FF).withValues(alpha: 0.95 * shown));
  }

  @override
  bool shouldRepaint(_OrbitPainter o) => o.shown != shown || o.turn != turn;
}

class _EyePainter extends CustomPainter {
  _EyePainter({required this.trace, required this.fill, required this.open, required this.look, required this.blink});
  final double trace; // the triangle's edge, drawn 0..1
  final double fill; // its colour fading in
  final double open; // the eye opening (may overshoot a little)
  final double look; // -1 left .. 1 right
  final double blink; // 0 open .. 1 shut

  // On the icon's 512 grid; the triangle sits from 95 to 370 high.
  static const _apex = Offset(256, 95), _left = Offset(97, 370), _right = Offset(415, 370);
  static const _eye = Offset(256, 276);

  @override
  void paint(Canvas canvas, Size size) {
    // Fit the triangle's box (97..415 by 95..370) to the canvas, centred.
    const box = Rect.fromLTRB(97, 95, 415, 370);
    final k = size.width / box.width;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(k)
      ..translate(-box.center.dx, -box.center.dy);

    final tri = Path()
      ..moveTo(_apex.dx, _apex.dy)
      ..lineTo(_right.dx, _right.dy)
      ..lineTo(_left.dx, _left.dy)
      ..close();

    if (fill > 0) {
      canvas.drawPath(
        tri,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFA2D7F8).withValues(alpha: fill),
              const Color(0xFF5AAEEA).withValues(alpha: fill),
            ],
          ).createShader(box),
      );
    }
    if (trace > 0) {
      final edge = Paint()
        ..color = const Color(0xFFC4E8FD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 + 3 * (1 - fill)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final PathMetric m = tri.computeMetrics().first;
      canvas.drawPath(m.extractPath(0, m.length * trace), edge);
    }

    if (open <= 0) return;
    final shut = 1 - 0.94 * blink;
    canvas
      ..save()
      ..translate(_eye.dx, _eye.dy)
      ..scale(open, open * shut)
      ..translate(-_eye.dx, -_eye.dy);
    canvas.drawCircle(_eye, 83, Paint()..color = const Color(0xFF070F99));
    canvas.drawCircle(_eye, 45, Paint()..color = Colors.white);
    final iris = _eye + Offset(look * 11, 0);
    canvas.drawCircle(iris, 28.5, Paint()..shader = const RadialGradient(colors: [Color(0xFF7CC6F6), Color(0xFF64ACE3)]).createShader(Rect.fromCircle(center: iris, radius: 28.5)));
    canvas.drawCircle(iris, 14, Paint()..color = const Color(0xFF150B14));
    canvas.drawCircle(iris + const Offset(-8, -10), 4.5, Paint()..color = const Color(0xFFF1F9FE));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EyePainter o) => o.trace != trace || o.fill != fill || o.open != open || o.look != look || o.blink != blink;
}

// The same mark as the splash, at rest for sign-in screens.
class GodviewMark extends StatelessWidget {
  const GodviewMark({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(28, 25),
    painter: _EyePainter(trace: 0, fill: 1, open: 1, look: 0, blink: 0),
  );
}
