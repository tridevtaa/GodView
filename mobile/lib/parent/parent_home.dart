import 'package:flutter/material.dart';
import '../data/widget_sync.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../screens/notices.dart';
import '../theme.dart';
import '../widgets/calendar.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import '../widgets/home_more.dart';
import 'parent_api.dart';
import 'parent_app.dart';
import 'parent_more.dart';
import 'parent_state.dart';

// Home for a parent, as for staff: the school's film, the child's card on
// it (today's mark, fees, attendance, homework, messages), then smaller
// cards: exams, the calendar, notices and the school's phone.

const markText = {'present': 'Present', 'absent': 'Absent', 'late': 'Late', 'leave': 'On leave'};

// Fees in the parent's words: what's due now (overdue or not), what's next.
class FeeView {
  FeeView(List<Due> dues, this.today) : open = dues.where((d) => d.open).toList();
  final List<Due> open;
  final String today;
  List<Due> get dueNow => open.where((d) => d.isNow(today)).toList();
  List<Due> get upcoming => open.where((d) => !d.isNow(today)).toList()..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
  num get dueTotal => dueNow.fold(0, (t, d) => t + d.balance);
  bool get overdue => dueNow.any((d) => d.dueDate != null && d.dueDate!.compareTo(today) < 0);
  Due? get next => upcoming.firstOrNull;
}

String shortDay(String? iso, [String pattern = 'd MMM']) {
  final d = DateTime.tryParse(iso ?? '');
  return d == null ? '' : DateFormat(pattern, 'en_IN').format(d);
}

class ParentHome extends StatelessWidget {
  const ParentHome({super.key});

  @override
  Widget build(BuildContext context) {
    final child = ParentScope.of(context).child!;
    return _HomeBody(key: ValueKey(child.id), child: child);
  }
}

class _HomeBody extends StatefulWidget {
  const _HomeBody({super.key, required this.child});
  final Child child;

