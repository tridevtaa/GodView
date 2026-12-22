import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'home_extras.dart';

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

// The day's periods, in a row to swipe through.
class PeriodsCard extends StatelessWidget {
  const PeriodsCard({super.key, required this.title, required this.periods, this.onMore});
  final String title;
  final List<Period>? periods;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final list = periods;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    return HomeCard(
      pic: 'timetable',
      title: title,
      action: 'Timetable',
      onTap: onMore,
      child: SizedBox(
        height: 92,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final p = list[i];
            final c = subjectColor(p.subject);
            return Container(
              width: 104,
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, 0.86)!, Color.lerp(c, Colors.white, 0.95)!]),
                border: Border.all(color: Color.lerp(c, Colors.white, 0.78)!),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)),
                  child: Text('P${p.no}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
                const Spacer(),
                Text(p.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: C.text)),
                const SizedBox(height: 1),
                Text(p.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.text3, fontWeight: FontWeight.w500)),
              ]),
            );
          },
        ),
      ),
    );
  }
}

class ScoreRow {
  const ScoreRow(this.label, this.share);
  final String label;
  final double share; // 0 to 1
}

// The latest exam: the average in a ring, then a bar for each class or
// subject.
class ResultsCard extends StatelessWidget {
  const ResultsCard({super.key, required this.exam, required this.average, required this.sub, required this.rows, this.onMore});
  final String exam, sub;
  final double average;
  final List<ScoreRow> rows;
  final VoidCallback? onMore;

  static Color tone(double share) => share >= 0.75 ? C.success : (share >= 0.5 ? C.warning : C.danger);

  @override
  Widget build(BuildContext context) => HomeCard(
    pic: 'results',
    title: 'Latest results',
    action: 'Results',
    onTap: onMore,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        MiniRing(average, size: 58, color: tone(average)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(exam, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 13, color: C.text3)),
          ]),
        ),
      ]),
      const SizedBox(height: 14),
      for (final r in rows.take(4))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            SizedBox(width: 92, child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: r.share.clamp(0, 1)),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: C.surface2, color: tone(r.share)),
                ),
              ),
            ),
            SizedBox(width: 46, child: Text('${(r.share * 100).round()}%', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2))),
          ]),
        ),
    ]),
  );
}

class DayAmount {
  const DayAmount(this.day, this.amount);
  final DateTime day;
  final num amount;
}

// Fees collected over the last seven days, a bar a day; today's in the
// school's colour.
class WeekBarsCard extends StatelessWidget {
  const WeekBarsCard({super.key, required this.days, required this.format, this.onMore});
  final List<DayAmount>? days; // oldest first, today last
  final String Function(num) format;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final list = days;
    if (list == null) return const SizedBox.shrink();
    final total = list.fold<num>(0, (t, d) => t + d.amount);
    final top = list.fold<num>(0, (t, d) => d.amount > t ? d.amount : t);
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return HomeCard(
      icon: Icons.currency_rupee_rounded,
      title: 'Fees this week',
      action: 'Fees',
      onTap: onMore,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: format(total), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: C.text)),
          const TextSpan(text: '  in the last 7 days', style: TextStyle(fontSize: 13, color: C.text3)),
        ])),
        const SizedBox(height: 14),
        SizedBox(
          height: 96,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (i, d) in list.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: top == 0 ? 0 : d.amount / top),
                    duration: Duration(milliseconds: 600 + 60 * i),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => Container(
                      height: 4 + 66 * v,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: i == list.length - 1
                            ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(C.brand, Colors.white, 0.15)!, C.brand])
                            : null,
                        color: i == list.length - 1 ? null : (d.amount > 0 ? Color.lerp(C.brand, Colors.white, 0.7) : C.surface2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    letters[d.day.weekday - 1],
                    style: TextStyle(fontSize: 12, fontWeight: i == list.length - 1 ? FontWeight.w800 : FontWeight.w600, color: i == list.length - 1 ? C.brand : C.text3),
                  ),
                ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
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

// Attendance at a glance: a half-moon gauge with the share present, the
// marks that need a look (late, leave, absent), then a pill for each class
// (not marked first, then lowest) or, for a child, a square for each day.
class AttendanceCard extends StatelessWidget {
  const AttendanceCard({
    super.key,
    required this.title,
    required this.marks,
    required this.headline,
    this.note = 'Everyone marked',
    this.waitingNote = 'Waiting for the first class',
    this.classes = const [],
    this.days,
    this.onMore,
  });
  final String title, headline;
  final String note; // under the headline once all are marked
  final String waitingNote; // under it while nothing is marked
  final Marks? marks; // null: still loading
  final List<MarkRow> classes; // every class, for the pills
  final List<String>? days; // a child's days in order: present, late, absent, leave
  final VoidCallback? onMore;

  static Color soft(Color tone) => tone == C.success ? C.successSoft : (tone == C.warning ? C.warningSoft : C.dangerSoft);

