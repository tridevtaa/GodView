import 'models.dart';

part 'home_facts_more.dart';

// What Home's cards say: one figure, a few words, and up to three lines. The
// same rules as the website's (frontend/src/data/homeFacts.js).

// A row's share (0 to 1) is the bar under it, its tone the colour or dot.
typedef FactRow = ({String label, String value, String? phone, String? student, double? share, Tone? tone});

FactRow row(String label, Object value, {String? phone, String? student, num? share, Tone? tone}) =>
    (label: label, value: '$value', phone: phone, student: student, share: share?.toDouble(), tone: tone);

enum Tone { brand, soft, good, mid, low }

// The small chart beside or under the words (widgets/home_art.dart).
sealed class Art {
  const Art();
}

class RingArt extends Art {
  const RingArt(this.share, [this.tone = Tone.brand]);
  final double share;
  final Tone tone;
}

class DoneArt extends Art {
  const DoneArt(); // a green tick: nothing left to do
}

class SplitArt extends Art {
  const SplitArt(this.parts);
  final List<(num, Tone)> parts;
}

class BarsArt extends Art {
  const BarsArt(this.values, [this.labels, this.on]);
  final List<num> values;
  final List<String>? labels;
  final int? on; // the one in the school's colour
}

class StepsArt extends Art {
  const StepsArt(this.total, this.on);
  final int total, on;
}

// The month, a square a day: the more, the darker.
class HeatArt extends Art {
  const HeatArt(this.values, this.lead);
  final List<num> values;
  final int lead; // squares left out before the 1st, weeks starting on Monday
}

