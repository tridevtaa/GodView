import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/home_facts.dart';
import '../widgets/common.dart';
import '../widgets/customise_home.dart';
import '../widgets/card_shapes.dart' show cardHue;
import '../widgets/fact_card.dart';
import '../widgets/home_art.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import '../widgets/home_more.dart';
import '../data/api.dart';
import 'ai_employee.dart' show askHerName, openWhatsApp;
import '../data/models.dart';
import 'account.dart';
import 'checkin.dart';
import 'fees.dart' show short;
import 'demi.dart';
import '../data/demi_asks.dart';
import '../data/widget_sync.dart';
import '../theme.dart';
import 'student_profile.dart';
import 'home_cards.dart';
import 'home_details.dart';
import 'notices.dart';
import 'planner.dart';
import 'shell.dart';

// Home: the school film at the top, a strip of what's waiting on this person
// over its bottom edge, the day's key numbers on a card just under it, rings
// for how far along things are, then the day's cards, each rising in after
// the one above.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return _HomeBody(key: ValueKey('home-${app.school.id}-${app.session?.id}'), app: app);
  }
}

class _HomeBody extends StatefulWidget {
  const _HomeBody({super.key, required this.app});
  final AppState app;

  @override
  State<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends State<_HomeBody> with CustomisableHome {
  List<DbRow>? classesToday; // leads: every class's attendance today
  int? myMarked; // a class teacher: their students marked today
  Map<String, String>? myMarks; // a class teacher: today's marks they can see, by student
  (String, Set<String>)? exam; // the latest exam, and who has marks in it
  bool examLoaded = false;
  DbRow? feeSum;
  bool feesLoaded = false;
  List<DbRow>? homework;
  List<Notice>? notices;
  List<DbRow>? timetable;
  List<DbRow>? results;
  late final details = StaffDetails(app, _set);
  bool resultsFailed = false;
  (num, num, List<num>, List<num>)? collected; // this month, last month by the same day, and each one's running total by day
  Map<String, num>? methodsToday;
  bool collectionFailed = false;
  List<DayAmount>? week; // fees collected each of the last seven days

  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    _load();
    details.load();
    loadLayout();
  }

  @override
  String get layoutScope => 'home:cards:${app.school.id}:${app.role}';
  @override
  String get layoutAccount => app.email;

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  Future<void> _load() async {
    final session = app.session;
    final today = localDay();
    await Future.wait([
      if (session != null && app.seesAttendance && app.leads)
        attendanceOverview(session.id, today).then((r) => _set(() => classesToday = r), onError: (_) => _set(() => classesToday = const [])),
      if (session != null && app.seesAttendance && !app.leads)
        loadAttendance(session.id, today).then((r) => _set(() {
          final mine = _myClass;
          myMarks = {for (final m in r) '${m['student_id']}': '${m['status']}'};
          myMarked = r.where((m) => mine.contains(m['student_id'])).length;
        }), onError: (_) => _set(() {
          myMarks = const {};
          myMarked = 0;
        })),
      if (session != null && app.seesResults)
        latestExam(session.id).then((r) => _set(() {
          exam = r;
          examLoaded = true;
        }), onError: (_) => _set(() => examLoaded = true)),
      if (session != null && app.seesFees)
        feeSessionSummary(session.id).then((r) => _set(() {
          feeSum = r;
          feesLoaded = true;
        }), onError: (_) => _set(() => feesLoaded = true)),
      if (session != null && (app.givesHomework || app.role == 'principal'))
        listHomework(app.school.id, session.id).then((r) => _set(() => homework = r), onError: (_) => _set(() => homework = const [])),
      if (app.seesNotices) listNotices(app.school.id).then((r) => _set(() => notices = r), onError: (_) => _set(() => notices = const [])),
      if (session != null && app.classroom)
        listTimetable(app.school.id, session.id).then((r) => _set(() => timetable = r), onError: (_) => _set(() => timetable = const [])),
      if (session != null && app.seesResults) sessionResults(session.id).then((r) => _set(() {
        results = r;
        resultsFailed = false;
      }), onError: (_) => _set(() => resultsFailed = true)),
      if (app.seesFees) _loadWeek(),
    ]);
    loaded = true;
    _syncWidget();
    if (mounted) unawaited(askHerName(context, app));
  }

