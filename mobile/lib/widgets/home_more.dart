import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/home_facts.dart';
import 'home_art.dart';
import 'fact_card.dart';
import '../theme.dart';

// More of Home's cards: the day's periods, the latest results and the
// week's fee collection. Each hides itself when it has nothing to show.

// A subject's colour, the same every time it shows.
Color subjectColor(String subject) {
  const palette = [Color(0xFF4C5AF0), Color(0xFFE8833A), Color(0xFF14A38B), Color(0xFFD6457A), Color(0xFF8B5CF6), Color(0xFF0EA5E9), Color(0xFFCA8A04)];
  final k = subject.trim().toLowerCase();
  var h = 0;
  for (final c in k.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return palette[h % palette.length];
}

class Period {
  const Period(this.no, this.subject, this.sub);
  final int no;
  final String subject, sub; // sub: the class, or who teaches it
}

class DayAmount {
  const DayAmount(this.day, this.amount);
  final DateTime day;
  final num amount;
}

// ------------------------------------------------------------ attendance ---

// Counts of each mark: today's for a school or a class, a month's for a
// child.
class Marks {
  const Marks({this.present = 0, this.late = 0, this.absent = 0, this.leave = 0, this.unmarked = 0});
  final int present, late, absent, leave, unmarked;
  int get marked => present + late + absent + leave;
  bool get complete => marked > 0 && unmarked == 0;
  int get here => present + late;
  double get share => marked == 0 ? 0 : here / marked;
  Marks operator +(Marks o) => Marks(present: present + o.present, late: late + o.late, absent: absent + o.absent, leave: leave + o.leave, unmarked: unmarked + o.unmarked);
}

// One class (or one day) under the totals.
class MarkRow {
  const MarkRow(this.label, this.marks);
  final String label;
  final Marks marks;
}

const _markColors = {'present': C.feePaid, 'late': C.feeDue, 'leave': Color(0xFFB9BCD0), 'absent': C.feeOverdue};

const _preview = bool.fromEnvironment('PREVIEW');

// Attendance at a glance: a half-moon gauge with the share present, how many
// classes are in and the marks that need a look (late, leave, absent); for a
// child, a square for each day too. Two lines while nothing is marked: the
// classes themselves are on the Attendance page.
class AttendanceCard extends StatelessWidget {
  const AttendanceCard({
    super.key,
    required this.marks,
    required this.headline,
    this.note = 'Everyone marked',
    this.waitingNote = 'Waiting for the first class',
    this.classes = const [],
    this.days,
    this.onMore,
  });
  final String headline;
  final String note; // under the headline once all are marked
  final String waitingNote; // under it while nothing is marked
  final Marks? marks; // null: still loading
  final List<MarkRow> classes; // every class, to count the ones marked
  final List<String>? days; // a child's days in order: present, late, absent, leave
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final m = marks;
    if (m == null || (m.marked == 0 && m.unmarked == 0)) return FactCard(m == null ? null : const Fact.none('No attendance marked yet', [], SplitArt([])), onTap: onMore);
    final waiting = m.marked == 0;
    final tone = m.share >= 0.75 ? C.success : (m.share >= 0.5 ? C.warning : C.danger);
    final done = classes.where((c) => c.marks.complete).length;
    final left = m.unmarked > 0;
    final sub = classes.length > 1
        ? (done == classes.length ? 'All $done classes marked' : '$done of ${classes.length} classes marked')
        : waiting
        ? waitingNote
        : (left ? '${m.unmarked} not marked yet' : note);
    final parts = [
      ('late', m.late, 'late'),
      ('leave', m.leave, 'on leave'),
      ('absent', m.absent, 'absent'),
    ].where((p) => p.$2 > 0).toList();
    return HomeTile(
      onTap: onMore,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (!waiting) ...[
            _Gauge(share: m.share, color: tone, center: '${(m.share * 100).round()}%', caption: 'present'),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(headline, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.2)),
              const SizedBox(height: 4),
              Text(sub, style: TextStyle(fontSize: 13, fontWeight: left && !waiting ? FontWeight.w600 : FontWeight.w400, color: left && !waiting ? C.warning : C.text3)),
              if (parts.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 12, runSpacing: 4, children: [
                  for (final p in parts)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7, decoration: BoxDecoration(color: _markColors[p.$1], shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text('${p.$2} ${p.$3}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text2)),
                    ]),
                ]),
              ],
            ]),
          ),
        ]),
        // How far along the register is
        if (left) ...[const SizedBox(height: 14), ShareBar(classes.length > 1 ? done / classes.length : m.marked / (m.marked + m.unmarked), tone: Tone.mid)],
        if (days != null && days!.isNotEmpty) ...[
          const SizedBox(height: 16),
          // A square for each marked day this month, 16 to a row.
          LayoutBuilder(builder: (context, box) {
            const gap = 5.0;
            final size = (box.maxWidth - gap * 15) / 16;
            return Wrap(spacing: gap, runSpacing: gap, children: [
              for (final d in days!)
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(color: _markColors[d] ?? C.border, borderRadius: BorderRadius.circular(size * 0.28)),
                ),
            ]);
          }),
        ],
      ]),
    );
  }
}

// The share present on a half-moon: a gradient arc with a knob at its end.
class _Gauge extends StatelessWidget {
  const _Gauge({required this.share, required this.color, required this.center, required this.caption});
  final double share;
  final Color color;
  final String center, caption;

  @override
  Widget build(BuildContext context) {
    const w = 128.0, stroke = 12.0;
    return SizedBox(
      width: w,
      height: w / 2 + stroke / 2 + 2,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: share.clamp(0, 1)),
        duration: _preview ? Duration.zero : const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => CustomPaint(painter: _GaugePainter(v, color, stroke), child: child),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FittedBox(
                child: Text(center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1, color: C.text)),
              ),
              const SizedBox(height: 3),
              Text(caption, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: C.text3, height: 1)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.v, this.color, this.stroke);
  final double v, stroke;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - stroke / 2;
    final c = Offset(size.width / 2, size.width / 2);
    final box = Rect.fromCircle(center: c, radius: r);
    Paint line(Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = col;
    canvas.drawArc(box, math.pi, math.pi, false, line(const Color(0xFFEEF0F6)));
    if (v <= 0) return;
    final sweep = math.pi * v;
    final fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: math.pi,
        endAngle: math.pi * 2,
        colors: [Color.lerp(color, Colors.white, 0.45)!, color],
      ).createShader(box);
    canvas.drawArc(box, math.pi, sweep, false, fill);
    // The knob at the arc's end
    final a = math.pi + sweep;
    final k = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(k, stroke * 0.72, Paint()..color = color.withValues(alpha: 0.25)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawCircle(k, stroke * 0.62, Paint()..color = Colors.white);
    canvas.drawCircle(k, stroke * 0.32, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.v != v || old.color != color;
}
