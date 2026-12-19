import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

// The morning register, as on the web: class teachers open their class,
// everyone starts Present (or Leave, if a leave was approved), they tap the
// exceptions and save. Leads also get every class's numbers for the day.

const _marks = [('present', 'P', 'Present'), ('absent', 'A', 'Absent'), ('leave', 'L', 'Leave')];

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
  const AttendanceScreen({super.key});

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
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(day),
      firstDate: start.isAfter(now) ? DateTime(now.year - 1) : start,
      lastDate: now,
    );
    if (picked != null) setState(() => day = localDay(picked));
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
        title: const Text('Attendance'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(groups.length > 1 || app.leads ? 100 : 52),
          child: Column(children: [
            if (groups.length > 1 || (app.leads && groups.isNotEmpty))
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  children: [
                    if (app.leads) _Chip(label: 'All classes', on: group == null, onTap: () => setState(() => open = null)),
                    for (final g in groups) _Chip(label: app.classText(g.klass, g.section), on: group?.key == g.key, onTap: () => setState(() => open = g.key)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Row(children: [
                IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded), tooltip: 'Previous day'),
                Expanded(
                  child: TextButton(
                    onPressed: () => _pickDay(app),
                    child: Text(dayLabel, style: const TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: 15)),
                  ),
                ),
                IconButton(onPressed: day == today ? null : () => _shift(1), icon: const Icon(Icons.chevron_right_rounded), tooltip: 'Next day'),
              ]),
            ),
          ]),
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
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.all(24), child: Text(text, style: const TextStyle(color: C.text3, height: 1.4)));
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: on,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          selectedColor: C.brandSoft,
          labelStyle: TextStyle(fontFamily: 'Montserrat', fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? C.brand : C.text2, fontSize: 13),
          side: BorderSide(color: on ? C.brand : C.border),
          visualDensity: VisualDensity.compact,
        ),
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
  String? savedBy;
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
        dirty = true;
        done = false;
      });

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final app = widget.app;
      await saveAttendance(app.school.id, app.session!.id, widget.day, {for (final e in marks!.entries) if (e.value.isNotEmpty) e.key: e.value});
      setState(() {
        savedBy = 'you';
        savedAt = DateTime.now();
        dirty = false;
        done = true;
      });
    } catch (_) {
      setState(() => error = 'Couldn’t save attendance. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (marks == null) {
      return error.isNotEmpty
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote(error, onRetry: () {
                setState(() => error = '');
                _load();
              }))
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

    return Column(children: [
      Expanded(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, widget.canMark ? 16 : 110),
          children: [
            Row(children: [
              Expanded(child: Text(note, style: const TextStyle(color: C.text3, fontSize: 13, height: 1.35))),
              if (widget.canMark)
                TextButton(
                  onPressed: () => setState(() {
                    for (final id in marks!.keys) {
                      marks![id] = 'present';
                    }
                    dirty = true;
                    done = false;
                  }),
                  child: const Text('All present'),
                ),
            ]),
            if (!widget.canMark && widget.app.leads)
              const Padding(padding: EdgeInsets.only(top: 4), child: Text('View only.', style: TextStyle(color: C.text3, fontSize: 13))),
            const SizedBox(height: 8),
            for (final k in widget.group.kids) _RegisterRow(student: k, status: marks![k.id] ?? '', enabled: widget.canMark, onMark: (s) => _set(k.id, s)),
          ],
        ),
      ),
      if (widget.canMark)
        Container(
          decoration: const BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.border))),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 92),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text.rich(
              TextSpan(style: const TextStyle(color: C.text2, fontSize: 13), children: [
                TextSpan(text: '$present', style: const TextStyle(fontWeight: FontWeight.w700, color: C.success)),
                const TextSpan(text: ' present · '),
                TextSpan(text: '${counts['absent'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700, color: C.danger)),
                const TextSpan(text: ' absent'),
                if ((counts['leave'] ?? 0) > 0) ...[
                  const TextSpan(text: ' · '),
                  TextSpan(text: '${counts['leave']}', style: const TextStyle(fontWeight: FontWeight.w700, color: C.warning)),
                  const TextSpan(text: ' leave'),
                ],
              ]),
            ),
            if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(error, style: const TextStyle(color: C.danger, fontSize: 13))),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: busy || (!dirty && savedAt != null) ? null : _save,
              icon: const Icon(Icons.check_rounded, size: 20),
              label: Text(busy ? 'Saving…' : (done || (savedAt != null && !dirty) ? 'Saved' : 'Save attendance')),
            ),
          ]),
        ),
    ]);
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
      child: Row(children: [
        Photo(student: student, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(student.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            if (student.rollNo != null) Text('Roll ${student.rollNo}', style: const TextStyle(color: C.text3, fontSize: 12)),
          ]),
        ),
        for (final (value, short, label) in _marks)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Semantics(
              label: '${student.name}: $label',
              selected: status == value || (value == 'present' && status == 'late'),
              button: true,
              child: _MarkButton(
                text: short,
                on: status == value || (value == 'present' && status == 'late'),
                color: _markColor(value),
                soft: _markSoft(value),
                onTap: enabled ? () => onMark(value) : null,
              ),
            ),
          ),
      ]),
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
            child: Center(child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : (onTap == null ? C.text3 : C.text2)))),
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
    if (error.isNotEmpty) return Padding(padding: const EdgeInsets.all(16), child: ErrorNote(error, onRetry: _load));
    if (rows == null) return const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    final list = rows!;
    final present = list.fold(0, (t, r) => t + _n(r['present']) + _n(r['late']));
    final marked = list.fold(0, (t, r) => t + _n(r['students']) - _n(r['unmarked']));
    final absent = list.fold(0, (t, r) => t + _n(r['absent']));
    final notMarked = list.where((r) => _n(r['unmarked']) == _n(r['students'])).length;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
        children: [
          Tile(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Present', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: C.text2)),
                  const SizedBox(height: 8),
                  Text(marked == 0 ? '–' : count(present), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(style: const TextStyle(fontSize: 13, color: C.text3), children: [
                      if (marked > 0) TextSpan(text: '${(present * 100 / marked).round()}% attendance · $absent absent · '),
                      notMarked == 0
                          ? const TextSpan(text: 'All classes marked')
                          : TextSpan(text: '${plural(notMarked, 'class', 'classes')} not marked', style: const TextStyle(color: C.danger)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          const SectionLabel('Classes'),
          for (final r in list) _classRow(r),
        ],
      ),
    );
  }

  Widget _classRow(DbRow r) {
    final students = _n(r['students']);
    final m = students - _n(r['unmarked']);
    final here = _n(r['present']) + _n(r['late']);
    final pct = m == 0 ? 0.0 : here / m;
    final section = (r['section'] as String?)?.isEmpty ?? true ? null : r['section'] as String;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tile(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        onTap: () => widget.onOpen('${r['class']}|${section ?? ''}'),
        child: Row(children: [
          Expanded(
            flex: 5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.app.classText('${r['class']}', section), style: const TextStyle(fontWeight: FontWeight.w600)),
              if (r['class_teacher'] != null) Text('${r['class_teacher']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text3, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: m == 0
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: C.dangerSoft, borderRadius: BorderRadius.circular(999)),
                      child: const Text('Not marked', style: TextStyle(color: C.danger, fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: C.surface2, color: C.success),
                  ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 88,
            child: Text(m == 0 ? plural(students, 'student') : '$here/$m', maxLines: 1, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, color: C.text2)),
          ),
        ]),
      ),
    );
  }
}