  @override
  State<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends State<_HomeBody> {
  List<Due>? dues;
  List<DbRow>? homework;
  List<DbRow>? days;
  List<Notice>? notices;
  List<DbRow>? exams;
  List<CalItem>? calendar;
  List<DbRow>? results;
  List<DbRow>? timetable;
  bool get feesFailed => failed.contains('fees') && dues == null;

  Child get child => widget.child;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _request = 0;
  final failed = <String>{};

  Future<void> _load() async {
    final request = ++_request;
    Future<void> read<T>(String name, Future<T> source, void Function(T) apply) async {
      try {
        final value = await source;
        if (!mounted || request != _request) return;
        setState(() {
          apply(value);
          failed.remove(name);
        });
      } catch (_) {
        if (mounted && request == _request) setState(() => failed.add(name));
      }
    }

    await Future.wait([
      read('fees', studentLedger(child.schoolId, child.id), (r) => dues = r.$1),
      read('homework', childHomework(child.id), (r) => homework = r),
      read('attendance', attendanceMonth(child.id, localDay()), (r) => days = r),
      read('notices', listNotices(child.schoolId), (r) => notices = r),
      read('exams', childDatesheet(child.id), (r) => exams = r),
      read('calendar', loadCalendar(child.schoolId), (r) => calendar = r),
      read('results', child.sessionId == null ? Future.value(<DbRow>[]) : studentResults(child.id, child.sessionId!), (r) => results = r),
      read('timetable', childTimetable(child.id), (r) => timetable = r),
    ]);
    if (request == _request && !failed.any({'attendance', 'fees', 'exams'}.contains)) _syncWidget();
  }

  // The home screen widget: the child's attendance this month, fees due and
  // the next exam.
  void _syncWidget() {
    if (!mounted) return;
    final today = localDay();
    final list = days ?? const <DbRow>[];
    final here = list.where((d) => d['status'] == 'present' || d['status'] == 'late').length;
    final fees = dues == null ? null : FeeView(dues!, today);
    final next = ((exams ?? const <DbRow>[]).where((d) => '${d['exam_date']}'.compareTo(today) >= 0).toList()
          ..sort((a, b) => '${a['exam_date']}'.compareTo('${b['exam_date']}')))
        .firstOrNull;
    WidgetSync.save(
      title: child.name,
      ringLabel: 'Present this month',
      ring: list.isEmpty ? null : here / list.length,
      ringText: '$here/${list.length}', // days present out of days marked
      color: C.brand.toARGB32(),
      stats: [
        if (fees != null) WidgetStat('Fees due', fees.dueTotal > 0 ? rupees(fees.dueTotal) : 'None', 'fees'),
        if (next != null) WidgetStat('Next exam', '${next['subject']} · ${shortDay('${next['exam_date']}', 'd MMM')}', 'datesheet'),
      ],
    );
    WidgetSync.link(schoolId: child.schoolId, studentId: child.id);
    WidgetSync.images(child.school);
  }

  // The child's periods today (none on Sunday).
  List<Period>? _periods() {
    final rows = timetable;
    if (rows == null) return null;
    final day = DateTime.now().weekday;
    return [
      for (final r in rows.where((r) => r['day_of_week'] == day).toList()..sort((a, b) => ((a['period_no'] as num?) ?? 0).compareTo((b['period_no'] as num?) ?? 0)))
        Period((r['period_no'] as num).toInt(), '${r['subject']}', '${r['teacher_name'] ?? ''}'),
    ];
  }

  // The latest exam, subject by subject.
  Widget _results() {
    final byExam = <String, List<DbRow>>{};
    for (final r in results ?? const <DbRow>[]) {
      if (r['marks'] is num && ((r['max_marks'] as num?) ?? 0) > 0) byExam.putIfAbsent('${r['exam']}', () => []).add(r);
    }
    if (byExam.isEmpty) return const SizedBox.shrink();
    String newest(List<DbRow> l) => l.map((r) => '${r['updated_at'] ?? ''}').reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    final latest = (byExam.entries.toList()..sort((a, b) => newest(b.value).compareTo(newest(a.value)))).first;
    final got = latest.value.fold<num>(0, (t, r) => t + (r['marks'] as num)), outOf = latest.value.fold<num>(0, (t, r) => t + (r['max_marks'] as num));
    return ResultsCard(
      exam: latest.key,
      average: (got / outOf).toDouble(),
      sub: '${_n(got)} of ${_n(outOf)} · ${plural(latest.value.length, 'subject')}',
      rows: [for (final r in latest.value) ScoreRow('${r['subject']}', ((r['marks'] as num) / (r['max_marks'] as num)).toDouble())]..sort((a, b) => b.share.compareTo(a.share)),
      onMore: () => ParentShell.goTo(context, 'results'),
    );
  }

  static String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';


  // What's new for this child, newest kinds first; the strip over the film.
  List<AlertItem> _alerts(ParentState st, DbRow? next, String today) {
    void go(String tab) => ParentShell.goTo(context, tab);
    final fees = dues == null ? null : FeeView(dues!, today);
    final out = <AlertItem>[
      if (st.count('inbox') > 0)
        AlertItem(pic: 'speech-balloon', bold: st.count('inbox') == 1 ? '1 new message' : '${st.count('inbox')} new messages', rest: ' from school', onTap: () => go('messages')),
      if (fees != null && fees.overdue) AlertItem(pic: 'datesheet', bold: 'Fees overdue: ', rest: '${rupees(fees.dueTotal)} to pay', urgent: true, onTap: () => go('fees')),
      if (next != null && DateTime.parse('${next['exam_date']}').difference(DateTime.parse(today)).inDays <= 2)
        AlertItem(pic: 'datesheet', bold: '${next['subject']} exam ', rest: _inDays('${next['exam_date']}', today).toLowerCase(), urgent: true, onTap: () => openDatesheet(context, st)),
      if (st.count('results') > 0) AlertItem(pic: 'results', bold: 'New results', rest: ' for ${child.first}', onTap: () => go('results')),
      if (st.count('homework') > 0)
        AlertItem(pic: 'books', bold: st.count('homework') == 1 ? '1 new homework' : '${st.count('homework')} new homework', rest: ' for ${child.first}', onTap: () => go('homework')),
      if (st.count('notices') > 0)
        AlertItem(pic: 'loudspeaker', bold: st.count('notices') == 1 ? '1 new notice' : '${st.count('notices')} new notices', onTap: () => openNotices(context, st)),
      if (st.count('datesheet') > 0) AlertItem(pic: 'datesheet', bold: 'Datesheet updated', rest: ': see the exams', onTap: () => openDatesheet(context, st)),
    ];
    return out;
  }

  // Fees paid this year and the latest exam's score.
  List<RingData>? _rings() {
    if ((dues == null && !feesFailed) || results == null) return null;
    final billed = (dues ?? const <Due>[]).fold<num>(0, (t, d) => t + d.amount - d.concession);
    final paid = (dues ?? const <Due>[]).fold<num>(0, (t, d) => t + d.paid);
    // The exam with the newest marks
    final byExam = <String, List<DbRow>>{};
    for (final r in results!) {
      byExam.putIfAbsent('${r['exam']}', () => []).add(r);
    }
    String newest(List<DbRow> l) => l.map((r) => '${r['updated_at'] ?? ''}').reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    final latest = (byExam.entries.toList()..sort((a, b) => newest(b.value).compareTo(newest(a.value)))).firstOrNull;
    num got = 0, outOf = 0;
    for (final r in latest?.value ?? const <DbRow>[]) {
      final m = num.tryParse('${r['marks']}'), x = num.tryParse('${r['max_marks']}');
      if (m != null && x != null && x > 0) {
        got += m;
        outOf += x;
      }
    }
    // (Attendance has its own card below.)
    return [
      if (billed > 0) RingData(label: 'Fees paid', done: paid, total: billed, sub: '${rupees(paid)} of ${rupees(billed)}', onTap: () => ParentShell.goTo(context, 'fees')),
      if (outOf > 0) RingData(label: 'Results', done: got, total: outOf, sub: latest!.key, onTap: () => ParentShell.goTo(context, 'results')),
    ];
  }

  // This month: the share present, a bar by mark and a square for each day.
  Widget _attendance() {
    final list = days == null ? null : ([...days!]..sort((a, b) => '${a['day']}'.compareTo('${b['day']}')));
    int n(String s) => (list ?? const <DbRow>[]).where((d) => d['status'] == s).length;
    final m = list == null ? null : Marks(present: n('present'), late: n('late'), absent: n('absent'), leave: n('leave'));
    return AttendanceCard(
      title: '${child.first}’s attendance',
      marks: m,
      headline: m == null ? '' : 'Present ${m.here} of ${plural(m.marked, 'day')}',
      note: 'This month',
      days: [for (final d in list ?? const <DbRow>[]) '${d['status']}'],
      onMore: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChildAttendance(child: child, days: days))),
    );
  }

  String _inDays(String iso, String today) {
    final n = DateTime.parse(iso).difference(DateTime.parse(today)).inDays;
    return n <= 0 ? 'Today' : (n == 1 ? 'Tomorrow' : 'In $n days');
  }

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final today = localDay();
    final next = ((exams ?? const <DbRow>[]).where((d) => '${d['exam_date']}'.compareTo(today) >= 0).toList()..sort((a, b) => '${a['exam_date']}'.compareTo('${b['exam_date']}'))).firstOrNull;
    final phone = child.schoolPhone;

    return HeroHome(
      school: child.school,
      onRefresh: () async {
        await Future.wait([_load(), st.loadUnread()]);
      },
      account: AccountBubble(onTap: () => showParentAccount(context, st)),
      alerts: _alerts(st, next, today),
      card: _ChildCard(child: child, st: st, dues: dues, feesFailed: feesFailed, failed: failed, homework: homework, days: days),
      children: [
        if (failed.isNotEmpty)
          ErrorNote('Couldn’t refresh ${failed.join(', ')}. Some details may be out of date.', onRetry: _load),
        if (results != null || !failed.contains('results')) RingsCard(rings: _rings()),
        if (days != null || !failed.contains('attendance')) _attendance(),
        if (timetable != null || !failed.contains('timetable')) PeriodsCard(title: '${child.first}’s periods today', periods: _periods(), onMore: () => openDatesheet(context, st, 'timetable')),
        if ((exams != null || !failed.contains('exams')) && (calendar != null || !failed.contains('calendar'))) AgendaCard(
          items: exams == null || calendar == null
              ? null
              : ([
                  for (final d in exams!.where((d) => '${d['exam_date']}'.compareTo(today) >= 0))
                    AgendaItem(
                      date: '${d['exam_date']}',
                      title: '${d['subject']}',
                      kind: '${d['exam_name'] ?? ''}'.trim().isEmpty ? 'Exam' : '${d['exam_name']}',
                      color: C.danger,
                      onTap: () => openDatesheet(context, st),
                    ),
                  for (final it in calendar!.where((it) => it.last.compareTo(today) >= 0))
                    AgendaItem(
                      date: it.start.compareTo(today) < 0 ? today : it.start,
                      title: it.title,
                      kind: calKinds[it.kind]?.$1 ?? 'Event',
                      color: calKinds[it.kind]?.$2 ?? C.brand,
                      onTap: () => openCalendar(context, st),
                    ),
                ]..sort((a, b) => a.date.compareTo(b.date))),
          badge: st.count('datesheet'),
          onMore: () => openCalendar(context, st),
        ),
        if (results != null || !failed.contains('results')) _results(),
        if (notices != null || !failed.contains('notices')) NoticesList(notices: (notices ?? const <Notice>[]).take(3).toList(), loading: notices == null, badge: st.count('notices'), onTap: () => openNotices(context, st)),
        if (phone != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Tile(
              onTap: () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}')),
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(children: [
                const PicBadge('telephone'),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Call school', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                    const SizedBox(height: 2),
                    Text(phone, style: const TextStyle(fontSize: 13, color: C.text3)),
                  ]),
                ),
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [accent.value.light, C.brand])),
                  child: const Icon(Icons.call_rounded, color: Colors.white, size: 20),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

