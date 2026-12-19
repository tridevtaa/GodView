import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../data/api.dart';
import '../data/models.dart';
import 'account.dart';
import 'checkin.dart';
import 'home_cards.dart';
import 'notices.dart';
import 'planner.dart';
import 'shell.dart';

// Home: the school film at the top, the day's key numbers on a card just
// under it, then the day's cards, each rising in after the one above.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return HeroHome(
      school: app.school.raw,
      onRefresh: app.load,
      account: AccountBubble(
        initials: initials(app.displayName),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const AccountScreen()))),
      ),
      card: _TodayCard(key: ValueKey('today-${app.school.id}'), app: app),
      children: [
        if (app.error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorNote(app.error!, onRetry: app.load)),
        if (app.role != 'owner') CheckInCard(key: ValueKey('checkin-${app.school.id}'), schoolId: app.school.id),
        PlannerTiles(key: ValueKey('planner-${app.school.id}-${app.session?.id}'), app: app),
        if (app.seesAttendance) AttendanceTodayTile(key: ValueKey('att-${app.school.id}-${app.session?.id}'), app: app),
        if (app.level('staff') >= 1) StaffTodayTile(key: ValueKey('staff-${app.school.id}'), app: app),
        if (app.classroom) UnreadTile(app: app),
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
                  Text(day, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500)),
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
          Text(app.postsNotices ? 'See all or post' : 'See all', style: const TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13)),
          const Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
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
