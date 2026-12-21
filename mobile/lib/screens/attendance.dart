import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'collection_report.dart';

import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/list_page.dart';
import '../widgets/home_extras.dart';
import '../widgets/hero_home.dart';

// The morning register, as on the web: class teachers open their class,
// everyone starts Present (or Leave, if a leave was approved), they tap the
// exceptions and save. Leads also get every class's numbers for the day.

const _marks = [('present', 'P', 'Present'), ('absent', 'A', 'Absent'), ('late', 'T', 'Late'), ('leave', 'L', 'Leave')];

Color _markColor(String status) => switch (status) {
  'present' || 'late' => C.success,
  'absent' => C.danger,
  'leave' => C.warning,
  _ => C.text3,
};

Color _markSoft(String status) => switch (status) {
  'present' || 'late' => C.successSoft,
  'absent' => C.dangerSoft,
  'leave' => C.warningSoft,
  _ => C.surface2,
};

class _Group {
  _Group(this.klass, this.section, this.kids);
  final String klass;
  final String? section;
  final List<Student> kids;
  String get key => '$klass|${section ?? ''}';
}

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, this.title});
  final Widget? title;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String day = localDay();
  String? open; // a class key; null: the overview (leads) or the first class

  List<_Group> _groups(AppState app) {
    final byKey = <String, _Group>{};
    for (final s in app.students ?? const <Student>[]) {
      // Inactive students aren't in the register (or its counts).
      if (s.klass.isEmpty || s.status != 'active') continue;
      byKey.putIfAbsent('${s.klass}|${s.section ?? ''}', () => _Group(s.klass, s.section, [])).kids.add(s);
    }
    var list = byKey.values.toList()
      ..sort((a, b) {
        final r = app.gradeRank(a.klass).compareTo(app.gradeRank(b.klass));
        return r != 0 ? r : (a.section ?? '').compareTo(b.section ?? '');
      });
    for (final g in list) {
      g.kids.sort((x, y) {
        final r = (int.tryParse(x.rollNo ?? '') ?? 999).compareTo(int.tryParse(y.rollNo ?? '') ?? 999);
        return r != 0 ? r : x.name.compareTo(y.name);
      });
    }
    // A class teacher sees only the classes they're in charge of.
    if (!app.leads) {
      list = list.where((g) => app.classTeacherOf.any((a) => a['class'] == g.klass && (a['section'] == null || a['section'] == g.section))).toList();
    }
    return list;
  }

  Future<void> _pickDay(AppState app) async {
    final now = DateTime.now();
    final start = DateTime.tryParse(app.session?.startsOn ?? '') ?? DateTime(now.year - 1);
    final picked = await showDatePicker(context: context, initialDate: DateTime.parse(day), firstDate: start.isAfter(now) ? DateTime(now.year - 1) : start, lastDate: now);
    if (picked != null && mounted) setState(() => day = localDay(picked));
  }

  void _shift(int days) {
    final next = localDay(DateTime.parse(day).add(Duration(days: days)));
    if (next.compareTo(localDay()) <= 0) setState(() => day = next);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final groups = _groups(app);
    final today = localDay();
    final group = groups.where((g) => g.key == open).firstOrNull ?? (app.leads || groups.isEmpty ? null : groups.first);
    final canMark = app.marksAttendance && group != null;
    final dayLabel = day == today ? 'Today' : DateFormat('EEEE, d MMM', 'en_IN').format(DateTime.parse(day));

    return Scaffold(
      appBar: AppBar(
        title: widget.title ?? const Text('Attendance'),
        actions: [
          if (app.session != null && groups.isNotEmpty)
            IconButton(
              tooltip: 'Monthly report',
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AttendanceReport(session: app.session!.id, day: day, students: [for (final g in groups) ...g.kids]),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(groups.length > 1 || app.leads ? 100 : 52),
          child: Column(
            children: [
              if (groups.length > 1 || (app.leads && groups.isNotEmpty))
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    children: [
                      if (app.leads) PickChip(label: 'All classes', on: group == null, onTap: () => setState(() => open = null)),
                      for (final g in groups) PickChip(label: app.classText(g.klass, g.section), on: group?.key == g.key, onTap: () => setState(() => open = g.key)),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                child: Row(
                  children: [
                    IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded), tooltip: 'Previous day'),
                    Expanded(
                      child: TextButton(
                        onPressed: () => _pickDay(app),
                        child: Text(
                          dayLabel,
                          style: const TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: 15),
                        ),
                      ),
                    ),
                    IconButton(onPressed: day == today ? null : () => _shift(1), icon: const Icon(Icons.chevron_right_rounded), tooltip: 'Next day'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: app.session == null
          ? const _Note('Import your students first; attendance is kept per session.')
          : app.students == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : groups.isEmpty
          ? _Note(app.leads ? 'No classes this session yet.' : 'You’re not a class teacher this session. The owner sets class teachers in Staff, App access.')
          : group == null
          ? _Overview(key: ValueKey('overview|$day'), app: app, day: day, onOpen: (k) => setState(() => open = k))
          : _Register(key: ValueKey('${group.key}|$day'), app: app, day: day, group: group, canMark: canMark),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, style: const TextStyle(color: C.text3, height: 1.4)),
  );
}

// ------------------------------------------------------------- register ---

class _Register extends StatefulWidget {
  const _Register({super.key, required this.app, required this.day, required this.group, required this.canMark});
  final AppState app;
  final String day;
  final _Group group;
  final bool canMark;

  @override
  State<_Register> createState() => _RegisterState();
}

class _RegisterState extends State<_Register> {
  Map<String, String>? marks; // student id -> status
  late final draftKey = 'attendance:${widget.app.user.id}:${widget.app.school.id}:${widget.app.session!.id}:${widget.group.key}:${widget.day}';
  SharedPreferences? prefs;
  Map<String, String> original = {};
  Set<String> recorded = {};
  bool restored = false;
  String? savedBy;

  void _draft() {
    final changes = {
      for (final e in marks!.entries)
        if (original[e.key] != e.value) e.key: [original[e.key], e.value],
    };
    dirty = changes.isNotEmpty;
    if (!dirty) {
      prefs?.remove(draftKey);
      return;
    }
    prefs?.setString(draftKey, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'changes': changes}));
  }

  void _discard() {
    setState(() {
      marks = Map.of(original);
      restored = false;
      error = '';
      _draft();
    });
  }

  DateTime? savedAt;
  bool dirty = false, busy = false, done = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = widget.app.session!;
    try {
      if (widget.canMark) {
        try {
          prefs = await SharedPreferences.getInstance();
        } catch (_) {}
      }
      final results = await Future.wait([loadAttendance(session.id, widget.day), leaveOn(session.id, widget.day)]);
      final rows = results[0] as List<DbRow>;
      final leave = results[1] as Set<String>;
      final got = {for (final r in rows) '${r['student_id']}': r};
      DbRow? last;
      final m = <String, String>{};
      for (final k in widget.group.kids) {
        final r = got[k.id];
        m[k.id] = (r?['status'] as String?) ?? (leave.contains(k.id) ? 'leave' : (widget.canMark ? 'present' : ''));
        if (r != null && (last == null || '${r['marked_at']}'.compareTo('${last['marked_at']}') > 0)) last = r;
      }
      if (!mounted) return;
      original = Map.of(m);
      recorded = got.keys.toSet();
      final raw = prefs?.getString(draftKey);
      if (raw != null && widget.canMark) {
        try {
          final data = jsonDecode(raw);
          if (DateTime.now().millisecondsSinceEpoch - data['at'] < 86400000) {
            final changes = data['changes'] as Map;
            for (final e in changes.entries) {
              if (original[e.key] == e.value[0] && _marks.any((v) => v.$1 == e.value[1])) {
                m[e.key] = e.value[1];
                dirty = restored = true;
              } else if (original[e.key] != e.value[1]) {
                error = 'Some saved marks changed. Review this register before saving.';
              }
            }
          } else {
            prefs?.remove(draftKey);
          }
        } catch (_) {
          prefs?.remove(draftKey);
        }
      }
      setState(() {
        marks = m;
        savedBy = last?['marked_by'] as String?;
        savedAt = last == null ? null : DateTime.tryParse('${last['marked_at']}')?.toLocal();
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the register. Check your internet and try again.');
    }
  }

  void _set(String id, String status) => setState(() {
    marks![id] = status;
    _draft();
    done = false;
  });

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final app = widget.app;
      final changes = {
        for (final e in marks!.entries)
          if (!recorded.contains(e.key) || original[e.key] != e.value) e.key: e.value,
      };
      await saveAttendance(app.school.id, app.session!.id, widget.day, changes);
      prefs?.remove(draftKey);
      if (!mounted) return;
      original = Map.of(marks!);
      recorded = original.keys.toSet();
      restored = false;
      setState(() {
        savedBy = 'you';
        savedAt = DateTime.now();
        dirty = false;
        done = true;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t save attendance. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (marks == null) {
      return error.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(
                error,
                onRetry: () {
                  setState(() => error = '');
                  _load();
                },
              ),
            )
          : const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    final counts = <String, int>{};
    for (final v in marks!.values) {
      if (v.isNotEmpty) counts[v] = (counts[v] ?? 0) + 1;
    }
    final present = (counts['present'] ?? 0) + (counts['late'] ?? 0);
    final note = savedAt != null
        ? 'Marked by $savedBy at ${DateFormat('h:mm a', 'en_IN').format(savedAt!)}'
        : widget.canMark
        ? 'Not marked yet: everyone starts as present. Tap anyone who isn’t.'
        : 'Not marked yet.';

    final complete = marks!.keys.every(recorded.contains);
    return PopScope(
      canPop: !busy && !dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || busy || !dirty) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Leave without submitting?'),
            content: Text(prefs == null ? 'These marks will be lost.' : 'A temporary draft stays on this device for 24 hours.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
            ],
          ),
        );
        if (leave == true && context.mounted) Navigator.of(context).pop();
      },
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, widget.canMark ? 16 : 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(note, style: const TextStyle(color: C.text3, fontSize: 13, height: 1.35)),
                    ),
                    if (widget.canMark)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                for (final id in marks!.keys) {
                                  if (marks![id] != 'leave') marks![id] = 'present';
                                }
                                _draft();
                                done = false;
                              }),
                        child: const Text('All present'),
                      ),
                  ],
                ),
                if (!widget.canMark && widget.app.leads)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('View only.', style: TextStyle(color: C.text3, fontSize: 13)),
                  ),
                const SizedBox(height: 8),
                const Text('P Present   A Absent   T Late   L Leave', style: TextStyle(fontSize: 12, color: C.text3)),
                const SizedBox(height: 8),
                if (dirty)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          prefs == null
                              ? 'Not submitted'
                              : restored
                              ? 'Draft restored · not submitted'
                              : 'Draft on this device · not submitted',
                        ),
                      ),
                      TextButton(onPressed: busy ? null : _discard, child: const Text('Discard')),
                    ],
                  ),
                for (final k in widget.group.kids) _RegisterRow(student: k, status: marks![k.id] ?? '', enabled: widget.canMark && !busy, onMark: (s) => _set(k.id, s)),
              ],
            ),
          ),
          if (widget.canMark)
            Container(
              decoration: const BoxDecoration(
                color: C.surface,
                border: Border(top: BorderSide(color: C.border)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(color: C.text2, fontSize: 13),
                      children: [
                        TextSpan(
                          text: '$present',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: C.success),
                        ),
                        const TextSpan(text: ' present · '),
                        TextSpan(
                          text: '${counts['absent'] ?? 0}',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: C.danger),
                        ),
                        const TextSpan(text: ' absent'),
                        if ((counts['late'] ?? 0) > 0) TextSpan(text: ' (including ${counts['late']} late)'),
                        if ((counts['leave'] ?? 0) > 0) ...[
                          const TextSpan(text: ' · '),
                          TextSpan(
                            text: '${counts['leave']}',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: C.warning),
                          ),
                          const TextSpan(text: ' leave'),
                        ],
                      ],
                    ),
                  ),
                  if (error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(error, style: const TextStyle(color: C.danger, fontSize: 13)),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: busy || (!dirty && complete) ? null : _save,
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: Text(busy ? 'Saving…' : (done || (complete && !dirty) ? 'Saved' : 'Save attendance')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RegisterRow extends StatelessWidget {
  const _RegisterRow({required this.student, required this.status, required this.enabled, required this.onMark});
  final Student student;
  final String status;
  final bool enabled;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: status == 'absent' ? C.dangerSoft.withValues(alpha: 0.55) : C.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: C.border),
      ),
      child: Row(
        children: [
          if (MediaQuery.sizeOf(context).width >= 400) Photo(student: student, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                if (student.rollNo != null) Text('Roll ${student.rollNo}', style: const TextStyle(color: C.text3, fontSize: 12)),
              ],
            ),
          ),
          for (final (value, short, label) in _marks)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Semantics(
                label: '${student.name}: $label',
                selected: status == value,
                button: true,
                child: _MarkButton(text: short, on: status == value, color: _markColor(value), soft: _markSoft(value), onTap: enabled ? () => onMark(value) : null),
              ),
            ),
        ],
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({required this.text, required this.on, required this.color, required this.soft, this.onTap});
  final String text;
  final bool on;
  final Color color, soft;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: on ? color : (onTap == null ? C.surface2 : C.surface),
    shape: CircleBorder(side: BorderSide(color: on ? color : C.border)),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: Text(
            text,
            style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : (onTap == null ? C.text3 : C.text2)),
          ),
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------- overview ---