  bool loaded = false; // once, so the widget never shows a half-loaded Home

  // The home screen widget: today's attendance, and the figures that matter
  // most to this person.
  void _syncWidget() {
    if (!mounted) return;
    final rows = app.seesAttendance ? _markRows() : null;
    final all = rows?.fold(const Marks(), (t, r) => t + r.marks);
    final marked = rows == null ? null : '${rows.where((r) => r.marks.complete).length}/${rows.length}';
    final today = week?.lastOrNull?.amount;
    final due = feeSum?['due_now'] as num?;
    final periods = _periods()?.length;
    WidgetSync.save(
      title: app.school.name,
      ringLabel: 'Present today',
      // Students present out of all of them (or all in their classes).
      ring: all == null || all.marked == 0 ? null : all.here / (all.marked + all.unmarked),
      ringText: all == null ? '' : '${all.here}/${all.marked + all.unmarked}',
      color: C.brand.toARGB32(),
      stats: [
        if (app.seesFees && today != null) WidgetStat('Collected today', rupees(today), 'fees'),
        if (app.seesFees && due != null) WidgetStat('Due now', short(due), 'fees'),
        if (app.leads && marked != null) WidgetStat('Classes marked', marked, 'attendance'),
        if (periods != null && periods > 0) WidgetStat('Periods today', '$periods', 'timetable'),
        if (app.classroom) WidgetStat('Messages waiting', '${app.inboxCount}', 'inbox'),
      ].take(3).toList(),
    );
    WidgetSync.link(schoolId: app.school.id);
    WidgetSync.images(app.school.raw);
  }

  Future<void> _loadWeek() async {
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final lastMonth = DateTime(now.year, now.month - 1);
    final lastMonthDays = DateTime(now.year, now.month, 0).day;
    final comparisonDay = now.day < lastMonthDays ? now.day : lastMonthDays;
    try {
      final got = await feeCollection(app.school.id, localDay(lastMonth), localDay(now));
      final by = <String, num>{};
      for (final p in got) {
        by['${p['paid_on']}'] = (by['${p['paid_on']}'] ?? 0) + ((p['amount'] as num?) ?? 0);
      }
      final methods = <String, num>{};
      final today = localDay(now);
      for (final payment in got.where((row) => row['paid_on'] == today)) {
        final method = payment['method'] as String? ?? 'other';
        methods[method] = (methods[method] ?? 0) + ((payment['amount'] as num?) ?? 0);
      }
      final monthStart = localDay(DateTime(now.year, now.month));
      final lastCutoff = localDay(DateTime(lastMonth.year, lastMonth.month, comparisonDay));
      final current = by.entries.where((entry) => entry.key.compareTo(monthStart) >= 0).fold<num>(0, (total, entry) => total + entry.value);
      final previous = by.entries.where((entry) => entry.key.compareTo(lastCutoff) <= 0).fold<num>(0, (total, entry) => total + entry.value);
      List<num> running(DateTime month, int days) {
        num t = 0;
        return [for (var i = 0; i < days; i++) t += by[localDay(DateTime(month.year, month.month, i + 1))] ?? 0];
      }

      _set(() {
        methodsToday = methods;
        week = [for (final d in days) DayAmount(d, by[localDay(d)] ?? 0)];
        collected = (current, previous, running(DateTime(now.year, now.month), now.day), running(lastMonth, lastMonthDays));
        collectionFailed = false;
      });
    } catch (_) {
      _set(() => collectionFailed = true);
    }
  }

  // Today's periods: the ones they teach, or else their class's.
  List<Period>? _periods() {
    final rows = timetable;
    if (rows == null) return null;
    final day = DateTime.now().weekday;
    if (day == DateTime.sunday) return const [];
    final today = rows.where((r) => r['day_of_week'] == day).toList()..sort((a, b) => ((a['period_no'] as num?) ?? 0).compareTo((b['period_no'] as num?) ?? 0));
    final mine = today.where((r) => '${r['teacher_email'] ?? ''}'.toLowerCase() == app.email).toList();
    if (mine.isNotEmpty) return [for (final r in mine) Period((r['period_no'] as num).toInt(), '${r['subject']}', app.classText('${r['class']}', r['section'] as String?))];
    final c = app.classTeacherOf.firstOrNull;
    if (c == null) return const [];
    return [
      for (final r in today)
        if (r['class'] == c['class'] && '${r['section'] ?? ''}' == '${c['section'] ?? ''}') Period((r['period_no'] as num).toInt(), '${r['subject']}', app.classText('${r['class']}', r['section'] as String?)),
    ];
  }

