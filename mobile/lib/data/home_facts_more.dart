part of 'home_facts.dart';

// More of Home's cards. The same rules as the website's
// (frontend/src/data/homeFactsMore.js).

const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sept', 'Oct', 'Nov', 'Dec'];
String dayMonth(String iso) => '${int.parse(iso.substring(8, 10))} ${_monthNames[int.parse(iso.substring(5, 7)) - 1]}';
DateTime _utc(String iso) => DateTime.parse('${iso.substring(0, 10)}T00:00:00Z');
String _plus(String iso, int days) => _iso(_utc(iso).add(Duration(days: days)));
int _until(String iso, String today) => _utc(iso).difference(_utc(today)).inDays;
String _when(String iso, String today) {
  final n = _until(iso, today);
  return n <= 0 ? 'Today' : (n == 1 ? 'Tomorrow' : 'In $n days');
}

String _letter(String iso) => 'MTWTFSS'[_utc(iso).weekday - 1];
num _sum<T>(Iterable<T> rows, num Function(T) of) => rows.fold<num>(0, (t, r) => t + of(r));
List<MapEntry<String, num>> _groups<T>(Iterable<T> rows, String Function(T) keyOf, [num Function(T)? of]) {
  final out = <String, num>{};
  for (final r in rows) {
    out[keyOf(r)] = (out[keyOf(r)] ?? 0) + (of == null ? 1 : of(r));
  }
  // The largest first, ties as they came
  final list = out.entries.toList(), at = {for (final (i, k) in out.keys.indexed) k: i};
  return list..sort((a, b) => a.value == b.value ? at[a.key]!.compareTo(at[b.key]!) : b.value.compareTo(a.value));
}

bool _before(Object? a, String b) => '$a'.compareTo(b) < 0;
bool _after(Object? a, String b) => '$a'.compareTo(b) > 0;

// Dues coming in the next 30 days, by week.
Fact dueSoon(List<DbRow> dues, String today, Money money) {
  final ends = [for (final n in [7, 14, 21, 30]) _plus(today, n)];
  final list = dues.where((d) => d['due_date'] != null && _after(d['due_date'], today) && !_after(d['due_date'], ends[3])).toList();
  final by = [for (var i = 0; i < 4; i++) _sum(list.where((d) => !_after(d['due_date'], ends[i]) && (i == 0 || _after(d['due_date'], ends[i - 1]))), (d) => _n(d['balance']))];
  final art = BarsArt(by, const ['Wk 1', 'Wk 2', 'Wk 3', 'Wk 4'], 0);
  if (list.isEmpty) return Fact.none('No fees due in the next 30 days', const [], art);
  return Fact(money(_sum(list, (d) => _n(d['balance']))), 'due in the next 30 days', [row('Next 7 days', money(by[0]))], art);
}

// Payments cancelled in the last 30 days, and why.
Fact cancelledPayments(List<DbRow> rows, Money money) {
  if (rows.isEmpty) return const Fact.none('No payments cancelled in 30 days', [], DoneArt());
  final most = rows.map((r) => _n(r['amount'])).reduce((a, b) => a > b ? a : b);
  return Fact(money(_sum(rows, (r) => _n(r['amount']))), 'in ${rows.length} cancelled ${_s(rows.length, 'payment')}, last 30 days', [
    for (final r in rows.take(3))
      row([(r['student'] as Map?)?['name'] ?? 'A student', if ('${r['cancel_reason'] ?? ''}'.isNotEmpty) r['cancel_reason']].join(': '), money(_n(r['amount'])), share: most == 0 ? 0 : _n(r['amount']) / most, tone: Tone.low),
  ]);
}

Fact transportDues(List<DbRow> dues, String today, Money money) {
  final now = dues.where((d) => d['due_date'] == null || !_after(d['due_date'], today)).toList();
  final due = _sum(now, (d) => _n(d['balance'])), later = _sum(dues, (d) => _n(d['balance'])) - due;
  final art = SplitArt([(due, Tone.low), (later, Tone.soft)]);
  final rows = [if (later > 0) row('Due later', money(later), tone: Tone.soft)];
  if (due == 0) return Fact.none('No transport fees due', rows, later > 0 ? art : const DoneArt());
  final n = {for (final d in now) d['student_id']}.length;
  return Fact(money(due), 'transport fees due from $n ${_s(n, 'student')}', rows, art);
}

