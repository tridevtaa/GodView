import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/home_facts.dart';
import '../theme.dart';

Color toneColor(Tone t) => switch (t) {
  Tone.brand => C.brand,
  Tone.soft => Color.lerp(C.brand, Colors.white, 0.6)!,
  Tone.good => const Color(0xFF22A06B),
  Tone.mid => const Color(0xFFF0A42B),
  Tone.low => const Color(0xFFE2574C),
};

const _track = C.surface2;

// The bar under a line: how much of the whole it is.
class ShareBar extends StatelessWidget {
  const ShareBar(this.share, {super.key, this.tone = Tone.brand});
  final double share;
  final Tone tone;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(value: share.clamp(0, 1), minHeight: 5, backgroundColor: _track, color: toneColor(tone)),
  );
}

// This month's running total against last month's (dashed).
class MonthLine extends StatelessWidget {
  const MonthLine({super.key, required this.now, required this.last, required this.color});
  final Color color;
  final List<num> now, last; // the running total by day

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: const Size(double.infinity, 64), painter: _Months(now, last, color)));
}

class _Months extends CustomPainter {
  _Months(this.now, this.last, this.color);
  final List<num> now, last;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final top = [...now, ...last].fold<num>(1, math.max);
    final days = math.max(31, last.length);
    Offset at(int i, num v) => Offset(3 + (size.width - 6) * i / (days - 1), size.height - 4 - (size.height - 10) * (v / top));
    final grey = Paint()
      ..color = C.text3.withValues(alpha: 0.5)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < last.length; i += 2) {
      canvas.drawLine(at(i - 1, last[i - 1]), at(i, last[i]), grey);
    }
    if (now.isEmpty) return;
    final path = Path()..moveTo(at(0, now[0]).dx, at(0, now[0]).dy);
    for (var i = 1; i < now.length; i++) {
      path.lineTo(at(i, now[i]).dx, at(i, now[i]).dy);
    }
    final end = at(now.length - 1, now.last);
    canvas.drawPath(
      Path.from(path)..lineTo(end.dx, size.height)..lineTo(3, size.height)..close(),
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: 0.2), color.withValues(alpha: 0)]).createShader(Offset.zero & size),
    );
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round..color = color);
    canvas.drawCircle(end, 4.5, Paint()..color = Colors.white);
    canvas.drawCircle(end, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Months old) => old.now != now || old.last != last || old.color != color;
}
