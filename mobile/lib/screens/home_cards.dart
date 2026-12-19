import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';
import 'student_profile.dart';

// Home's smaller cards: attendance, unread messages and birthdays. Each
// shows only when it has something for this person.

// A wide card: an icon, a small label, the line that matters, a chevron.
class _Wide extends StatelessWidget {
  const _Wide({required this.pic, required this.label, required this.child, this.onTap});
  final String pic, label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Tile(
      onTap: onTap,
      child: Row(children: [
        Pic(pic),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
            const SizedBox(height: 6),
            child,
          ]),
        ),
        if (onTap != null) const Icon(Icons.chevron_right_rounded, color: C.text3),
      ]),
    ),
  );
}

TextSpan _num(String n) => TextSpan(text: n, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.text));
TextSpan _rest(String s, {Color color = C.text2, FontWeight weight = FontWeight.w400}) => TextSpan(text: s, style: TextStyle(color: color, fontWeight: weight));

// Attendance today. Leads see the whole school (present, and classes still
// to mark); a class teacher sees their own class.
class AttendanceTodayTile extends StatefulWidget {
  const AttendanceTodayTile({super.key, required this.app});
  final AppState app;

  @override
  State<AttendanceTodayTile> createState() => _AttendanceTodayTileState();
}

class _AttendanceTodayTileState extends State<AttendanceTodayTile> {
  int? present, total, unmarkedClasses, classes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = widget.app, session = app.session;
    if (session == null) return;
    final today = localDay();
    try {
      if (app.leads) {
        final rows = await attendanceOverview(session.id, today);
        int sum(String k) => rows.fold(0, (a, r) => a + ((r[k] as num?)?.toInt() ?? 0));
        if (!mounted) return;
        setState(() {
          classes = rows.length;
          unmarkedClasses = rows.where((r) => ((r['unmarked'] as num?) ?? 0) > 0).length;
          present = sum('present') + sum('late');
          total = sum('students') - sum('unmarked');
        });
      } else {
        bool mine(Student s) => s.active && app.classTeacherOf.any((c) => c['class'] == s.klass && ('${c['section'] ?? ''}'.isEmpty || c['section'] == s.section));
        final ids = {for (final s in (app.students ?? const <Student>[]).where(mine)) s.id};
        final marks = (await loadAttendance(session.id, today)).where((m) => ids.contains(m['student_id'])).toList();
        if (!mounted) return;
        setState(() {
          classes = 1;
          unmarkedClasses = marks.isEmpty ? 1 : 0;
          present = marks.where((m) => m['status'] == 'present' || m['status'] == 'late').length;
          total = marks.length;
        });
      }
    } catch (_) {
      if (mounted) setState(() => classes = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final c = classes, t = total ?? 0, p = present ?? 0, left = unmarkedClasses ?? 0;
    if (c == 0) return const SizedBox.shrink();
    final mine = !app.leads && app.classTeacherOf.isNotEmpty ? app.classText('${app.classTeacherOf.first['class']}', app.classTeacherOf.first['section'] as String?) : null;
    Widget line;
    if (c == null) {
      line = const Text('…', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700));
    } else if (t == 0) {
      line = Text(mine != null ? 'Mark $mine' : 'Not marked yet', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.brand));
    } else {
      line = Text.rich(TextSpan(children: [
        _num('${(p * 100 / t).round()}%'),
        _rest(' present'),
        if (left > 0) _rest(' · $left ${left == 1 ? 'class' : 'classes'} to mark', color: C.warning, weight: FontWeight.w600),
      ]));
    }
    return _Wide(pic: 'attendance', label: mine == null ? 'Attendance today' : 'Attendance, $mine', onTap: () => Shell.goTo(context, 'academics', 'attendance'), child: line);
  }
}

// Conversations waiting on a reply, for staff who talk with parents.
class UnreadTile extends StatelessWidget {
  const UnreadTile({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final n = app.inboxCount;
    if (n == 0) return const SizedBox.shrink();
    return _Wide(
      pic: 'speech-balloon',
      label: 'Messages',
      onTap: () => Shell.goTo(context, 'messages'),
      child: Text.rich(TextSpan(children: [_num('$n'), _rest(n == 1 ? ' parent waiting on a reply' : ' parents waiting on a reply')])),
    );
  }
}

// Students whose birthday is today, with their photos.
class BirthdaysTile extends StatelessWidget {
  const BirthdaysTile({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final md = '-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final kids = (app.students ?? const <Student>[]).where((s) => s.active && (s.dob?.endsWith(md) ?? false)).toList()..sort((a, b) => a.name.compareTo(b.name));
    if (kids.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Tile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Pic('cake'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Birthdays today', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
                const SizedBox(height: 6),
                Text.rich(TextSpan(children: [_num('${kids.length}'), _rest(kids.length == 1 ? ' student' : ' students')])),
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          for (final s in kids.take(4))
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Photo(student: s, size: 34),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500))),
                  Text(app.classText(s.klass, s.section), style: const TextStyle(fontSize: 13, color: C.text3)),
                ]),
              ),
            ),
          if (kids.length > 4) Padding(padding: const EdgeInsets.only(top: 4), child: Text('and ${kids.length - 4} more', style: const TextStyle(fontSize: 13, color: C.text3))),
        ]),
      ),
    );
  }
}