// Concessions this session, by fee.
Fact concessions(List<DbRow> rows, Money money) {
  if (rows.isEmpty) return const Fact.none('No concessions this session');
  final list = _groups(rows, (r) => '${(r['head'] as Map?)?['name'] ?? 'Other'}', (r) => _n(r['concession']));
  final n = {for (final r in rows) r['student_id']}.length;
  return Fact(money(_sum(rows, (r) => _n(r['concession']))), 'in concessions to $n ${_s(n, 'student')}', [for (final e in list.take(3)) row(e.key, money(e.value), share: e.value / list.first.value)]);
}

// The month so far, a square a day. daily: collected on each day of the month
Fact feeDays(List<num> daily, String today, Money money) {
  final art = HeatArt(daily, _utc('${today.substring(0, 7)}-01').weekday - 1);
  final days = daily.where((v) => v > 0).length;
  if (days == 0) return Fact.none('No fees collected this month', const [], art);
  final top = daily.reduce((a, b) => a > b ? a : b), best = daily.indexOf(top) + 1;
  return Fact('$days', '${_s(days, 'day')} with fees this month', [row('Best day: ${dayMonth('${today.substring(0, 8)}${'$best'.padLeft(2, '0')}')}', money(top))], art);
}

// Money paid for a child, newest first.
Fact receipts(List<({num amount, String on})> payments, Money money) {
  if (payments.isEmpty) return const Fact.none('No payments yet', [], BarsArt([0, 0, 0, 0]));
  final amounts = [for (final p in payments.take(6)) p.amount];
  return Fact(money(amounts.first), 'paid on ${dayMonth(payments.first.on)}', [for (final p in payments.skip(1).take(3)) row(dayMonth(p.on), money(p.amount))], BarsArt(amounts.reversed.toList(), null, amounts.length - 1));
}

// Who joined and who left since the session began.
Fact strength(List<({String joined, bool active})> students, String start) {
  final joined = students.where((p) => p.active && !_before(p.joined, start)).length, left = students.where((p) => !p.active).length;
  if (joined == 0 && left == 0) return const Fact.none('No one joined or left this session', [], SplitArt([]));
  final net = joined - left;
  return Fact('${net > 0 ? '+' : ''}$net', 'students, net this session', [row('Joined', joined, tone: Tone.good), row('Left or inactive', left, tone: Tone.low)], SplitArt([(joined, Tone.good), (left, Tone.low)]));
}

// Late check-ins over the last seven days.
Fact punctual(List<({String day, String name, bool late})> days, String today) {
  final week = [for (var i = 6; i >= 0; i--) _plus(today, -i)], late = days.where((d) => d.late).toList();
  final art = BarsArt([for (final w in week) late.where((d) => d.day == w).length], [for (final w in week) _letter(w)], 6);
  if (days.isEmpty) return Fact.none('No check-ins in 7 days', const [], art);
  if (late.isEmpty) return const Fact.none('No one late in 7 days', [], DoneArt());
  return Fact('${late.length}', 'late ${_s(late.length, 'arrival')} in 7 days', [for (final e in _groups(late, (d) => d.name).take(3)) row(e.key, e.value)], art);
}

// What needs fixing with the buses. riders: route name -> students on it
const _papers = ['insurance_until', 'fitness_until', 'puc_until', 'permit_until', 'tax_until', 'extinguisher_until', 'licence_until'];
Fact fleet(List<DbRow> buses, List<DbRow> routes, Map<String, int> riders, String today) {
  final running = buses.where((b) => b['status'] != 'retired').toList();
  if (running.isEmpty && routes.isEmpty) return const Fact.none('No buses added yet');
  final soon = _plus(today, 30);
  num on(DbRow b) => _sum(routes.where((r) => r['bus_id'] == b['id']), (r) => riders['${r['name']}'] ?? 0);
  final list = [
    ('Routes with no bus', routes.where((r) => !running.any((b) => b['id'] == r['bus_id'])).length, Tone.low),
    ('Over capacity', running.where((b) => _n(b['seats']) > 0 && on(b) > _n(b['seats'])).length, Tone.mid),
    ('Papers ending in 30 days', running.where((b) => _papers.any((k) => b[k] != null && !_after(b[k], soon))).length, Tone.brand),
  ].where((x) => x.$2 > 0).toList();
  if (list.isEmpty) return const Fact.none('Buses and routes are in order', [], DoneArt());
  final total = _sum(list, (x) => x.$2);
  return Fact('$total', '${_s(total, 'thing')} to fix in transport', [for (final (l, n, t) in list) row(l, n, tone: t)], SplitArt([for (final (_, n, t) in list) (n, t)]));
}

