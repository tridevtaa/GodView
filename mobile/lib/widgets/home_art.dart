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

// The small chart on each of Home's cards: a ring or a tick (beside the
// words), or a split bar, columns or steps (under them). Decoration for what
// the words already say, so screen readers skip it.
class HomeArt extends StatelessWidget {
  const HomeArt(this.art, {super.key});
  final Art art;

  static bool beside(Art? art) => art is RingArt || art is DoneArt;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: switch (art) {
      RingArt(:final share, :final tone) => CustomPaint(size: const Size.square(48), painter: _Ring(share.clamp(0, 1), toneColor(tone), false)),
      DoneArt() => CustomPaint(size: const Size.square(48), painter: _Ring(1, toneColor(Tone.good), true)),
      SplitArt(:final parts) => _split(parts),
      StepsArt(:final total, :final on) => Row(children: [
        for (var i = 0; i < math.min(12, total); i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: _block(8, i < on ? C.brand : _track)),
        ],
      ]),
      BarsArt(:final values, :final labels, :final on) => _bars(values, labels, on),
      HeatArt(:final values, :final lead) => _heat(values, lead),
    },
  );

  Widget _heat(List<num> values, int lead) {
    final top = values.fold<num>(1, math.max);
    final weeks = ((lead + values.length) / 7).ceil();
    return Column(children: [
      for (var w = 0; w < weeks; w++) ...[
        if (w > 0) const SizedBox(height: 4),
        Row(children: [
          for (var d = 0; d < 7; d++) ...[
            if (d > 0) const SizedBox(width: 4),
            Expanded(
              child: switch (w * 7 + d - lead) {
                final i when i < 0 || i >= values.length => const SizedBox(height: 12),
                final i => _block(12, values[i] <= 0 ? _track : C.brand.withValues(alpha: 0.25 + 0.75 * (values[i] / top))),
              },
            ),
          ],
        ]),
      ],
    ]);
  }

  Widget _block(double height, Color color) => Container(height: height, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)));

  Widget _split(List<(num, Tone)> parts) {
    final some = parts.where((p) => p.$1 > 0).toList();
    if (some.isEmpty) return _block(10, _track);
    final total = some.fold<num>(0, (t, p) => t + p.$1);
    return Row(children: [
      for (final (i, p) in some.indexed) ...[
        if (i > 0) const SizedBox(width: 3),
        // At least a sliver, however small the part
        Expanded(flex: math.max(20, (p.$1 / total * 1000).round()), child: _block(10, toneColor(p.$2))),
      ],
    ]);
  }

  Widget _bars(List<num> values, List<String>? labels, int? on) {
    final top = values.fold<num>(1, math.max);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (i, v) in values.indexed)
        Expanded(
          child: Column(children: [
            Container(
              width: 20,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height: 4 + 38 * (v / top),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), color: v <= 0 ? _track : (i == on ? C.brand : Color.lerp(C.brand, Colors.white, 0.65))),
            ),
            if (labels != null) ...[
              const SizedBox(height: 5),
              Text(labels[i], style: TextStyle(fontSize: 12, fontWeight: i == on ? FontWeight.w700 : FontWeight.w500, color: i == on ? C.brand : C.text3)),
            ],
          ]),
        ),
    ]);
  }
}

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

class _Ring extends CustomPainter {
  _Ring(this.share, this.color, this.tick);
  final double share;
  final Color color;
  final bool tick;

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    final box = (Offset.zero & size).deflate(3);
    canvas.drawArc(box, 0, math.pi * 2, false, line(_track, 6));
    if (share > 0) canvas.drawArc(box, -math.pi / 2, math.pi * 2 * share, false, line(color, 6));
    if (!tick && share > .04 && share < .96) {
      final a = math.pi * (2 * share - .5);
      final end = box.center + Offset(math.cos(a), math.sin(a)) * (box.width / 2);
      canvas.drawCircle(end, 3.6, Paint()..color = Colors.white);
      canvas.drawCircle(end, 2.25, Paint()..color = color);
    }
    if (tick) {
      final s = size.width / 46;
      canvas.drawPath(Path()..moveTo(15.5 * s, 23.5 * s)..lineTo(20.5 * s, 28.5 * s)..lineTo(30.5 * s, 18 * s), line(color, 3.5));
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.share != share || old.color != color || old.tick != tick;
}

// This month's running total against last month's (dashed).
class MonthLine extends StatelessWidget {
  const MonthLine({super.key, required this.now, required this.last});
  final List<num> now, last; // the running total by day

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: const Size(double.infinity, 64), painter: _Months(now, last, C.brand)));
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