  // A class teacher's own students (ids), for their class's attendance.
  Set<String> get _myClass => {
    for (final s in app.students ?? const <Student>[])
      if (s.active && app.classTeacherOf.any((c) => c['class'] == s.klass && ('${c['section'] ?? ''}'.isEmpty || c['section'] == s.section))) s.id,
  };

  List<AlertItem> _alerts() {
    final out = <AlertItem>[];
    final n = app.inboxCount;
    if (app.classroom && n > 0) {
      out.add(AlertItem(pic: 'speech-balloon', bold: n == 1 ? '1 parent' : '$n parents', rest: ' waiting on a reply', onTap: () => Shell.goTo(context, 'messages')));
    }
    if (app.waCount > 0) {
      out.add(AlertItem(pic: 'speech-balloon', bold: '${app.waCount} WhatsApp ${app.waCount == 1 ? 'message' : 'messages'}', rest: ' to answer', onTap: () => openWhatsApp(context, app)));
    }
    final sunday = DateTime.now().weekday == DateTime.sunday;
    if (!sunday && app.seesAttendance) {
      void open() => Shell.goTo(context, 'academics', 'attendance');
      final rows = classesToday;
      if (app.leads && rows != null) {
        final left = rows.where((r) => ((r['students'] as num?) ?? 0) > 0 && ((r['unmarked'] as num?) ?? 0) > 0).length;
        if (left > 0) out.add(AlertItem(pic: 'attendance', bold: left == 1 ? '1 class' : '$left classes', rest: ' still to mark attendance today', onTap: open));
      } else if (!app.leads && myMarked == 0 && _myClass.isNotEmpty) {
        final c = app.classTeacherOf.first;
        out.add(AlertItem(pic: 'attendance', bold: 'Attendance', rest: ' for ${app.classText('${c['class']}', c['section'] as String?)} isn’t marked yet', urgent: DateTime.now().hour >= 11, onTap: open));
      }
    }
    final since = DateTime.now().subtract(const Duration(hours: 24));
    for (final x in (notices ?? const <Notice>[]).where((x) => x.createdBy != app.email && (DateTime.tryParse(x.createdAt)?.isAfter(since) ?? false)).take(2)) {
      out.add(AlertItem(
        pic: 'loudspeaker',
        bold: 'New notice: ',
        rest: x.title,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen()))),
      ));
    }
    return out;
  }

  // Today's attendance: the whole school for those who see every class, a
  // class teacher's own class(es) otherwise. Nothing on Sundays.
  // Today's marks by class: every class for leads, a class teacher's own
  // otherwise. Null while loading.
  List<MarkRow>? _markRows() {
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    if (app.leads) {
      final list = classesToday;
      if (list == null) return null;
      return [
        for (final c in list.where((c) => n(c['students']) > 0))
          MarkRow(
            app.classText('${c['class']}', c['section'] as String?),
            Marks(present: n(c['present']), late: n(c['late']), absent: n(c['absent']), leave: n(c['on_leave']), unmarked: n(c['unmarked'])),
          ),
      ];
    }
    final marks = myMarks;
    if (marks == null) return null;
    final byClass = <String, List<String?>>{};
    for (final st in (app.students ?? const <Student>[]).where((s) => _myClass.contains(s.id))) {
      byClass.putIfAbsent(app.classText(st.klass, st.section), () => []).add(marks[st.id]);
    }
    Marks count(List<String?> l) => Marks(
      present: l.where((x) => x == 'present').length,
      late: l.where((x) => x == 'late').length,
      absent: l.where((x) => x == 'absent').length,
      leave: l.where((x) => x == 'leave').length,
      unmarked: l.where((x) => x == null).length,
    );
    return [for (final e in byClass.entries) MarkRow(e.key, count(e.value))];
  }

  Widget _attendance() {
    if (!app.seesAttendance || app.session == null ) return const FactCard(Fact.none('Attendance not marked yet'));
    void open() => Shell.goTo(context, 'academics', 'attendance');
    if (DateTime.now().weekday == DateTime.sunday) return FactCard(const Fact.none('School’s closed today: Sunday'), onTap: open);
    final rows = _markRows();
    if (rows == null) return const AttendanceCard(marks: null, headline: '');
    final all = rows.fold(const Marks(), (t, r) => t + r.marks);
    if (app.leads) {
      return AttendanceCard(
        marks: all,
        headline: all.marked == 0 ? 'Attendance not marked yet' : '${all.here} of ${all.marked} present',
        classes: rows,
        onMore: open,
      );
    }
    return AttendanceCard(
      marks: all,
      headline: all.marked == 0 ? 'Attendance not marked yet' : '${all.here} of ${all.marked} present',
      waitingNote: 'Tap to mark the register',
      classes: rows,
      onMore: open,
    );
  }

  // Null while something they'd see is still loading.
  List<Goal>? _goals() {
    final today = localDay();
    final active = (app.students ?? const <Student>[]).where((s) => s.active).toList();
    if (app.students == null) return null;
    // (Attendance has its own card below.)
    Goal? hw, res, fees;
    if (app.givesHomework && app.session != null) {
      final list = homework;
      if (list == null) return null;
      final classes = {for (final s in active) '${s.klass}|${s.section ?? ''}'};
      final given = {
        for (final h in list)
          if (localDay(DateTime.tryParse('${h['created_at']}')?.toLocal()) == today)
            for (final c in classes)
              if (c.split('|').first == '${h['class']}' && (h['section'] == null || c.split('|').last == '${h['section']}')) c,
      };
      if (classes.isNotEmpty) hw = Goal(label: 'Homework', done: given.length, total: classes.length, sub: '${given.length} of ${classes.length} classes today', onTap: () => Shell.goTo(context, 'academics', 'homework'));
    }
    if (app.seesResults && app.session != null) {
      if (!examLoaded) return null;
      final e = exam;
      if (e != null && active.isNotEmpty) {
        final done = active.where((s) => e.$2.contains(s.id)).length;
        res = Goal(label: 'Results', done: done, total: active.length, sub: '${e.$1} entered', onTap: () => Shell.goTo(context, 'academics', 'results'));
      }
    }
    if (app.seesFees && app.session != null) {
      if (!feesLoaded) return null;
      final billed = (feeSum?['billed'] as num?) ?? 0, collected = (feeSum?['collected'] as num?) ?? 0;
      if (billed > 0) fees = Goal(label: 'Fees', done: collected, total: billed, sub: '${short(collected)} of ${short(billed)}', onTap: () => Shell.goTo(context, 'fees'));
    }
    return [if (app.leads) fees else hw, res, if (app.leads) hw else fees].whereType<Goal>().take(3).toList();
  }

  // Premium schools: a pull past Home's left edge brings Demi in from
  // the left (the tabs carry on to the right).

  void _openDemi({bool fromLeft = false}) => openDemi(
    context,
    schoolId: app.school.id,
    name: app.displayName,
    pages: demiPages(app),
    asks: demiAsks(app.role, fees: app.seesFees),
    facts: app.isAdmin || app.role == 'principal' ? demiFacts(app, classesToday: classesToday) : const {},
    fromLeft: fromLeft,
    onAct: (type, target, _) {
      if (!mounted) return;
      if (type == 'student') {
        final t = target.toLowerCase().trim();
        final all = app.students ?? const <Student>[];
        final s = all.where((s) => s.name.toLowerCase() == t).firstOrNull ?? all.where((s) => s.name.toLowerCase().contains(t) || t.contains(s.name.toLowerCase())).firstOrNull;
        if (s != null) Shell.nav(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app)));
        return;
      }
      switch (target) {
        case 'students' || 'fees':
          Shell.goTo(context, target);
        case 'requests':
          Shell.goTo(context, 'messages');
        case 'attendance' || 'homework':
          Shell.goTo(context, 'academics', target);
        case 'marks' || 'results':
          Shell.goTo(context, 'academics', 'results');
        case 'calendar' || 'timetable' || 'datesheet':
          openPlanner(context, app, target);
        case 'notices':
          Shell.nav(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    Shell.setLeftEdge(context, app.hasDemi ? () => _openDemi(fromLeft: true) : null);
    if (loaded) WidgetsBinding.instance.addPostFrameCallback((_) => _syncWidget());
    return _home();
  }

  // Every card this person can have, in the recommended order.
  List<HomeEntry> _cards() {
    final own = details.cards(context, results: results, resultsFailed: resultsFailed, marksToday: myMarks, classesToday: classesToday, homework: homework, timetable: timetable, daily: collected?.$3, dailyFailed: collectionFailed);
    final rings = app.seesFees || app.seesResults || app.givesHomework;
    return [
      if (rings) (key: 'rings', label: 'Progress', card: ProgressCard(goals: _goals())),
      if (app.seesAttendance) (key: 'attendance', label: 'Attendance today', card: _attendance()),
      ?own['schools'],
      ?own['attendance-trend'],
      if (app.classroom) (key: 'periods', label: 'Today’s periods', card: _periodsCard()),
      ?own['week'],
      ?own['absent-today'],
      ?own['absentees'],
      if (!app.leads && app.givesHomework) (key: 'hw', label: 'Homework due tomorrow', card: _homework()),
      ?own['handed-in'],
      ?own['followups'],
      ?own['admission-tests'],
      ?own['admitted'],
      ?own['visitors'],
      ?own['teaching'],
      ?own['class-marks'],
      ?own['subject-marks'],
      ?own['support'],
      ?own['improvement'],
      ?own['spread'],
      ?own['exams'],
      ?own['syllabus'],
      ?own['awards'],
      ?own['marks'],
      if (app.seesFees) ...[
        (key: 'fees-month', label: 'Collected this month', card: _month()),
        (key: 'fees-week', label: 'Fees this week', card: _week()),
        (key: 'payments', label: 'Payments today', card: _payments()),
      ],
      ?own['upi'],
      ?own['fees-ageing'],
      ?own['class-fees'],
      ?own['latest-payments'],
      ?own['due-soon'],
      ?own['fee-days'],
      ?own['transport-dues'],
      ?own['concessions'],
      ?own['cancelled'],
      ?own['funnel'],
      ?own['seats'],
      ?own['strength'],
      ?own['certs'],
      ?own['fleet'],
      ?own['approvals'],
      ?own['records'],
      if (details.showsStaff) (key: 'staff', label: 'Staff today', card: StaffTodayTile(key: ValueKey('staff-${app.school.id}'), app: app, onChanged: details.load)),
      ?own['punctual'],
      (key: 'coming', label: 'Coming up', card: PlannerTiles(key: ValueKey('planner-${app.school.id}-${app.session?.id}'), app: app)),
      if (app.seesNotices) (key: 'notices', label: 'Notices', card: _notices()),
      if (app.leads ? app.level('students') >= 1 : true) (key: 'birthdays', label: 'Birthdays', card: BirthdaysTile(app: app)),
    ];
  }

  Widget _periodsCard() {
    final list = _periods();
    return FactCard(
      list == null
          ? null
          : list.isEmpty
          ? const Fact.none('No periods today', [], StepsArt(6, 0))
          : Fact('${list.length}', list.length == 1 ? 'lesson' : 'lessons', [for (final p in list.take(4)) row('${p.no}. ${p.subject}', p.sub)], StepsArt(list.length, list.length)),
      onTap: () => openPlanner(context, app, 'timetable'),
    );
  }

  Widget _homework() => FactCard(
    homework == null ? null : homeworkDue([for (final h in homework!) (due: h['due_date'] as String?, label: '${h['subject'] ?? 'Homework'}', klass: app.classText('${h['class']}', h['section'] as String?))], DateTime.now()),
    onTap: () => Shell.goTo(context, 'academics', 'homework'),
  );

  // This month's fees, beside last month's by the same day.
  Widget _month() => FactCard(
    collected == null ? null : Fact(short(collected!.$1), 'in ${DateFormat('MMMM').format(DateTime.now())}', [row('This time last month', short(collected!.$2))]),
    failed: collectionFailed ? 'this month’s fees' : null,
    onTap: () => Shell.goTo(context, 'fees'),
    child: collected == null ? null : MonthLine(now: collected!.$3, last: collected!.$4, color: cardHue.main),
  );

  Widget _week() {
    final days = week, total = days?.fold<num>(0, (t, d) => t + d.amount) ?? 0;
    final art = BarsArt([for (final d in days ?? const <DayAmount>[]) d.amount], [for (final d in days ?? const <DayAmount>[]) 'MTWTFSS'[d.day.weekday - 1]], 6);
    return FactCard(
      days == null
          ? null
          : total == 0
          ? Fact.none('No fees in the last 7 days', const [], art)
          : Fact(rupees(total), 'in 7 days', const [], art),
      failed: collectionFailed ? 'this week’s fees' : null,
      onTap: () => Shell.goTo(context, 'fees'),
    );
  }

  Widget _payments() {
    final list = methodsToday?.entries.toList()?..sort((a, b) => b.value.compareTo(a.value));
    return FactCard(
      list == null ? null : paidToday([for (final e in list) (methodLabel[e.key] ?? 'Other', e.value)], rupees),
      failed: collectionFailed ? 'today’s payments' : null,
      onTap: () => Shell.goTo(context, 'fees'),
    );
  }

  Widget _notices() => NoticesCard(
    notices: notices,
    onTap: () async {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
      _load();
    },
  );

  Widget _home() {
    return HeroHome(
      school: app.school.raw,
      onRefresh: () async {
        await Future.wait([app.load(), _load(), details.load(), loadLayout()]);
      },
      alerts: _alerts(),
      demi: app.hasDemi ? _openDemi : null,
      account: AccountBubble(
        initials: initials(app.displayName),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const AccountScreen()))),
      ),
      card: _TodayCard(key: ValueKey('today-${app.school.id}'), app: app),
      children: [
        if (app.error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorNote(app.error!, onRetry: app.load)),
        if (app.role != 'owner') CheckInCard(key: ValueKey('checkin-${app.school.id}'), schoolId: app.school.id),
        ...homeCards(_cards()),
      ],
    );
  }
}