// A child's bus. r: child_bus
String _clock(String t) {
  final [h, m, ...] = t.split(':').map(int.parse).toList();
  return '${h % 12 == 0 ? 12 : h % 12}:${'$m'.padLeft(2, '0')} ${h < 12 ? 'am' : 'pm'}';
}

Fact childBus(DbRow? r) {
  if (r?['uses_bus'] != true) return const Fact.none('Doesn’t use the school bus');
  final stop = r!['stop'], route = r['route'];
  final rows = [if (route != null) row('Route', '$route'), if (r['bus'] != null) row('Bus', '${r['bus']}'), if (r['drop_at'] != null) row('Back home', _clock('${r['drop_at']}'))];
  const art = StepsArt(3, 1); // home, the bus, school
  if (r['pickup_at'] != null) return Fact(_clock('${r['pickup_at']}'), stop == null ? 'pickup' : 'pickup at $stop', rows, art);
  return Fact('${stop ?? route ?? 'School bus'}', stop != null ? 'is the pickup stop' : 'is the bus route', stop != null ? rows : rows.where((x) => x.label != 'Route').toList(), art);
}

// The next holiday, and when school opens again.
Fact nextHoliday(List<({String title, String start, String end})> items, String today) {
  final next = (items.where((h) => !_before(h.end, today)).toList()..sort((a, b) => a.start.compareTo(b.start))).firstOrNull;
  if (next == null) return const Fact.none('No holidays coming up', [], StepsArt(7, 0));
  var back = _plus(next.end, 1);
  if (_utc(back).weekday == DateTime.sunday) back = _plus(back, 1);
  return Fact(_when(next.start, today), next.title, [row(next.end != next.start ? 'From' : 'On', dayMonth(next.start)), row('School opens', dayMonth(back))], StepsArt(7, (7 - _until(next.start, today)).clamp(0, 7)));
}

// Certificates in the last 30 days, the newest first.
Fact certificates(List<DbRow> rows, String today, Map<String, String> names, String Function(String) kind) {
  final list = rows.where((c) => !_before(c['issued_on'], _plus(today, -30))).toList();
  if (list.isEmpty) return const Fact.none('No certificates in 30 days', [], SplitArt([]));
  final gone = list.where((c) => c['cancelled_at'] != null).length, n = list.length - gone;
  return Fact('$n', '${_s(n, 'certificate')} issued in 30 days', [
    for (final c in list.take(3)) row(names['${c['student_id']}'] ?? 'Former student', c['cancelled_at'] != null ? 'Cancelled' : kind('${c['kind']}'), tone: c['cancelled_at'] != null ? Tone.low : Tone.good),
  ], SplitArt([(n, Tone.good), (gone, Tone.low)]));
}

Fact recentlyAdmitted(List<DbRow> admissions, String today) {
  final from = _plus(today, -27);
  final list = admissions.where((a) => a['stage'] == 'admitted' && a['admitted_on'] != null && !_before(a['admitted_on'], from) && !_after(a['admitted_on'], today)).toList()
    ..sort((a, b) => '${b['admitted_on']}'.compareTo('${a['admitted_on']}'));
  final art = BarsArt([for (final n in [21, 14, 7, 0]) list.where((a) => !_after(a['admitted_on'], _plus(today, -n)) && _after(a['admitted_on'], _plus(today, -n - 7))).length], const ['Wk 1', 'Wk 2', 'Wk 3', 'Now'], 3);
  if (list.isEmpty) return Fact.none('No admissions in 4 weeks', const [], art);
  return Fact('${list.length}', 'admitted in 4 weeks', [for (final a in list.take(3)) row('${a['name']}', dayMonth('${a['admitted_on']}'))], art);
}

