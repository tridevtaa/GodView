import 'dart:math' as math;

import 'package:flutter/material.dart';

// While something loads: the Godview logo as a fidget spinner. The eye stays
// still and the triangle gets a flick, blurs round it, glides back into
// place, and the eye blinks. The same as on the web (frontend/src/components/Loader.jsx).
const spinLoop = Duration(milliseconds: 2900);

class Loader extends StatefulWidget {
  const Loader({super.key, this.size = 56});
  final double size;

  @override
  State<Loader> createState() => _LoaderState();
}

class _LoaderState extends State<Loader> with SingleTickerProviderStateMixin {
  late final spin = AnimationController(vsync: this, duration: spinLoop);
  // Nothing for a moment, so a short wait doesn't flash
  late final shown = CurvedAnimation(parent: spin, curve: const Interval(0.04, 0.12));
  bool seen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      spin.stop();
      seen = true;
    } else if (!spin.isAnimating) {
      spin.forward(from: 0).whenComplete(() {
        if (!mounted) return;
        seen = true;
        spin.repeat();
      });
    }
  }

  @override
  void dispose() {
    shown.dispose();
    spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: spin,
        builder: (_, _) => Opacity(
          opacity: seen ? 1 : shown.value,
          // Room for the corners all the way round
          child: SizedBox.square(
            dimension: widget.size * 1.16,
            child: Align(alignment: Alignment.topLeft, child: Transform.translate(offset: Offset(widget.size * 0.08, widget.size * 0.0067), child: CustomPaint(size: Size(widget.size, widget.size * 0.86), painter: SpinPainter(spin.value % 1)))),
          ),
        ),
      ),
    ),
  );
}

class SpinPainter extends CustomPainter {
  const SpinPainter(this.t, {this.lit = false});
  final double t; // 0..1 through the loop; 0 is the logo
  final bool lit; // lighter at the top, as on the splash

  static const _middle = Offset(50, 57.33), _eye = Offset(50, 56);
  static const _rings = [(26.0, Color(0xFF070F99)), (14.0, Colors.white), (9.0, Color(0xFF74BFF2)), (4.5, Color(0xFF150B14))];

  // How far round (in turns): drawn back a little, then three turns, slowing down
  static double _turned(double t) {
    const back = 0.035;
    final pull = (t / 0.116).clamp(0.0, 1.0), u = ((t - 0.116) / 0.712).clamp(0.0, 1.0);
    return -back * pull * pull * (3 - 2 * pull) + (3 + back) * u * u * (10 - 20 * u + 15 * u * u - 4 * u * u * u);
  }

  void _triangle(Canvas canvas, double turn, double alpha) {
    final fill = Paint()..color = const Color(0xFF74BFF2).withValues(alpha: alpha);
    // The paint's own alpha fades the shader too
    if (lit) fill.shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA2D7F8), Color(0xFF5AAEEA)]).createShader(const Rect.fromLTWH(0, 0, 100, 86));
    canvas
      ..save()
      ..translate(_middle.dx, _middle.dy)
      ..rotate(turn * 2 * math.pi)
      ..translate(-_middle.dx, -_middle.dy)
      ..drawPath(Path()..addPolygon(const [Offset(50, 0), Offset(100, 86), Offset(0, 86)], true), fill)
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100);
    // The blur: where it was over the last moments
    final now = _turned(t);
    for (var k = 36; k > 0; k--) {
      final was = _turned(math.max(0, t - k * 0.00116));
      if ((now - was).abs() > 0.002) _triangle(canvas, was, 0.08 * (1 - k / 40));
    }
    _triangle(canvas, now, 1);
    // The blink, once it has stopped: what's inside the blue closes to a line
    final shut = 1 - 0.94 * math.sin(math.pi * ((t - 0.83) / 0.1).clamp(0.0, 1.0));
    for (final (i, (r, color)) in _rings.indexed) {
      canvas.drawOval(Rect.fromCenter(center: _eye, width: r * 2, height: r * 2 * (i > 0 ? shut : 1)), Paint()..color = color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SpinPainter old) => old.t != t;
}