class _Overview extends StatefulWidget {
  const _Overview({super.key, required this.app, required this.day, required this.onOpen});
  final AppState app;
  final String day;
  final ValueChanged<String> onOpen;

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  List<DbRow>? rows;
  String error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await attendanceOverview(widget.app.session!.id, widget.day);
      list.sort((a, b) {
        final r = widget.app.gradeRank('${a['class']}').compareTo(widget.app.gradeRank('${b['class']}'));
        return r != 0 ? r : '${a['section'] ?? ''}'.compareTo('${b['section'] ?? ''}');
      });
      if (mounted) setState(() => rows = list);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the overview.');
    }
  }

  int _n(Object? v) => (v as num?)?.toInt() ?? int.tryParse('$v') ?? 0;

  @override
  Widget build(BuildContext context) {
    if (error.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorNote(error, onRetry: _load),
      );
    }
    if (rows == null) return const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    final list = rows!;
    final app = widget.app;
    final present = list.fold(0, (t, r) => t + _n(r['present']) + _n(r['late']));
    final marked = list.fold(0, (t, r) => t + _n(r['students']) - _n(r['unmarked']));
    final absent = list.fold(0, (t, r) => t + _n(r['absent']));
    final late = list.fold(0, (t, r) => t + _n(r['late']));
    final students = list.fold(0, (t, r) => t + _n(r['students']));
    final waiting = list.where((r) => _n(r['unmarked']) > 0).toList();
    final done = list.where((r) => !waiting.contains(r)).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          IndigoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BigStat(
                  label: 'Present',
                  value: marked == 0 ? 0 : present * 100 / marked,
                  format: (v) => marked == 0 ? '–' : '${v.round()}%',
                  sub: marked == 0 ? 'Nothing marked yet' : '${count(present)} of ${count(marked)} marked',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: MiniStat(label: 'Absent', value: absent, format: count, alert: absent > 0),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MiniStat(label: 'Late', value: late, format: count),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MiniStat(
                        label: 'To mark',
                        value: waiting.length,
                        format: (v) => v == 0 ? 'None' : plural(v.toInt(), 'class', 'classes'),
                        alert: waiting.isNotEmpty,
                      ),
                    ),
                  ],
                ),
                if (students > 0) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: marked / students, minHeight: 6, backgroundColor: const Color(0x33FFFFFF), color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${(marked * 100 / students).round()}% of students marked',
                    style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
          if (waiting.isNotEmpty) ...[
            SectionLabel('Still to mark · ${waiting.length}'),
            TileGrid(children: [for (final r in waiting) _classTile(app, r)]),
          ],
          if (done.isNotEmpty) ...[
            const SectionLabel('Marked'),
            TileGrid(children: [for (final r in done) _classTile(app, r)]),
          ],
        ],
      ),
    );
  }

  Widget _classTile(AppState app, DbRow r) {
    final students = _n(r['students']);
    final m = students - _n(r['unmarked']);
    final here = _n(r['present']) + _n(r['late']);
    final section = (r['section'] as String?)?.isEmpty ?? true ? null : r['section'] as String;
    final faces = (app.students ?? const <Student>[]).where((s) => s.active && s.klass == '${r['class']}' && (section == null || s.section == section)).toList();
    return ClassTile(
      title: app.classText('${r['class']}', section),
      sub: '${r['class_teacher'] ?? plural(students, 'student')}',
      faces: faces,
      tag: m > 0 && m < students
          ? StatusTag('${students - m} left', C.warning, C.warningSoft)
          : m == 0
          ? const StatusTag('Not marked', C.danger, C.dangerSoft)
          : MiniRing(here / m, size: 38, color: here / m < 0.75 ? C.warning : C.success),
      onTap: () => widget.onOpen('${r['class']}|${section ?? ''}'),
    );
  }
}