Fact admissionTests(List<DbRow> admissions, String today) {
  final week = [for (var i = 0; i < 7; i++) _plus(today, i)];
  final list = admissions.where((a) => a['stage'] == 'registered' && '${a['test_result'] ?? ''}'.isEmpty && a['test_on'] != null && !_before(a['test_on'], today)).toList()
    ..sort((a, b) => '${a['test_on']}'.compareTo('${b['test_on']}'));
  final art = BarsArt([for (final d in week) list.where((a) => a['test_on'] == d).length], [for (final d in week) _letter(d)], 0);
  if (list.isEmpty) return Fact.none('No admission tests coming up', const [], art);
  return Fact('${list.length}', 'admission ${_s(list.length, 'test')} coming up', [for (final a in list.take(3)) row('${a['name']}', _when('${a['test_on']}', today))], art);
}

// Today's visitors, and anyone still here from before.
Fact onCampus(List<DbRow> visitors) {
  final here = visitors.where((v) => v['out_at'] == null).toList();
  if (visitors.isEmpty) return const Fact.none('No visitors today');
  if (here.isEmpty) return Fact.none(visitors.length == 1 ? 'The one visitor has left' : 'All ${visitors.length} visitors have left', const [], const DoneArt());
  String of(DbRow v) => '${v['meeting'] ?? ''}'.isEmpty ? '${v['purpose'] ?? ''}' : '${v['meeting']}';
  return Fact('${here.length}', 'on campus, of ${visitors.length} ${_s(visitors.length, 'visitor')}', [for (final v in here.take(3)) row('${v['name']}', of(v))], RingArt(here.length / visitors.length, Tone.mid));
}

// How far today's class work is. Each part: (done, of)
Fact teaching({required (int, int) homework, required (int, int) attendance, required (int, int) marks}) {
  if (homework.$2 == 0) return const Fact.none('No classes yet');
  FactRow line(String label, (int, int) x) => row(label, '${x.$1}/${x.$2}', share: x.$1 / x.$2, tone: _markTone(x.$1 / x.$2));
  final share = homework.$1 / homework.$2;
  return Fact('${homework.$1} of ${homework.$2}', 'classes given homework this week', [if (attendance.$2 > 0) line('Attendance marked today', attendance), if (marks.$2 > 0) line('Marks entered', marks)], RingArt(share, _markTone(share)));
}

// The exams ahead.
Fact examsAhead(List<({String exam, String subject, String on, String klass})> sheet, String today) {
  final list = sheet.where((e) => !_before(e.on, today)).toList()..sort((a, b) => a.on.compareTo(b.on));
  if (list.isEmpty) return const Fact.none('No exams coming up', [], StepsArt(7, 0));
  return Fact(_when(list.first.on, today), '${list.first.exam}, ${list.length} ${_s(list.length, 'paper')} ahead', [for (final e in list.take(3)) row('${e.subject} · ${e.klass}', dayMonth(e.on))],
      StepsArt(7, (7 - _until(list.first.on, today)).clamp(0, 7)));
}

// How the latest exam's students spread, from under 40% to over 80%.
Fact markSpread(List<DbRow> results, Map<String, String> names) {
  final all = _scored(results).where((r) => names.containsKey(r['student_id'])).toList();
  if (all.isEmpty) return const Fact.none('No results to spread yet', [], BarsArt([0, 0, 0, 0]));
  final latest = _exams(all).first;
  final list = [for (final x in _shares(all.where((r) => r['exam'] == latest), (r) => '${r['student_id']}')) x.$2];
  const top = [0.4, 0.6, 0.8, double.infinity];
  final by = [for (var i = 0; i < 4; i++) list.where((x) => x < top[i] && x >= (i == 0 ? 0 : top[i - 1])).length];
  return Fact('${by[3]}', 'of ${list.length} over 80% in $latest', const [], BarsArt(by, const ['0-40', '40-60', '60-80', '80+'], 3));
}

// The latest exam beside the one before, on the marks both have.
Fact improvement(List<DbRow> results, Map<String, String> names) {
  final all = _scored(results).where((r) => names.containsKey(r['student_id'])).toList();
  final exams = _exams(all);
  String keyOf(DbRow r) => '${r['student_id']}|${r['subject']}';
  List<DbRow> sat(String exam) => all.where((r) => r['exam'] == exam).toList();
  if (exams.length > 1) {
    final before = {for (final r in sat(exams[1])) keyOf(r)};
    final now = sat(exams[0]).where((r) => before.contains(keyOf(r))).toList(), kept = {for (final r in now) keyOf(r)};
    if (now.isNotEmpty) {
      final a = _shares(now, (_) => '').first.$2, b = _shares(sat(exams[1]).where((r) => kept.contains(keyOf(r))), (_) => '').first.$2;
      final diff = (a * 100).round() - (b * 100).round();
      return Fact('${diff > 0 ? '+' : ''}$diff%', 'since the last exam', [_mark(exams[0], a), row(exams[1], _pct(b, 1), share: b, tone: Tone.soft)]);
    }
  }
  return const Fact.none('No two exams to compare yet');
}