Tone _markTone(double share) => share >= 0.75 ? Tone.good : (share >= 0.5 ? Tone.mid : Tone.low);
String _iso(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
List<DateTime> _week(DateTime today) => [for (var i = 0; i < 7; i++) DateTime(today.year, today.month, today.day + i)];
List<String> _letters(List<DateTime> days) => [for (final d in days) 'MTWTFSS'[d.weekday - 1]];

class Fact {
  const Fact(this.value, this.text, [this.rows = const [], this.art]);
  // Nothing to show, and the words that say so.
  const Fact.none(this.text, [this.rows = const [], this.art = const RingArt(0)]) : value = null;
  final String? value;
  final String text;
  final List<FactRow> rows;
  final Art? art;
}

String _pct(num part, num whole) => '${(part / whole * 100).round()}%';
String _s(num n, String one, [String? many]) => n == 1 ? one : many ?? '${one}s';
num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

typedef Money = String Function(num);

// Fees due, by how long each student's oldest unpaid fee has waited.
Fact feeAgeing(Iterable<({num due, String? since})> students, DateTime today, Money money) {
  const labels = ['30 to 60 days', '60 to 90 days', 'Over 90 days'];
  const tones = [Tone.soft, Tone.mid, Tone.low];
  final sums = <num>[0, 0, 0];
  final now = DateTime.utc(today.year, today.month, today.day);
  for (final s in students) {
    final d = DateTime.tryParse(s.since ?? '');
    final age = d == null ? 0 : now.difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    if (s.due > 0 && age > 30) sums[age <= 60 ? 0 : (age <= 90 ? 1 : 2)] += s.due;
  }
  final total = sums.fold<num>(0, (t, x) => t + x);
  if (total == 0) return const Fact.none('No fees waiting over 30 days', [], DoneArt());
  return Fact(money(total), 'waiting over 30 days', [for (final (i, l) in labels.indexed) row(l, money(sums[i]), tone: tones[i])], SplitArt([for (final (i, t) in tones.indexed) (sums[i], t)]));
}

Fact funnel(List<DbRow> admissions) {
  if (admissions.isEmpty) return const Fact.none('No admission enquiries yet', [], SplitArt([]));
  int count(String stage) => admissions.where((a) => a['stage'] == stage).length;
  return Fact('${admissions.length}', 'admission ${_s(admissions.length, 'enquiry', 'enquiries')}', [
    row('Still enquiring', count('enquiry'), share: count('enquiry') / admissions.length),
    row('Registered', count('registered'), share: count('registered') / admissions.length),
    row('Admitted', count('admitted'), share: count('admitted') / admissions.length),
  ]);
}

// Families to call today, the longest waiting first.
Fact callbacks(List<DbRow> admissions, String today) {
  final due = admissions.where((a) => (a['stage'] == 'enquiry' || a['stage'] == 'registered') && a['follow_up'] != null && '${a['follow_up']}'.compareTo(today) <= 0).toList()
    ..sort((a, b) => '${a['follow_up']}'.compareTo('${b['follow_up']}'));
  if (due.isEmpty) return const Fact.none('No callbacks due', [], DoneArt());
  final open = admissions.where((a) => a['stage'] == 'enquiry' || a['stage'] == 'registered').length;
  return Fact('${due.length}', '${_s(due.length, 'callback')} due of $open open', [
    for (final a in due.take(3))
      if ('${a['parent_phone'] ?? ''}'.isEmpty) row('${a['name']}', '') else row('${a['name']}', 'Call', phone: '${a['parent_phone']}'),
  ], RingArt(due.length / open, Tone.mid));
}

// Seats left, the fullest classes first.
Fact seatsLeft(List<DbRow> grades, Map<String, int> taken, String Function(String) label) {
  final list = [
    for (final g in grades)
      if (_n(g['seats']) > 0) ('${g['code']}', _n(g['seats']).toInt() - (taken['${g['code']}'] ?? 0), _n(g['seats'])),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  if (list.isEmpty) return const Fact.none('Class seats aren’t set yet');
  final open = list.fold(0, (t, g) => t + (g.$2 > 0 ? g.$2 : 0));
  return Fact('$open', '${_s(open, 'seat')} open', [for (final g in list.take(3)) row(label(g.$1), g.$2 > 0 ? '${g.$2} left' : 'Full', share: 1 - g.$2 / g.$3, tone: g.$2 > 0 ? Tone.brand : Tone.low)]);
}

// Students absent three days or more; one row a day.
Fact oftenAbsent(List<DbRow> absences, Map<String, String> names) {
  final days = <String, int>{};
  for (final a in absences) {
    final id = '${a['student_id']}';
    if (names.containsKey(id)) days[id] = (days[id] ?? 0) + 1;
  }
  final list = days.entries.where((e) => e.value >= 3).toList()..sort((a, b) => b.value.compareTo(a.value));
  if (list.isEmpty) return const Fact.none('No one often absent', [], DoneArt());
  return Fact('${list.length}', 'often absent in 30 days', [for (final e in list.take(3)) row(names[e.key]!, '${e.value} days', student: e.key, share: e.value / list.first.value, tone: Tone.low)]);
}

// marks: student id -> today's mark
Fact absentToday(Map<String, String> marks, Map<String, String> names) {
  final known = marks.entries.where((m) => names.containsKey(m.key));
  if (known.isEmpty) return const Fact.none('No absences marked yet');
  final out = known.where((m) => m.value == 'absent').toList();
  if (out.isEmpty) return const Fact.none('No one absent today', [], DoneArt());
  return Fact('${out.length}', 'absent of ${known.length} marked today', [for (final m in out.take(3)) row(names[m.key]!, '', student: m.key)], RingArt(out.length / known.length, Tone.low));
}

// Marks in the last 30 days and the 30 before; away: absent or on leave.
Fact attendanceTrend({required int marked, required int away, int lastMarked = 0, int lastAway = 0}) {
  if (marked == 0) return const Fact.none('No attendance in the last 30 days');
  return Fact(_pct(marked - away, marked), 'present in the last 30 days', [if (lastMarked > 0) row('30 days before', _pct(lastMarked - lastAway, lastMarked), share: 1 - lastAway / lastMarked, tone: Tone.soft)],
      RingArt(1 - away / marked, _markTone(1 - away / marked)));
}

List<DbRow> _scored(List<DbRow> results) => results.where((r) => r['marks'] != null && _n(r['max_marks']) > 0).toList();

// Exams newest first, by when their marks were last changed.
List<String> _exams(List<DbRow> results) {
  final at = <String, String>{};
  for (final r in results) {
    final when = '${r['updated_at'] ?? ''}', exam = '${r['exam']}';
    if (!at.containsKey(exam) || when.compareTo(at[exam]!) > 0) at[exam] = when;
  }
  return (at.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => e.key).toList();
}

List<(String, double)> _shares(Iterable<DbRow> rows, String Function(DbRow) keyOf) {
  final sums = <String, (num, num)>{};
  for (final r in rows) {
    final o = sums[keyOf(r)] ?? (0, 0);
    sums[keyOf(r)] = (o.$1 + _n(r['marks']), o.$2 + _n(r['max_marks']));
  }
  return [for (final e in sums.entries) (e.key, e.value.$1 / e.value.$2)]..sort((a, b) => b.$2.compareTo(a.$2));
}

FactRow _mark(String label, double share, {String? student}) => row(label, _pct(share, 1), student: student, share: share, tone: _markTone(share));

// The latest exam: its average, and the highest and lowest class.
Fact classMarks(List<DbRow> results, Map<String, String> classOf) {
  final all = _scored(results).where((r) => classOf.containsKey(r['student_id'])).toList();
  if (all.isEmpty) return const Fact.none('No class results yet');
  final latest = _exams(all).first;
  final rows = all.where((r) => r['exam'] == latest);
  final list = _shares(rows, (r) => classOf[r['student_id']]!);
  final average = _shares(rows, (_) => '').first.$2;
  return Fact(_pct(average, 1), 'average in $latest', [
    if (list.length > 1) ...[_mark('Highest: ${list.first.$1}', list.first.$2), _mark('Lowest: ${list.last.$1}', list.last.$2)],
  ], RingArt(average, _markTone(average)));
}

// A child's latest exam, with their best and lowest subject.
Fact childMarks(List<DbRow> results) {
  final all = _scored(results);
  if (all.isEmpty) return const Fact.none('No results yet');
  final latest = _exams(all).first, rows = all.where((r) => r['exam'] == latest);
  final list = _shares(rows, (r) => '${r['subject']}');
  final average = _shares(rows, (_) => '').first.$2;
  return Fact(_pct(average, 1), 'in $latest', [
    if (list.length > 1) ...[_mark('Best: ${list.first.$1}', list.first.$2), _mark('Lowest: ${list.last.$1}', list.last.$2)],
  ], RingArt(average, _markTone(average)));
}

Fact subjectMarks(List<DbRow> results) {
  final all = _scored(results);
  if (all.isEmpty) return const Fact.none('No subject results yet');
  final latest = _exams(all).first;
  final list = _shares(all.where((r) => r['exam'] == latest), (r) => '${r['subject']}').reversed.toList();
  return Fact(_pct(list.first.$2, 1), 'in ${list.first.$1}, the lowest subject', [for (final x in list.skip(1).take(3)) _mark(x.$1, x.$2)], RingArt(list.first.$2, _markTone(list.first.$2)));
}

// Under 40% in the latest exam, or 15 points down on the one before.
Fact needSupport(List<DbRow> results, Map<String, String> names) {
  final all = _scored(results).where((r) => names.containsKey(r['student_id'])).toList();
  if (all.isEmpty) return const Fact.none('No one needs support yet');
  final exams = _exams(all);
  Map<String, double> by(String? exam) => {for (final x in _shares(all.where((r) => r['exam'] == exam), (r) => '${r['student_id']}')) x.$1: x.$2};
  final last = by(exams.elementAtOrNull(1));
  final now = by(exams.first);
  final list = now.entries.where((e) => e.value < 0.4 || (last.containsKey(e.key) && last[e.key]! - e.value >= 0.15)).toList()..sort((a, b) => a.value.compareTo(b.value));
  if (list.isEmpty) return Fact.none('No one needs support after ${exams.first}', const [], const DoneArt());
  return Fact('${list.length}', '${_s(list.length, 'student needs', 'students need')} support', [for (final e in list.take(3)) _mark(names[e.key]!, e.value, student: e.key)], RingArt(list.length / now.length, Tone.low));
}

// Each class's fees collected, the lowest first (fee_class_summary's rows).
Fact classFees(List<DbRow> rows, String Function(String) label) {
  final list = [
    for (final r in rows)
      if (_n(r['billed']) > 0) ('${r['class']}', _n(r['collected']) / _n(r['billed'])),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  if (list.isEmpty) return const Fact.none('No class fees yet');
  return Fact(_pct(list.first.$2, 1), 'collected in ${label(list.first.$1)}, the lowest class', [for (final x in list.skip(1).take(3)) _mark(label(x.$1), x.$2)], RingArt(list.first.$2, _markTone(list.first.$2)));
}

Fact latestPayments(List<DbRow> rows, Money money) {
  if (rows.isEmpty) return const Fact.none('No payments yet', [], BarsArt([0, 0, 0, 0]));
  final amounts = [for (final r in rows) _n(r['amount'])], most = amounts.reduce((a, b) => a > b ? a : b);
  String name(DbRow r) => '${(r['student'] as Map?)?['name'] ?? 'a student'}';
  return Fact(money(_n(rows.first['amount'])), 'from ${name(rows.first)}, the latest payment', [for (final r in rows.skip(1).take(3)) row(name(r), money(_n(r['amount'])), share: _n(r['amount']) / most, tone: Tone.soft)], BarsArt(amounts.reversed.toList(), null, amounts.length - 1));
}

// A child's next day. closed: why there's no school, if there isn't.
Fact tomorrow({String? closed, required int periods, List<String> homework = const [], List<String> exams = const [], List<String> events = const []}) {
  String list(List<String> xs) => xs.where((x) => x.isNotEmpty).toSet().join(', ');
  final rows = [
    if (exams.isNotEmpty) row('Exam', list(exams)),
    if (homework.isNotEmpty) row('Homework due', list(homework)),
    if (events.isNotEmpty) row('At school', list(events)),
  ];
  if (closed != null) return Fact.none('No school tomorrow: $closed', rows, const StepsArt(6, 0));
  if (periods > 0) return Fact('$periods', '${_s(periods, 'period')} tomorrow', rows, StepsArt(periods, periods));
  return Fact.none(rows.isEmpty ? 'Nothing set for tomorrow' : 'Tomorrow at school', rows, const StepsArt(6, 0));
}

const _answerTones = {'open': Tone.mid, 'approved': Tone.good, 'rejected': Tone.low, 'resolved': Tone.good};
const _answers = {'open': 'Waiting', 'approved': 'Approved', 'rejected': 'Declined', 'resolved': 'Done'};
Fact requestStatus(List<DbRow> requests) {
  final list = requests.where((r) => r['kind'] != 'message' && _answers.containsKey(r['status'])).toList();
  if (list.isEmpty) return const Fact.none('No requests sent', [], SplitArt([]));
  final open = list.where((r) => r['status'] == 'open').length;
  final rows = [for (final r in list.take(3)) row('${r['subject']}', _answers[r['status']]!, tone: _answerTones[r['status']])];
  final art = SplitArt([for (final t in [Tone.mid, Tone.good, Tone.low]) (list.where((r) => _answerTones[r['status']] == t).length, t)]);
  return open == 0 ? Fact.none('No requests waiting', rows, art) : Fact('$open', '${_s(open, 'request')} waiting for an answer', rows, art);
}

// What's due now across a parent's children.
Fact familyFees(List<({String id, String name})> children, List<DbRow> dues, String today, Money money) {
  num due(String id) => dues.where((d) => d['student_id'] == id && (d['due_date'] == null || '${d['due_date']}'.compareTo(today) <= 0)).fold<num>(0, (t, d) => t + _n(d['balance']));
  final list = [for (final c in children) (c.name, due(c.id))];
  final total = list.fold<num>(0, (t, c) => t + c.$2);
  if (total == 0) return const Fact.none('No fees due for the family', [], DoneArt());
  return Fact(money(total), 'due for the family', [for (final c in list) row(c.$1, money(c.$2), share: c.$2 / total)]);
}

// Whose birthday is today, or whose is next, then the ones after them in the
// next seven days.
// lead: up to three ids, all on one day. soon: an id and its day, "Wed".
typedef Born = ({bool today, String text, List<String> lead, List<({String id, String day})> soon});

Born birthdays(List<({String id, String name, String? dob})> students, DateTime today) {
  final week = _week(today);
  String name(DateTime d) => const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][d.weekday - 1];
  final list = [
    for (final d in week) students.where((s) => s.dob?.endsWith(_iso(d).substring(4)) ?? false).toList()..sort((a, b) => a.name.compareTo(b.name)),
  ];
  final at = list.indexWhere((l) => l.isNotEmpty);
  if (at < 0) return (today: false, text: 'No birthdays in the next 7 days', lead: const [], soon: const []);
  final n = list[at].length;
  return (
    today: at == 0,
    text: '${n == 1 ? 'Birthday' : '$n birthdays'} ${at == 0 ? 'today' : at == 1 ? 'tomorrow' : 'on ${name(week[at])}'}',
    lead: [for (final s in list[at].take(3)) s.id],
    soon: [for (var i = at + 1; i < 7; i++) for (final s in list[i]) (id: s.id, day: name(week[i]).substring(0, 3))].take(5).toList(),
  );
}

// Homework due tomorrow, and on each of the next seven days.
Fact homeworkDue(List<({String? due, String label, String klass})> homework, DateTime today) {
  final week = _week(today);
  final art = BarsArt([for (final d in week) homework.where((h) => h.due == _iso(d)).length], _letters(week), 1);
  final list = homework.where((h) => h.due == _iso(week[1])).toList();
  if (list.isEmpty) return Fact.none('No homework due tomorrow', const [], art);
  return Fact('${list.length}', 'homework due tomorrow', [for (final h in list.take(3)) row(h.label, h.klass)], art);
}

// Papers sat whose marks aren't all in.
Fact papersPending(List<({String label, int entered, int total})> papers) {
  if (papers.isEmpty) return const Fact.none('All marks are in', [], DoneArt());
  final entered = papers.fold(0, (t, p) => t + p.entered), total = papers.fold(0, (t, p) => t + p.total);
  return Fact('${papers.length}', _s(papers.length, 'paper needs marks', 'papers need marks'),
      [for (final p in papers.take(3)) row(p.label, '${p.entered}/${p.total}', share: p.entered / p.total, tone: Tone.mid)], RingArt(entered / total, Tone.mid));
}

// What's missing, the most first.
Fact missing(Map<String, int> gaps, int students, String text, String clear) {
  final list = gaps.entries.where((g) => g.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
  if (list.isEmpty || students == 0) return Fact.none(clear, const [], const DoneArt());
  final total = list.fold(0, (t, g) => t + g.value);
  return Fact('$total', text, [for (final g in list.take(3)) row(g.key, g.value, share: g.value / students, tone: Tone.low)], RingArt(1 - total / (students * gaps.length), Tone.good));
}

// Today's fees by how they were paid, the largest first.
Fact paidToday(List<(String, num)> methods, Money money) {
  if (methods.isEmpty) return const Fact.none('No payments today', [], SplitArt([]));
  const tones = [Tone.brand, Tone.good, Tone.mid, Tone.soft];
  Tone tone(int i) => tones[i > 3 ? 3 : i];
  return Fact(money(methods.first.$2), 'by ${methods.first.$1} today', [for (final (i, m) in methods.indexed.skip(1).take(3)) row(m.$1, money(m.$2), tone: tone(i))],
      SplitArt([for (final (i, m) in methods.indexed) (m.$2, tone(i))]));
}

Fact staffIn(int present, int all, {int late = 0}) {
  if (all == 0) return const Fact.none('No staff to check in');
  return Fact('$present of $all', 'staff checked in', [if (late > 0) row('Late', late, share: late / all, tone: Tone.mid)], RingArt(present / all, _markTone(present / all)));
}
