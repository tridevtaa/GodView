import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import '../data/api.dart';
import '../data/models.dart';
import 'account.dart';
import 'checkin.dart';
import 'fees.dart' show short;
import 'home_cards.dart';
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

class _HomeBodyState extends State<_HomeBody> {
  List<DbRow>? classesToday; // leads: every class's attendance today
  int? myMarked; // a class teacher: their students marked today
  (String, Set<String>)? exam; // the latest exam, and who has marks in it
  bool examLoaded = false;
  DbRow? feeSum;
  bool feesLoaded = false;
  List<DbRow>? homework;
  List<Notice>? notices;

  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    _load();
  }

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
        loadAttendance(session.id, today).then((r) => _set(() => myMarked = r.where((m) => _myClass.contains(m['student_id'])).length), onError: (_) => _set(() => myMarked = 0)),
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
      if (session != null && app.givesHomework)
        listHomework(app.school.id, session.id).then((r) => _set(() => homework = r), onError: (_) => _set(() => homework = const [])),
      if (app.seesNotices) listNotices(app.school.id).then((r) => _set(() => notices = r), onError: (_) => _set(() => notices = const [])),
    ]);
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

  // Null while something they'd see is still loading.
  List<RingData>? _rings() {
    final today = localDay();
    final active = (app.students ?? const <Student>[]).where((s) => s.active).toList();
    if (app.students == null) return null;
    RingData? att, hw, res, fees;
    if (app.seesAttendance && app.session != null) {
      void open() => Shell.goTo(context, 'academics', 'attendance');
      if (app.leads) {
        final rows = classesToday;
        if (rows == null) return null;
        final withKids = rows.where((r) => ((r['students'] as num?) ?? 0) > 0).toList();
        final done = withKids.where((r) => ((r['unmarked'] as num?) ?? 0) == 0).length;
        if (withKids.isNotEmpty) att = RingData(label: 'Attendance', done: done, total: withKids.length, center: '$done/${withKids.length}', sub: 'classes marked', onTap: open);
      } else {
        final mine = _myClass.length;
        if (myMarked == null) return null;
        if (mine > 0) att = RingData(label: 'Attendance', done: myMarked!, total: mine, center: '$myMarked/$mine', sub: 'marked today', onTap: open);
      }
    }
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
      if (classes.isNotEmpty) hw = RingData(label: 'Homework', done: given.length, total: classes.length, center: '${given.length}/${classes.length}', sub: 'classes today', onTap: () => Shell.goTo(context, 'academics', 'homework'));
    }
    if (app.seesResults && app.session != null) {
      if (!examLoaded) return null;
      final e = exam;
      if (e != null && active.isNotEmpty) {
        final done = active.where((s) => e.$2.contains(s.id)).length;
        final frac = '$done/${active.length}';
        res = RingData(label: 'Results', done: done, total: active.length, center: frac.length <= 5 ? frac : null, sub: '${e.$1} entered', onTap: () => Shell.goTo(context, 'academics', 'results'));
      }
    }
    if (app.seesFees && app.session != null) {
      if (!feesLoaded) return null;
      final billed = (feeSum?['billed'] as num?) ?? 0, collected = (feeSum?['collected'] as num?) ?? 0;
      if (billed > 0) fees = RingData(label: 'Fees', done: collected, total: billed, sub: '${short(collected)} of ${short(billed)}', onTap: () => Shell.goTo(context, 'fees'));
    }
    return [att, if (app.leads) fees else hw, res, if (app.leads) hw else fees].whereType<RingData>().take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    return HeroHome(
      school: app.school.raw,
      onRefresh: () async {
        await Future.wait([app.load(), _load()]);
      },
      alerts: _alerts(),
      account: AccountBubble(
        initials: initials(app.displayName),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const AccountScreen()))),
      ),
      card: _TodayCard(key: ValueKey('today-${app.school.id}'), app: app),
      children: [
        if (app.error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorNote(app.error!, onRetry: app.load)),
        if (app.role != 'owner') CheckInCard(key: ValueKey('checkin-${app.school.id}'), schoolId: app.school.id),
        RingsCard(rings: _rings()),
        PlannerTiles(key: ValueKey('planner-${app.school.id}-${app.session?.id}'), app: app),
        if (app.level('staff') >= 1) StaffTodayTile(key: ValueKey('staff-${app.school.id}'), app: app),
        BirthdaysTile(app: app),
        if (app.seesNotices) Padding(padding: const EdgeInsets.only(top: 12), child: _LatestNotices(key: ValueKey(app.school.id), app: app)),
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

// The newest notices (pinned first), with the way to the noticeboard.
class _LatestNotices extends StatefulWidget {
  const _LatestNotices({super.key, required this.app});
  final AppState app;

  @override
  State<_LatestNotices> createState() => _LatestNoticesState();
}

class _LatestNoticesState extends State<_LatestNotices> {
  List<Notice>? notices;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await listNotices(widget.app.school.id);
      if (mounted) setState(() => notices = got);
    } catch (_) {
      if (mounted) setState(() => notices = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final top = (notices ?? const <Notice>[]).take(3).toList();
    return Tile(
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
        _load();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Pic('loudspeaker', size: 38),
          const SizedBox(width: 12),
          const Expanded(child: Text('Notices', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          Text(app.postsNotices ? 'See all or post' : 'See all', style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13)),
          Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
        ]),
        if (notices != null && top.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 10), child: Text('Nothing posted yet.', style: TextStyle(color: C.text3))),
        for (final n in top)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 24,
                height: 20,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Icon(n.pinned ? Icons.push_pin_rounded : Icons.circle, size: n.pinned ? 15 : 7, color: n.pinned ? C.brand : C.text3),
                ),
              ),
              Expanded(child: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, height: 1.3))),
              const SizedBox(width: 10),
              Text(noticeWhen(n.createdAt), style: const TextStyle(fontSize: 12.5, color: C.text3)),
            ]),
          ),
      ]),
    );
  }
}