// The main card: the child (or a switch between children), today's mark,
// fees due now, then this month's attendance, homework and messages.
class _ChildCard extends StatelessWidget {
  const _ChildCard({required this.child, required this.st, required this.dues, required this.feesFailed, required this.failed, required this.homework, required this.days});
  final Child child;
  final ParentState st;
  final List<Due>? dues;
  final bool feesFailed;
  final Set<String> failed;
  final List<DbRow>? homework, days;

  @override
  Widget build(BuildContext context) {
    final today = localDay();
    final tomorrow = localDay(DateTime.now().add(const Duration(days: 1)));
    final kids = st.children ?? const <Child>[];
    final fees = dues == null ? null : FeeView(dues!, today);
    final marked = days ?? const <DbRow>[];
    final present = marked.where((d) => d['status'] == 'present' || d['status'] == 'late').length;
    final mark = days == null ? null : (marked.where((d) => d['day'] == today).firstOrNull?['status'] as String? ?? '');
    final toDo = (homework ?? const <DbRow>[]).where((h) => h['due_date'] != null && '${h['due_date']}'.compareTo(today) >= 0).toList();
    final dueSoon = toDo.where((h) => h['due_date'] == today || h['due_date'] == tomorrow).length;
    final due = fees != null && fees.dueTotal > 0;
    final next = fees?.next;
    final day = DateFormat('EEE, d MMM', 'en_IN').format(DateTime.now());
    final (markText, markDot) = switch (mark) {
      null => (failed.contains('attendance') ? 'Unavailable' : 'Loading…', const Color(0x80FFFFFF)),
      'present' => ('Present today', const Color(0xFFB5E26B)),
      'late' => ('Late today', const Color(0xFFFFC857)),
      'absent' => ('Absent today', const Color(0xFFFF8A7A)),
      'leave' => ('On leave today', const Color(0xFFC9CCE8)),
      _ => ('Not marked yet', const Color(0x80FFFFFF)),
    };

    return IndigoCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (kids.length > 1)
          SizedBox(
            height: 34,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final k in kids) _KidChip(kid: k, on: k.id == child.id, badge: k.id == child.id ? 0 : st.total(k.id), onTap: () => st.pick(k.id)),
            ]),
          )
        else
          Row(children: [
            Expanded(child: Text(greeting(), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
            Text(day, style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500)),
          ]),
        const SizedBox(height: 16),
        Row(children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.5)),
            child: Photo(student: child.student, size: 52),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(child.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
              const SizedBox(height: 2),
              Text(
                [st.classText(child), if (child.student.admissionNo != null) '#${child.student.admissionNo}'].where((x) => x.isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xEBFFFFFF), fontSize: 13),
              ),
              if (mark != null) ...[
                const SizedBox(height: 6),
                Row(children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: markDot, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(markText, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ]),
              ],
            ]),
          ),
        ]),
        if (feesFailed) const Text('Fees unavailable', style: TextStyle(color: Colors.white)),
        if (!feesFailed) ...[
          const SizedBox(height: 18),
          BigStat(
            label: fees == null ? 'Fees' : (due ? (fees.overdue ? 'Fees overdue' : 'Fees due now') : 'Fees due now'),
            value: fees?.dueTotal,
            format: rupees,
            sub: fees == null ? '' : (next != null ? 'Next ${rupees(next.balance)} on ${shortDay(next.dueDate)}' : (due ? '' : 'All paid')),
            onTap: () => ParentShell.goTo(context, 'fees'),
          ),
        ],
        const SizedBox(height: 16),
        Row(children: [
          if (days != null || !failed.contains('attendance')) Expanded(
            child: MiniStat(
              label: 'Attendance',
              value: days == null ? null : (marked.isEmpty ? 0 : (present * 100 / marked.length).round()),
              format: (v) => marked.isEmpty ? '–' : '$v%',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChildAttendance(child: child, days: days))),
            ),
          ),
          const SizedBox(width: 8),
          if (homework != null || !failed.contains('homework')) Expanded(
            child: MiniStat(label: 'Homework', value: homework == null ? null : toDo.length, format: count, alert: dueSoon > 0 || st.count('homework') > 0, onTap: () => ParentShell.goTo(context, 'homework')),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: MiniStat(label: 'Messages', value: st.count('inbox'), format: (v) => v == 0 ? 'None new' : '$v new', alert: st.count('inbox') > 0, onTap: () => ParentShell.goTo(context, 'messages')),
          ),
        ]),
      ]),
    );
  }
}

