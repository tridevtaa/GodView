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

// Attendance at a glance: the share present in a ring, one bar split by
// mark, and either the classes to look at or the child's days.
class AttendanceCard extends StatelessWidget {
  const AttendanceCard({super.key, required this.title, required this.marks, required this.headline, this.note = 'Everyone marked', this.rows = const [], this.days, this.onMore});
  final String title, headline;
  final String note; // under the headline once all are marked
  final Marks? marks; // null: still loading
  final List<MarkRow> rows; // classes, lowest first
  final List<String>? days; // a child's days in order: present, late, absent, leave
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final m = marks;
    if (m == null || (m.marked == 0 && m.unmarked == 0)) return const SizedBox.shrink();
    final waiting = m.marked == 0;
    final parts = [
      ('present', m.present, 'present'),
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
        Row(children: [
          waiting
              ? Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: C.surface2),
                  child: const Icon(Icons.schedule_rounded, color: C.text3, size: 26),
                )
              : MiniRing(m.share, size: 58, color: ResultsCard.tone(m.share)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
              const SizedBox(height: 2),
              Text(
                waiting ? 'Not marked yet' : (m.unmarked > 0 ? '${m.unmarked} not marked yet' : note),
                style: const TextStyle(fontSize: 13, color: C.text3),
              ),
            ]),
          ),
        ]),
        if (!waiting) ...[
          const SizedBox(height: 14),
          // One bar, split by mark; not marked shows as the empty track.
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(children: [
                for (final p in parts) Expanded(flex: p.$2, child: Container(color: _markColors[p.$1])),
                if (m.unmarked > 0) Expanded(flex: m.unmarked, child: Container(color: C.surface2)),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 4, children: [
            for (final p in parts)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: _markColors[p.$1], shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Text('${p.$2} ${p.$3}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text2)),
              ]),
          ]),
        ],
        if (days != null && days!.isNotEmpty) ...[
          const SizedBox(height: 14),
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
        for (final r in rows.take(4))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              SizedBox(width: 92, child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
              Expanded(
                child: r.marks.marked == 0
                    ? const Text('Not marked', style: TextStyle(fontSize: 12.5, color: C.text3))
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: r.marks.share),
                        duration: const Duration(milliseconds: 800),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: C.surface2, color: ResultsCard.tone(r.marks.share)),
                        ),
                      ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  r.marks.marked == 0 ? '' : '${r.marks.here}/${r.marks.marked}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
