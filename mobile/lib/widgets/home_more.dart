import 'package:flutter/material.dart';

import '../data/home_facts.dart';
import 'card_shapes.dart';
import 'fact_card.dart';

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

// Attendance at a glance: the share present, how many classes are in, and a
// bar by mark; for a child, a square for each day instead. Just the words
// while nothing is marked: the classes are on the Attendance page.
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
    final done = classes.where((c) => c.marks.complete).length;
    final left = m.unmarked > 0;
    final sub = classes.length > 1
        ? (done == classes.length ? 'All $done classes marked' : '$done of ${classes.length} classes marked')
        : waiting
        ? waitingNote
        : (left ? '${m.unmarked} not marked yet' : note);
    final parts = [('Present', m.present, Tone.good), ('Late', m.late, Tone.mid), ('On leave', m.leave, Tone.soft), ('Absent', m.absent, Tone.low)].where((p) => p.$2 > 0).toList();
    final hue = CardFrame.hueOf(context);
    return CardFrame(
      value: waiting ? null : '${(m.share * 100).round()}%',
      text: headline,
      note: sub,
      onTap: onMore,
      child: waiting
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // A child's month, a square a day, 16 to a row
              if (days != null && days!.isNotEmpty) ...[
                LayoutBuilder(builder: (context, box) {
                  const gap = 5.0;
                  final size = (box.maxWidth - gap * 15) / 16;
                  return Wrap(spacing: gap, runSpacing: gap, children: [
                    for (final d in days!) Container(width: size, height: size, decoration: BoxDecoration(color: _dayColor(d, hue), borderRadius: BorderRadius.circular(size * 0.28))),
                  ]);
                }),
                const SizedBox(height: 9),
              ],
              cardShape(days == null ? 'split' : 'key', Fact.none('', [for (final (l, n, t) in parts) row(l, n, tone: t)], SplitArt([for (final (_, n, t) in parts) (n, t)])), hue)!,
            ]),
    );
  }
}

Color _dayColor(String mark, Hue hue) => partColor(switch (mark) { 'present' => Tone.good, 'late' => Tone.mid, 'leave' => Tone.soft, _ => Tone.low }, hue);
