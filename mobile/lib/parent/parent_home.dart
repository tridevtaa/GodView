import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../screens/notices.dart';
import '../theme.dart';
import '../widgets/calendar.dart';
import '../widgets/common.dart';
import 'parent_api.dart';
import 'parent_app.dart';
import 'parent_more.dart';
import 'parent_state.dart';

// Home for a parent, kept calm: the child, then fees, attendance, homework
// and the school's notices. Each card opens its part.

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
    final st = ParentScope.of(context);
    final child = st.child!;
    final kids = st.children ?? const <Child>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(child.schoolName),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Account',
              onPressed: () => showParentAccount(context, st),
              icon: const CircleAvatar(
                radius: 17,
                backgroundColor: C.brandSoft,
                child: Icon(Icons.person_outline_rounded, color: C.brand, size: 20),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (kids.length > 1)
            Container(
              color: C.surface,
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                children: [
                  for (final k in kids)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _KidChip(kid: k, on: k.id == child.id, badge: k.id == child.id ? 0 : st.total(k.id), onTap: () => st.pick(k.id)),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _HomeBody(key: ValueKey(child.id), child: child),
          ),
        ],
      ),
    );
  }
}

class _KidChip extends StatelessWidget {
  const _KidChip({required this.kid, required this.on, required this.badge, required this.onTap});
  final Child kid;
  final bool on;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: on ? C.brandSoft : C.surface,
    shape: StadiumBorder(side: BorderSide(color: on ? C.brand : C.border)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Photo(student: kid.student, size: 30),
            const SizedBox(width: 8),
            Text(kid.first, style: TextStyle(fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? C.brand : C.text2)),
            if (badge > 0)
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: C.danger, borderRadius: BorderRadius.circular(999)),
                child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ),
    ),
  );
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
  bool feesFailed = false;

  Child get child => widget.child;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await Future.wait([
      studentLedger(child.schoolId, child.id).then((r) => _set(() => dues = r.$1), onError: (_) => _set(() => feesFailed = true)),
      childHomework(child.id).then((r) => _set(() => homework = r), onError: (_) => _set(() => homework = const [])),
      attendanceMonth(child.id, localDay()).then((r) => _set(() => days = r), onError: (_) => _set(() => days = const [])),
      listNotices(child.schoolId).then((r) => _set(() => notices = r), onError: (_) => _set(() => notices = const [])),
      childDatesheet(child.id).then((r) => _set(() => exams = r), onError: (_) => _set(() => exams = const [])),
      loadCalendar(child.schoolId).then((r) => _set(() => calendar = r), onError: (_) => _set(() => calendar = const [])),
    ]);
  }

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final today = localDay();
    final tomorrow = localDay(DateTime.now().add(const Duration(days: 1)));
    final fees = dues == null ? null : FeeView(dues!, today);
    final marked = days ?? const <DbRow>[];
    final present = marked.where((d) => d['status'] == 'present' || d['status'] == 'late').length;
    final todayMark = marked.where((d) => d['day'] == today).firstOrNull?['status'] as String?;
    final hw = homework ?? const <DbRow>[];
    final toDo = hw.where((h) => h['due_date'] != null && '${h['due_date']}'.compareTo(today) >= 0).toList();
    final dueToday = toDo.where((h) => h['due_date'] == today).length;
    final dueTomorrow = toDo.where((h) => h['due_date'] == tomorrow).length;

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_load(), st.loadUnread()]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
        children: [
          _ChildCard(child: child, classText: st.classText(child), today: days == null ? null : (todayMark ?? '')),
          const SizedBox(height: 12),
          if (!feesFailed) _FeesCard(fees: fees, onTap: () => ParentShell.goTo(context, 'fees')),
          if (!feesFailed) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Stat(
                    label: 'Attendance',
                    value: days == null ? null : (marked.isEmpty ? '–' : '${(present * 100 / marked.length).round()}%'),
                    sub: marked.isEmpty ? 'This month' : 'Present $present of ${plural(marked.length, 'day')}',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ChildAttendance(child: child, days: days),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Stat(
                    label: 'Homework',
                    value: homework == null ? null : '${toDo.length}',
                    badge: st.count('homework'),
                    sub: dueToday > 0
                        ? '$dueToday due today'
                        : dueTomorrow > 0
                        ? '$dueTomorrow due tomorrow'
                        : 'To hand in',
                    subColor: dueToday > 0 ? C.danger : (dueTomorrow > 0 ? C.warning : null),
                    onTap: () => ParentShell.goTo(context, 'homework'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Ahead(exams: exams, calendar: calendar, examBadge: st.count('datesheet'), today: today, onExams: () => openDatesheet(context, st), onCalendar: () => openCalendar(context, st)),
          const SizedBox(height: 12),
          _NoticesCard(notices: notices, badge: st.count('notices'), onTap: () => openNotices(context, st)),
        ],
      ),
    );
  }
}