  @override
  Widget build(BuildContext context) {
    final m = marks;
    if (m == null || (m.marked == 0 && m.unmarked == 0)) return const SizedBox.shrink();
    final waiting = m.marked == 0;
    final tone = ResultsCard.tone(m.share);
    final parts = [
      ('late', m.late, 'late'),
      ('leave', m.leave, 'on leave'),
      ('absent', m.absent, 'absent'),
    ].where((p) => p.$2 > 0).toList();
    return HomeCard(
      pic: 'attendance',
      title: title,
      action: 'Attendance',
      onTap: onMore,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 2),
        Row(children: [
          _Gauge(
            share: waiting ? null : m.share,
            color: tone,
            center: waiting ? '0%' : '${(m.share * 100).round()}%',
            caption: waiting ? 'marked' : 'present',
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(headline, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.2)),
              const SizedBox(height: 6),
              if (waiting || m.unmarked > 0)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 2), child: _LiveDot()),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      waiting ? waitingNote : '${m.unmarked} not marked yet',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.warning),
                    ),
                  ),
                ])
              else
                Text(note, style: const TextStyle(fontSize: 13, color: C.text3)),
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
        if (classes.length > 1) ...[const SizedBox(height: 16), _ClassPills(classes)],
      ]),
    );
  }
}

// The share present on a half-moon: a gradient arc with a knob at its end.
// While nothing is marked a soft light sweeps the empty track.
class _Gauge extends StatefulWidget {
  const _Gauge({required this.share, required this.color, required this.center, required this.caption});
  final double? share; // null: nothing marked yet
  final Color color;
  final String center, caption;

  @override
  State<_Gauge> createState() => _GaugeState();
}

class _GaugeState extends State<_Gauge> with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  void _sync() {
    if (widget.share == null && !_preview) {
      if (!_scan.isAnimating) _scan.repeat();
    } else {
      _scan.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Gauge old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const w = 128.0, stroke = 12.0;
    final label = Align(
      alignment: Alignment.bottomCenter,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
          child: Text(widget.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1, color: C.text)),
        ),
        const SizedBox(height: 3),
        Text(widget.caption, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: C.text3, height: 1)),
      ]),
    );
    final share = widget.share;
    return SizedBox(
      width: w,
      height: w / 2 + stroke / 2 + 2,
      child: share == null
          ? AnimatedBuilder(
              animation: _scan,
              builder: (_, child) => CustomPaint(painter: _GaugePainter(0, widget.color, stroke, scan: _preview ? 0.5 : _scan.value), child: child),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: label),
            )
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share.clamp(0, 1)),
              duration: _preview ? Duration.zero : const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => CustomPaint(painter: _GaugePainter(v, widget.color, stroke), child: child),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: label),
            ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.v, this.color, this.stroke, {this.scan});
  final double v, stroke;
  final Color color;
  final double? scan; // 0..1 while waiting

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
    final s = scan;
    if (s != null) {
      // A short glow going back and forth along the track
      final p = (math.sin(s * math.pi * 2 - math.pi / 2) + 1) / 2;
      const seg = math.pi * 0.26;
      final start = math.pi + p * (math.pi - seg);
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: start,
          endAngle: start + seg,
          colors: [C.brand.withValues(alpha: 0), C.brand.withValues(alpha: 0.35), C.brand.withValues(alpha: 0)],
        ).createShader(box);
      canvas.drawArc(box, start, seg, false, glow);
      return;
    }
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
  bool shouldRepaint(_GaugePainter old) => old.v != v || old.color != color || old.scan != scan;
}

// A breathing amber dot: still waiting on someone.
class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (!_preview) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 14,
    height: 14,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Stack(alignment: Alignment.center, children: [
        Container(
          width: 6 + 8 * _c.value,
          height: 6 + 8 * _c.value,
          decoration: BoxDecoration(shape: BoxShape.circle, color: C.feeDue.withValues(alpha: 0.45 * (1 - _c.value))),
        ),
        Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: C.feeDue)),
      ]),
    ),
  );
}

// A pill for each class: not marked first (hollow), then the lowest share
// present, tinted by how it's doing.
class _ClassPills extends StatelessWidget {
  const _ClassPills(this.classes);
  final List<MarkRow> classes;

  @override
  Widget build(BuildContext context) {
    final list = [...classes]
      ..sort((a, b) {
        final am = a.marks.marked == 0, bm = b.marks.marked == 0;
        if (am != bm) return am ? -1 : 1;
        return a.marks.share.compareTo(b.marks.share);
      });
    final done = classes.where((c) => c.marks.complete).length;
    const most = 12;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Text('Classes', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2)),
        const Spacer(),
        Text('$done of ${classes.length} complete', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text3)),
      ]),
      const SizedBox(height: 6),
      // How many classes are in, as a thin bar
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: classes.isEmpty ? 0 : done / classes.length),
          duration: _preview ? Duration.zero : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 4, backgroundColor: const Color(0xFFEEF0F6), color: C.brand),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final r in list.take(most)) _pill(r),
        if (list.length > most)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(10)),
            child: Text('+${list.length - most}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.text3)),
          ),
      ]),
    ]);
  }

  Widget _pill(MarkRow r) {
    final m = r.marks;
    final on = m.marked > 0;
    final tone = m.complete ? ResultsCard.tone(m.share) : C.warning;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
      decoration: BoxDecoration(
        color: on ? AttendanceCard.soft(tone) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: on ? Colors.transparent : C.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? tone : null,
            border: on ? null : Border.all(color: C.text3, width: 1.4),
          ),
        ),
        const SizedBox(width: 6),
        Text(r.label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? C.text : C.text2)),
        if (on) ...[
          const SizedBox(width: 5),
          Text(m.complete ? '${(m.share * 100).round()}%' : '${m.marked}/${m.marked + m.unmarked} marked', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: tone)),
        ],
      ]),
    );
  }
}