List<List<Object?>> monthlyRows(List<Student> students, List<DbRow> marks, int days) {
  final byStudent = <String, Map<int, String>>{};
  for (final m in marks) {
    (byStudent['${m['student_id']}'] ??= {})[DateTime.parse(m['day']).day] = m['status'];
  }
  return [
    for (final s in students)
      [
        s.name,
        s.admissionNo,
        s.klass,
        s.section,
        for (final v in ['present', 'absent', 'late', 'leave']) (byStudent[s.id]?.values.where((status) => status == v).length ?? 0),
        for (int i = 1; i <= days; i++) byStudent[s.id]?[i] ?? '',
      ],
  ];
}

class AttendanceReport extends StatefulWidget {
  const AttendanceReport({super.key, required this.session, required this.day, required this.students});
  final String session, day;
  final List<Student> students;
  @override
  State<AttendanceReport> createState() => _AttendanceReportState();
}

class _AttendanceReportState extends State<AttendanceReport> {
  late Future<List<DbRow>> source = monthlyRegister(widget.session, widget.day);
  bool repeated = false;
  @override
  Widget build(BuildContext context) {
    final month = DateTime.parse(widget.day);
    final n = DateTime(month.year, month.month + 1, 0).day;
    return Scaffold(
      appBar: AppBar(title: Text(DateFormat('MMMM yyyy', 'en_IN').format(month))),
      body: FutureBuilder<List<DbRow>>(
        future: source,
        builder: (ctx, snapshot) {
          if (snapshot.hasError) return ErrorNote('Couldn’t load monthly attendance.', onRetry: () => setState(() => source = monthlyRegister(widget.session, widget.day)));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final list = monthlyRows(widget.students, snapshot.data!, n)..sort((a, b) => (b[5] as int).compareTo(a[5] as int));
          final visible = list.where((r) => !repeated || (r[5] as int) >= 3).toList();
          return Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 16),
                  FilterChip(label: const Text('3+ absences'), selected: repeated, onSelected: (v) => setState(() => repeated = v)),
                  const Spacer(),
                  TextButton.icon(
                    icon: const Icon(Icons.ios_share),
                    label: const Text('CSV'),
                    onPressed: visible.isEmpty
                        ? null
                        : () => shareReport(context, 'attendance-${widget.day.substring(0, 7)}', [
                            ['Student', 'Admission', 'Class', 'Section', 'Present', 'Absent', 'Late', 'Leave', for (int i = 1; i <= n; i++) i],
                            ...visible,
                          ]),
                  ),
                ],
              ),
              if (visible.isEmpty) const Text('No students match.'),
              Expanded(
                child: ListView.builder(
                  itemCount: visible.length,
                  itemBuilder: (_, i) {
                    final r = visible[i];
                    return ExpansionTile(
                      title: Text('${r[0]} · ${r[2]} ${r[3] ?? ''}'),
                      subtitle: Text('${r[4]} present · ${r[5]} absent · ${r[6]} late · ${r[7]} leave'),
                      children: [
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (int j = 1; j <= n; j++)
                              Tooltip(
                                message: r[j + 7] == '' ? 'Not marked' : '${r[j + 7]}',
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: _markSoft('${r[j + 7]}')),
                                  child: Text('$j', style: TextStyle(color: _markColor('${r[j + 7]}'))),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