class _ChildCard extends StatelessWidget {
  const _ChildCard({required this.child, required this.classText, required this.today});
  final Child child;
  final String classText;
  final String? today; // '' when not marked yet; null while loading

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = switch (today) {
      'present' => ('Present today', C.success, C.successSoft),
      'late' => ('Late today', C.warning, C.warningSoft),
      'absent' => ('Absent today', C.danger, C.dangerSoft),
      'leave' => ('On leave today', C.text2, C.surface2),
      _ => ('Not marked yet today', C.text3, C.surface2),
    };
    final phone = child.schoolPhone;
    return Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Photo(student: child.student, size: 62),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(child.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                    const SizedBox(height: 2),
                    Text(
                      [classText, if (child.student.admissionNo != null) '#${child.student.admissionNo}'].where((x) => x.isNotEmpty).join('  ·  '),
                      style: const TextStyle(color: C.text3, fontSize: 13.5),
                    ),
                    if (today != null) ...[const SizedBox(height: 8), Pill(label, color: fg, soft: bg)],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(onPressed: () => ParentShell.goTo(context, 'messages'), icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18), label: const Text('Message')),
              ),
              if (phone != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}')),
                    icon: const Icon(Icons.call_outlined, size: 18),
                    label: const Text('Call school'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _FeesCard extends StatelessWidget {
  const _FeesCard({required this.fees, required this.onTap});
  final FeeView? fees;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = fees;
    final due = f != null && f.dueTotal > 0;
    final next = f?.next;
    final color = f == null ? C.text : (due ? (f.overdue ? C.danger : C.warning) : C.success);
    return Tile(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f == null ? 'Fees' : (due ? (f.overdue ? 'Fees overdue' : 'Fees due now') : 'Fees'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: due ? color : C.text2),
                ),
                const SizedBox(height: 8),
                Text(
                  f == null ? '…' : (due ? rupees(f.dueTotal) : 'Nothing due now'),
                  style: TextStyle(fontSize: due ? 26 : 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: due ? C.text : C.success),
                ),
                if (next != null) ...[const SizedBox(height: 4), Text('Next: ${rupees(next.balance)} on ${shortDay(next.dueDate)}', style: const TextStyle(color: C.text3, fontSize: 13))],
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: C.text3),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.sub, this.subColor, this.badge = 0, this.small = false, this.onTap});
  final bool small; // a word, not a number: smaller and up to two lines
  final String label;
  final String? value;
  final String sub;
  final Color? subColor;
  final int badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tile(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2),
              ),
            ),
            if (badge > 0) Pill('$badge new', color: C.danger, soft: C.dangerSoft),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          value ?? '…',
          maxLines: small ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: small ? 18 : 26, fontWeight: FontWeight.w700, letterSpacing: small ? -0.2 : -0.5, height: small ? 1.2 : null),
        ),
        const SizedBox(height: 4),
        Text(
          sub,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: subColor ?? C.text3, fontWeight: subColor == null ? null : FontWeight.w600),
        ),
      ],
    ),
  );
}

class _NoticesCard extends StatelessWidget {
  const _NoticesCard({required this.notices, required this.badge, required this.onTap});
  final List<Notice>? notices;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final top = (notices ?? const <Notice>[]).take(3).toList();
    return Tile(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.campaign_outlined, size: 20, color: C.brand),
              const SizedBox(width: 8),
              const Text('Notices', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              if (badge > 0) ...[const SizedBox(width: 8), Pill('$badge new', color: C.danger, soft: C.dangerSoft)],
              const Spacer(),
              const Text(
                'See all',
                style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
            ],
          ),
          if (notices != null && top.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('Nothing from the school yet.', style: TextStyle(color: C.text3)),
            ),
          for (final n in top)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    height: 20,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(n.pinned ? Icons.push_pin_rounded : Icons.circle, size: n.pinned ? 15 : 7, color: n.pinned ? C.brand : C.text3),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      n.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w500, height: 1.3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(noticeWhen(n.createdAt), style: const TextStyle(fontSize: 12.5, color: C.text3)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// The next exam, and the next thing on the school calendar, side by side.
class _Ahead extends StatelessWidget {
  const _Ahead({required this.exams, required this.calendar, required this.examBadge, required this.today, required this.onExams, required this.onCalendar});
  final List<DbRow>? exams;
  final List<CalItem>? calendar;
  final int examBadge;
  final String today;
  final VoidCallback onExams, onCalendar;

  String _inDays(String iso) {
    final n = DateTime.parse(iso).difference(DateTime.parse(today)).inDays;
    return n <= 0 ? 'Today' : (n == 1 ? 'Tomorrow' : 'In $n days');
  }

  @override
  Widget build(BuildContext context) {
    final next = ((exams ?? const <DbRow>[]).where((d) => '${d['exam_date']}'.compareTo(today) >= 0).toList()
          ..sort((a, b) => '${a['exam_date']}'.compareTo('${b['exam_date']}')))
        .firstOrNull;
    final event = (calendar ?? const <CalItem>[]).where((it) => it.last.compareTo(today) >= 0).firstOrNull;
    final soon = next != null && DateTime.parse('${next['exam_date']}').difference(DateTime.parse(today)).inDays <= 2;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: _Stat(
            label: next == null ? 'Datesheet' : 'Next exam',
            value: exams == null ? null : (next == null ? '–' : '${next['subject']}'),
            badge: examBadge,
            sub: next == null ? 'Timetable too' : '${_inDays('${next['exam_date']}')} · ${shortDay('${next['exam_date']}')}',
            subColor: soon ? C.danger : null,
            small: true,
            onTap: onExams,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Stat(
            label: 'Coming up',
            value: calendar == null ? null : (event == null ? '–' : event.title),
            sub: event == null ? 'School calendar' : (event.start.compareTo(today) <= 0 ? 'Today' : shortDay(event.start, 'EEE, d MMM')),
            small: true,
            onTap: onCalendar,
          ),
        ),
      ]),
    );
  }
}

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