// The card under the film: the greeting, then what matters most to this
// person today. For the office, the money: collected today, due now and who
// is overdue; for teachers, their students and classes.
class _TodayCard extends StatefulWidget {
  const _TodayCard({super.key, required this.app});
  final AppState app;

  @override
  State<_TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<_TodayCard> {
  List<DbRow>? paidToday;
  List<Student>? seen; // the student list the payments were loaded with

  Future<void> _load() async {
    final today = localDay();
    try {
      final got = await feeCollection(widget.app.school.id, today, today);
      if (mounted) setState(() => paidToday = got);
    } catch (_) {
      if (mounted) setState(() => paidToday = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    // A pull to refresh brings a new student list; fetch today's payments again.
    if (app.seesFees && app.students != null && !identical(seen, app.students)) {
      seen = app.students;
      _load();
    }
    final students = app.students;
    final active = students?.where((s) => s.active).toList() ?? [];
    final classes = {for (final s in active) '${s.klass}|${s.section ?? ''}'}.length;
    final fees = app.seesFees ? active.where((s) => s.fees != null).toList() : const <Student>[];
    final dueNow = fees.fold<num>(0, (t, s) => t + s.fees!.dueNow);
    final overdue = fees.where((s) => s.fees!.status == 'overdue').length;
    final collected = paidToday?.fold<num>(0, (t, p) => t + ((p['amount'] as num?) ?? 0));
    final first = app.displayName.split(' ').first;
    final day = DateFormat('EEE, d MMM', 'en_IN').format(DateTime.now());
    void go(String tab) => Shell.goTo(context, tab);

    return IndigoCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      first.contains('@') ? greeting() : '${greeting()}, $first',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(day, style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500)),
                ]),
                const SizedBox(height: 16),
                if (app.seesFees) ...[
                  BigStat(
                    label: 'Collected today',
                    value: collected,
                    format: rupees,
                    sub: paidToday == null ? '' : (paidToday!.isEmpty ? 'No payments yet' : plural(paidToday!.length, 'payment')),
                    onTap: () => go('fees'),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: MiniStat(label: 'Due now', value: students == null ? null : dueNow, format: rupees, onTap: () => go('fees'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MiniStat(label: 'Overdue', value: students == null ? null : overdue, format: count, alert: overdue > 0, onTap: () => go('fees')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: MiniStat(label: 'Students', value: students == null ? null : active.length, format: count, onTap: () => go('students'))),
                  ]),
                ] else
                  BigStat(
                    label: app.leads ? 'Students' : 'My students',
                    value: students == null ? null : active.length,
                    format: count,
                    sub: students == null ? '' : plural(classes, 'class', 'classes'),
                    onTap: () => go('students'),
                  ),
              ]),
    );
  }
}