// One child in the switch at the top of the card (more than one child).
class _KidChip extends StatelessWidget {
  const _KidChip({required this.kid, required this.on, required this.badge, required this.onTap});
  final Child kid;
  final bool on;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Material(
      color: on ? Colors.white : Colors.white.withValues(alpha: 0.1),
      shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: on ? 1 : 0.18))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Photo(student: kid.student, size: 26),
            const SizedBox(width: 7),
            Text(kid.first, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? C.brand : Colors.white)),
            if (badge > 0)
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: C.danger, borderRadius: BorderRadius.circular(999)),
                child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
      ),
    ),
  );
}

// The next exam, and the next thing on the school calendar, side by side.
// ------------------------------------------------------------ attendance ---

// This month: a dot for each marked day, and the totals.
class ChildAttendance extends StatelessWidget {
  const ChildAttendance({super.key, required this.child, required this.days});
  final Child child;
  final List<DbRow>? days;

  static const _colors = {'present': C.feePaid, 'late': C.feeDue, 'absent': C.feeOverdue, 'leave': Color(0xFFB9BCD0)};

  @override
  Widget build(BuildContext context) {
    final list = days ?? const <DbRow>[];
    int n(String s) => list.where((d) => d['status'] == s).length;
    final present = n('present') + n('late');
    return Scaffold(
      appBar: AppBar(title: Text('${child.first}’s attendance')),
      body: list.isEmpty
          ? const EmptyNote('No attendance this month yet. Each day shows here once the class teacher marks it.')
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Tile(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        DateFormat('MMMM yyyy', 'en_IN').format(DateTime.now()),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2),
                      ),
                      const SizedBox(height: 6),
                      Text('Present $present of ${plural(list.length, 'day')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      Text(
                        [if (n('absent') > 0) '${n('absent')} absent', if (n('late') > 0) '${n('late')} late', if (n('leave') > 0) '${n('leave')} on leave'].join(' · '),
                        style: const TextStyle(color: C.text3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Tile(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < list.length; i++) ...[
                        if (i > 0) const Divider(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(color: _colors[list[i]['status']] ?? C.border, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(shortDay('${list[i]['day']}', 'EEE, d MMM'))),
                              Text(markText[list[i]['status']] ?? '${list[i]['status']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// --------------------------------------------------------------- notices ---

void openNotices(BuildContext context, ParentState st) {
  st.enter('notices');
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ParentScope(state: st, child: const ParentNotices()),
    ),
  );
}

// The school's notices for parents, read only (the database picks them).
class ParentNotices extends StatefulWidget {
  const ParentNotices({super.key});

  @override
  State<ParentNotices> createState() => _ParentNoticesState();
}

class _ParentNoticesState extends State<ParentNotices> {
  List<Notice>? notices;
  Map<String, String> urls = {};
  String? error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (notices == null && error == null) _load();
  }

  Future<void> _load() async {
    final child = ParentScope.of(context).child!;
    setState(() => error = null);
    try {
      final list = await listNotices(child.schoolId);
      if (!mounted) return;
      setState(() => notices = list);
      final got = await noticeImageUrls([
        for (final n in list)
          if (n.showsImage) n.imagePath!,
      ]);
      if (mounted) setState(() => urls = got);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load notices. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = ParentScope.of(context).child!;
    final list = notices;
    return Scaffold(
      appBar: AppBar(title: const Text('Notices')),
      body: error != null && list == null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: _load),
            )
          : list == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : RefreshIndicator(
              onRefresh: _load,
              child: list.isEmpty
                  ? ListView(children: const [EmptyNote('No notices yet. News and circulars from the school show up here.')])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => NoticeCard(
                        notice: list[i],
                        image: urls[list[i].imagePath],
                        onLetter: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => LetterScreen(school: child.school, notice: list[i]),
                          ),
                        ),
                      ),
                    ),
            ),
    );
  }
}