// A teacher's week, a bar a day. days: the weekday of each of their periods
Fact weekPeriods(List<int> days, int weekday) {
  final art = BarsArt([for (var d = 1; d <= 6; d++) days.where((x) => x == d).length], const ['M', 'T', 'W', 'T', 'F', 'S'], weekday <= 6 ? weekday - 1 : null);
  if (days.isEmpty) return Fact.none('No periods on your timetable', const [], art);
  return Fact('${days.length}', '${_s(days.length, 'period')} a week', const [], art);
}

// Homework due in the last seven days and who has handed it in.
Fact handedIn(List<({String label, String klass, int done, int late, int total})> list) {
  final total = _sum(list, (h) => h.total);
  if (total == 0) return const Fact.none('No homework due this week', [], SplitArt([]));
  final done = _sum(list, (h) => h.done), late = _sum(list, (h) => h.late);
  return Fact('${done + late} of $total', 'handed in, due this week', [
    for (final h in list.where((h) => h.total > 0).take(3)) row('${h.label} · ${h.klass}', '${h.done + h.late}/${h.total}', share: (h.done + h.late) / h.total, tone: Tone.good),
  ], SplitArt([(done, Tone.good), (late, Tone.mid), (total - done - late, Tone.soft)]));
}

// Units done, the furthest behind first. rows: syllabus_progress
Fact syllabusDone(List<DbRow> rows, String Function(String, String?) label) {
  final units = _sum(rows, (r) => _n(r['units']));
  if (units == 0) return const Fact.none('No syllabus posted yet');
  final share = _sum(rows, (r) => _n(r['done'])) / units;
  final list = [for (final r in rows) ('${r['subject']} · ${label('${r['class']}', r['section'] as String?)}', _n(r['done']), _n(r['units']))]..sort((a, b) => (a.$2 / a.$3).compareTo(b.$2 / b.$3));
  return Fact(_pct(share, 1), 'of the syllabus done', [for (final (l, d, u) in list.take(3)) row(l, '$d/$u', share: d / u)], RingArt(share, Tone.good));
}

// Awards, newest first. names: for staff, whose they are
const _awardTone = {'sports': Tone.brand, 'academic': Tone.good, 'cultural': Tone.mid, 'environment': Tone.soft, 'other': Tone.low};
Fact awards(List<DbRow> rows, [Map<String, String>? names]) {
  final list = names == null ? rows : rows.where((r) => names.containsKey(r['student_id'])).toList();
  if (list.isEmpty) return const Fact.none('No awards yet', [], StepsArt(5, 0));
  Tone tone(Object? k) => _awardTone[k] ?? Tone.low;
  return Fact('${list.length}', '${_s(list.length, 'award')} this session', [
    for (final r in list.take(3))
      row(names == null ? '${r['title']}' : '${names[r['student_id']]}: ${r['title']}', dayMonth('${r['won_on']}'), student: names == null ? null : '${r['student_id']}', tone: tone(r['category'])),
  ], SplitArt([for (final e in _groups(list, (r) => '${r['category']}')) (e.value, tone(e.key))]));
}

// An owner's schools side by side. rows: my_schools_overview
Fact schoolsBeside(List<DbRow> rows, String Function(num) count) => Fact(count(_sum(rows, (r) => _n(r['students']))), 'students in ${rows.length} ${_s(rows.length, 'school')}', [
  for (final r in rows)
    () {
      final fees = _n(r['billed']) > 0 ? _n(r['collected']) / _n(r['billed']) : null;
      final here = _n(r['marked']) > 0 ? _pct(_n(r['present']), _n(r['marked'])) : null;
      final says = [if (here != null) '$here in', if (fees != null) '${_pct(fees, 1)} fees'].join(' · ');
      return row('${r['name']}', says.isEmpty ? '${r['students']}' : says, share: fees ?? 0, tone: fees == null ? Tone.soft : _markTone(fees));
    }(),
]);
