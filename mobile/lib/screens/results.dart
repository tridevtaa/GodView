import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/home_extras.dart';
import '../widgets/hero_home.dart';

// Results, as on the web: whoever enters marks picks a test (class, exam,
// subject, out of) and fills in the class; the principal and academic head
// see every test entered this session, read only.

int? _pct(num? marks, num? max) => marks == null || max == null || max == 0 ? null : (marks * 100 / max).round();

(Color, Color) _tone(int? p) => p == null
    ? (C.text3, C.surface2)
    : p >= 75
    ? (C.success, C.successSoft)
    : p >= 50
    ? (C.warning, C.warningSoft)
    : (C.danger, C.dangerSoft);

String _num(num n) => n == n.roundToDouble() ? '${n.round()}' : '$n';

int _byRoll(Student x, Student y) {
  final r = (int.tryParse(x.rollNo ?? '') ?? 999).compareTo(int.tryParse(y.rollNo ?? '') ?? 999);
  return r != 0 ? r : x.name.compareTo(y.name);
}

class _Class {
  _Class(this.klass, this.section, this.kids);
  final String klass;
  final String section;
  final List<Student> kids;
  String get key => '$klass|$section';
}

// The classes on roll, in the school's order, each with its students.
List<_Class> _classes(AppState app) {
  final byKey = <String, _Class>{};
  for (final s in app.students ?? const <Student>[]) {
    if (s.klass.isEmpty || s.status != 'active') continue;
    byKey.putIfAbsent('${s.klass}|${s.section ?? ''}', () => _Class(s.klass, s.section ?? '', [])).kids.add(s);
  }
  final list = byKey.values.toList()
    ..sort((a, b) {
      final r = app.gradeRank(a.klass).compareTo(app.gradeRank(b.klass));
      return r != 0 ? r : a.section.compareTo(b.section);
    });
  for (final c in list) {
    c.kids.sort(_byRoll);
  }
  return list;
}

// One test: an exam's subject in one class, with its marks.
class _Test {
  _Test(this.exam, this.klass, this.section, this.subject);
  final String exam, klass, section, subject;
  final marks = <(Student, num?, num?)>[];
  final by = <String>{};
  String at = '';
  String get key => '$exam|$klass|$section|$subject';
  int get entered => marks.where((m) => m.$2 != null && m.$3 != null).length;
  num? get max => marks.map((m) => m.$3).whereType<num>().firstOrNull;
  int? get avg {
    final got = marks.where((m) => m.$2 != null && m.$3 != null);
    if (got.isEmpty) return null;
    return _pct(got.fold<num>(0, (t, m) => t + m.$2!), got.fold<num>(0, (t, m) => t + m.$3!));
  }
}

List<_Test> _tests(AppState app, List<DbRow> rows) {
  final byId = {for (final s in app.students ?? const <Student>[]) s.id: s};
  final tests = <String, _Test>{};
  for (final r in rows) {
    final s = byId[r['student_id']];
    if (s == null) continue;
    final t = tests.putIfAbsent('${r['exam']}|${s.klass}|${s.section ?? ''}|${r['subject']}', () => _Test('${r['exam']}', s.klass, s.section ?? '', '${r['subject']}'));
    t.marks.add((s, r['marks'] as num?, r['max_marks'] as num?));
    final who = (r['updated_by'] ?? r['entered_by']) as String?;
    if (who != null) t.by.add(who);
    final at = '${r['updated_at'] ?? ''}';
    if (at.compareTo(t.at) > 0) t.at = at;
  }
  for (final t in tests.values) {
    t.marks.sort((a, b) => _byRoll(a.$1, b.$1));
  }
  return tests.values.toList();
}

String _day(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  return d == null ? '' : DateFormat('d MMM', 'en_IN').format(d);
}

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key, this.title});
  final Widget? title;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  List<DbRow>? rows;
  Map<String, String> names = {};
  String? error;
  String? sessionId;

  Future<void> _load(AppState app) async {
    final id = app.session?.id;
    if (id == null) return;
    setState(() => error = null);
    try {
      final got = await sessionResults(id);
      if (mounted) setState(() => rows = got);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load results. Check your internet and try again.');
    }
    staffNames(app.school.id).then((n) => mounted ? setState(() => names = n) : null, onError: (_) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app.session?.id != sessionId) {
      sessionId = app.session?.id;
      rows = null;
      _load(app);
    }
  }

  String _who(Set<String> emails) => emails.map((e) => names[e] ?? e.split('@').first).join(', ');

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tests = rows == null ? const <_Test>[] : _tests(app, rows!);
    return Scaffold(
      appBar: AppBar(title: widget.title ?? const Text('Results')),
      body: app.session == null
          ? const EmptyNote('Import your students first; results are kept per session.')
          : error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: () => _load(app)),
            )
          : rows == null || app.students == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : RefreshIndicator(
              onRefresh: () => _load(app),
              child: app.writesResults ? _Entry(app: app, tests: tests, who: _who, onSaved: () => _load(app)) : _Review(app: app, tests: tests, who: _who),
            ),
    );
  }
}

// ------------------------------------------------------------ entering ---

class _Entry extends StatefulWidget {
  const _Entry({required this.app, required this.tests, required this.who, required this.onSaved});
  final AppState app;
  final List<_Test> tests;
  final String Function(Set<String>) who;
  final VoidCallback onSaved;

  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  String? klass;
  final exam = TextEditingController();
  final subject = TextEditingController();
  final outOf = TextEditingController(text: '100');

  @override
  void dispose() {
    exam.dispose();
    subject.dispose();
    outOf.dispose();
    super.dispose();
  }

  Future<void> _open(_Class c, String exam, String subject, num max) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MarksSheet(app: widget.app, klass: c.klass, section: c.section, kids: c.kids, exam: exam.trim(), subject: subject.trim(), max: max),
      ),
    );
    if (saved == true) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final classes = _classes(app);
    final picked = classes.where((c) => c.key == klass).firstOrNull ?? (classes.length == 1 ? classes.first : null);
    final exams = {for (final t in widget.tests) t.exam}.toList()..sort();
    final subjects = {for (final t in widget.tests) t.subject}.toList()..sort();
    final max = num.tryParse(outOf.text);
    final ready = picked != null && exam.text.trim().isNotEmpty && subject.text.trim().isNotEmpty && max != null && max > 0;
    final recent = [...widget.tests]..sort((a, b) => b.at.compareTo(a.at));

    Widget suggest(List<String> all, TextEditingController to) {
      final typed = to.text.trim().toLowerCase();
      final shown = all.where((x) => x.toLowerCase() != typed && x.toLowerCase().contains(typed)).take(8).toList();
      if (shown.isEmpty) return const SizedBox(height: 4);
      return SizedBox(
        height: 46,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(top: 6),
          children: [for (final x in shown) PickChip(label: x, on: false, onTap: () => setState(() => to.text = x))],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (classes.isEmpty)
          const EmptyNote('No classes yet this session.')
        else
          Tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('New marks', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                if (classes.length > 1)
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [for (final c in classes) PickChip(label: app.classText(c.klass, c.section), on: picked?.key == c.key, onTap: () => setState(() => klass = c.key))],
                    ),
                  )
                else
                  Text(
                    app.classText(picked!.klass, picked.section),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: C.text2),
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: exam,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Exam', hintText: 'e.g. Unit Test 1', counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
                suggest(exams, exam),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: subject,
                            maxLength: 80,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'Subject', hintText: 'e.g. Maths', counterText: ''),
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 96,
                      child: TextField(
                        controller: outOf,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}(\.\d?)?'))],
                        decoration: const InputDecoration(labelText: 'Out of'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                suggest(subjects, subject),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(onPressed: ready ? () => _open(picked, exam.text, subject.text, max) : null, icon: const Icon(Icons.edit_note_rounded), label: const Text('Enter marks')),
                ),
              ],
            ),
          ),
        if (recent.isNotEmpty) ...[
          const SectionLabel('Entered this session'),
          Tile(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < recent.length; i++) ...[
                  if (i > 0) const Divider(),
                  _TestRow(
                    app: app,
                    test: recent[i],
                    title: '${recent[i].exam} · ${recent[i].subject}',
                    sub:
                        '${app.classText(recent[i].klass, recent[i].section)} · ${recent[i].entered} of ${classes.where((c) => c.klass == recent[i].klass && c.section == recent[i].section).firstOrNull?.kids.length ?? recent[i].marks.length}',
                    onTap: () {
                      final t = recent[i];
                      final c = classes.where((c) => c.klass == t.klass && c.section == t.section).firstOrNull;
                      if (c != null) _open(c, t.exam, t.subject, t.max ?? 100);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TestRow extends StatelessWidget {
  const _TestRow({required this.app, required this.test, required this.title, required this.sub, this.onTap, this.open = false});
  final AppState app;
  final _Test test;
  final String title, sub;
  final VoidCallback? onTap;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final avg = test.avg;
    final (fg, _) = _tone(avg);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: C.text3),
                  ),
                ],
              ),
            ),
            if (avg != null) ...[const SizedBox(width: 10), MiniRing(avg / 100, size: 40, color: fg)],
            const SizedBox(width: 4),
            Icon(open ? Icons.expand_less_rounded : Icons.chevron_right_rounded, color: C.text3, size: 20),
          ],
        ),
      ),
    );
  }
}

// One class's marks for a test: everyone on roll, with a box each. Marks
// already in are filled, so this also corrects them. Blank: not entered.
class MarksSheet extends StatefulWidget {
  const MarksSheet({super.key, required this.app, required this.klass, required this.section, required this.kids, required this.exam, required this.subject, required this.max});
  final AppState app;
  final String klass, section, exam, subject;
  final List<Student> kids;
  final num max;

  @override
  State<MarksSheet> createState() => _MarksSheetState();
}

class _MarksSheetState extends State<MarksSheet> {
  late final boxes = {for (final k in widget.kids) k.id: TextEditingController()};
  late final focus = {for (final k in widget.kids) k.id: FocusNode()};
  Map<String, String> before = {};
  bool loading = true;
  bool busy = false;
  bool savedAny = false;
  int saved = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in boxes.values) {
      c.dispose();
    }
    for (final f in focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await testResults(widget.app.session!.id, widget.exam, widget.subject);
      final got = {for (final r in rows) r['student_id']: r['marks'] == null ? '' : _num(r['marks'] as num)};
      for (final k in widget.kids) {
        boxes[k.id]!.text = got[k.id] ?? '';
      }
      before = {for (final k in widget.kids) k.id: boxes[k.id]!.text};
    } catch (_) {
      error = 'Couldn’t load this test’s marks. Check your internet.';
    }
    if (mounted) setState(() => loading = false);
  }

  List<String> get _changed => [
    for (final k in widget.kids)
      if (boxes[k.id]!.text != (before[k.id] ?? '')) k.id,
  ];

  void _flash(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  Future<void> _save() async {
    final changed = _changed;
    if (changed.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final app = widget.app;
      await saveClassResults(app.school.id, app.session!.id, widget.exam, widget.subject, widget.max, {for (final id in changed) id: boxes[id]!.text});
      before = {for (final k in widget.kids) k.id: boxes[k.id]!.text};
      saved = changed.where((id) => boxes[id]!.text.isNotEmpty).length;
      savedAny = true;
      HapticFeedback.mediumImpact();
    } catch (_) {
      error = 'Couldn’t save. Check your internet and try again.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<bool> _leave() async {
    if (_changed.isEmpty) return true;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text('The marks you typed here aren’t saved yet.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep editing')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Leave', style: TextStyle(color: C.danger)),
          ),
        ],
      ),
    );
    return go == true;
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final kids = widget.kids;
    final entered = kids.where((k) => boxes[k.id]!.text.isNotEmpty).length;
    final changed = _changed;
    return PopScope(
      canPop: changed.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _leave() && context.mounted) Navigator.of(context).pop(savedAny);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: () => Navigator.maybePop(context, savedAny)),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(app.classText(widget.klass, widget.section)),
              Text(
                '${widget.exam} · ${widget.subject} · out of ${_num(widget.max)}',
                style: const TextStyle(fontSize: 13, color: C.text3, fontWeight: FontWeight.w400),
              ),
            ],
          ),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  if (error != null) ...[ErrorNote(error!, onRetry: _load), const SizedBox(height: 12)],
                  Tile(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < kids.length; i++) ...[
                          if (i > 0) const Divider(),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Photo(student: kids[i], size: 38),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(kids[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                      if (kids[i].rollNo != null) Text('Roll ${kids[i].rollNo}', style: const TextStyle(fontSize: 12, color: C.text3)),
                                    ],
                                  ),
                                ),
                                SizedBox(
                                  width: 76,
                                  child: Semantics(
                                    label: '${kids[i].name} marks',
                                    child: TextField(
                                      controller: boxes[kids[i].id],
                                      focusNode: focus[kids[i].id],
                                      textAlign: TextAlign.center,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      textInputAction: i == kids.length - 1 ? TextInputAction.done : TextInputAction.next,
                                      onSubmitted: (_) => i == kids.length - 1 ? null : focus[kids[i + 1].id]!.requestFocus(),
                                      inputFormatters: [_MarkFormatter(widget.max, _flash)],
                                      onChanged: (_) => setState(() => saved = 0),
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                                      decoration: const InputDecoration(hintText: '–', contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 44,
                                  child: Text(' / ${_num(widget.max)}', style: const TextStyle(color: C.text3, fontSize: 13)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
        bottomNavigationBar: loading
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        saved > 0 && changed.isEmpty ? 'Saved $saved' : '$entered of ${kids.length} entered',
                        style: TextStyle(color: saved > 0 && changed.isEmpty ? C.success : C.text3, fontWeight: FontWeight.w500),
                      ),
                    ),
                    FilledButton.icon(onPressed: busy || changed.isEmpty ? null : _save, icon: const Icon(Icons.check_rounded), label: Text(busy ? 'Saving…' : 'Save marks')),
                  ],
                ),
              ),
      ),
    );
  }
}

// Stops a bad keystroke before it lands: over the maximum, or finer than a
// half mark (32 or 32.5).
class _MarkFormatter extends TextInputFormatter {
  _MarkFormatter(this.max, this.say);
  final num max;
  final void Function(String) say;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    final t = next.text;
    if (t.isEmpty) return next;
    if (!RegExp(r'^\d*\.?\d*$').hasMatch(t)) return old;
    final n = num.tryParse(t.endsWith('.') ? t.substring(0, t.length - 1) : t);
    if (n == null) return t == '.' ? old : next;
    if (n > max) {
      say('Marks can’t be more than ${_num(max)}');
      return old;
    }
    if ((n * 2) % 1 != 0 || RegExp(r'\.\d{2,}').hasMatch(t)) {
      say('Enter a whole number or a half mark, e.g. 32 or 32.5');
      return old;
    }
    return next;
  }
}

// ------------------------------------------------------------ reviewing ---

class _Review extends StatefulWidget {
  const _Review({required this.app, required this.tests, required this.who});
  final AppState app;
  final List<_Test> tests;
  final String Function(Set<String>) who;

  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  String? exam;
  String? open;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final size = {for (final c in _classes(app)) c.key: c.kids.length};
    // Latest exam first; classes in order, then subjects.
    final byExam = <String, List<_Test>>{};
    for (final t in widget.tests) {
      byExam.putIfAbsent(t.exam, () => []).add(t);
    }
    final exams = byExam.entries.map((e) {
      final list = e.value
        ..sort((a, b) {
          final r = app.gradeRank(a.klass).compareTo(app.gradeRank(b.klass));
          if (r != 0) return r;
          final s = a.section.compareTo(b.section);
          return s != 0 ? s : a.subject.compareTo(b.subject);
        });
      return (e.key, list, list.map((t) => t.at).fold('', (a, b) => b.compareTo(a) > 0 ? b : a));
    }).toList()..sort((a, b) => b.$3.compareTo(a.$3));

    if (exams.isEmpty) return ListView(children: const [EmptyNote('No results entered yet this session.')]);
    final shown = exam == null ? exams : exams.where((x) => x.$1 == exam).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (exams.length > 1)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                PickChip(label: 'All exams', on: exam == null, onTap: () => setState(() => exam = null)),
                for (final x in exams) PickChip(label: x.$1, on: exam == x.$1, onTap: () => setState(() => exam = x.$1)),
              ],
            ),
          ),
        _ReviewSummary(tests: [for (final x in shown) ...x.$2], size: size),
        for (final x in shown) ...[
          SectionLabel(x.$1),
          Tile(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < x.$2.length; i++) ...[
                  if (i > 0) const Divider(),
                  _TestRow(
                    app: app,
                    test: x.$2[i],
                    open: open == x.$2[i].key,
                    title: '${app.classText(x.$2[i].klass, x.$2[i].section)} · ${x.$2[i].subject}',
                    sub: [
                      '${x.$2[i].entered} of ${size['${x.$2[i].klass}|${x.$2[i].section}'] ?? x.$2[i].marks.length}',
                      if (x.$2[i].by.isNotEmpty) widget.who(x.$2[i].by),
                      _day(x.$2[i].at),
                    ].where((p) => p.isNotEmpty).join(' · '),
                    onTap: () => setState(() => open = open == x.$2[i].key ? null : x.$2[i].key),
                  ),
                  if (open == x.$2[i].key)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        children: [
                          for (final (s, marks, max) in x.$2[i].marks)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 30,
                                    child: Text(s.rollNo ?? '', style: const TextStyle(color: C.text3, fontSize: 13)),
                                  ),
                                  Expanded(child: Text(s.name, style: const TextStyle(fontSize: 14))),
                                  Text(
                                    marks == null ? 'Absent' : '${_num(marks)} / ${_num(max ?? 0)}',
                                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: marks == null ? C.text3 : _tone(_pct(marks, max)).$1),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// The top of the review: the average across the tests shown, how many
// tests, how many marks are in, and the tests under half.
class _ReviewSummary extends StatelessWidget {
  const _ReviewSummary({required this.tests, required this.size});
  final List<_Test> tests;
  final Map<String, int> size;

  @override
  Widget build(BuildContext context) {
    num got = 0, outOf = 0;
    var entered = 0, roll = 0;
    for (final t in tests) {
      for (final m in t.marks) {
        if (m.$2 != null && m.$3 != null) {
          got += m.$2!;
          outOf += m.$3!;
        }
      }
      entered += t.entered;
      roll += size['${t.klass}|${t.section}'] ?? t.marks.length;
    }
    final low = tests.where((t) => (t.avg ?? 100) < 50).length;
    return IndigoCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BigStat(label: 'Average score', value: outOf == 0 ? 0 : got * 100 / outOf, format: (v) => outOf == 0 ? '–' : '${v.round()}%', sub: plural(tests.length, 'test')),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: MiniStat(label: 'Marks in', value: roll == 0 ? 0 : entered * 100 / roll, format: (v) => '${v.round()}%')),
          const SizedBox(width: 8),
          Expanded(child: MiniStat(label: 'Entered', value: entered, format: count)),
          const SizedBox(width: 8),
          Expanded(child: MiniStat(label: 'Under 50%', value: low, format: (v) => v == 0 ? 'None' : plural(v.toInt(), 'test'), alert: low > 0)),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------ one student's ---

// A student's marks this session, exam by exam (from their profile).
class StudentResults extends StatefulWidget {
  const StudentResults({super.key, required this.app, required this.student});
  final AppState app;
  final Student student;

  @override
  State<StudentResults> createState() => _StudentResultsState();
}

class _StudentResultsState extends State<StudentResults> {
  List<DbRow>? rows;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final got = await studentResults(widget.student.id, widget.app.session!.id);
      if (mounted) setState(() => rows = got);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load results. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final byExam = <String, List<DbRow>>{};
    for (final r in rows ?? const <DbRow>[]) {
      byExam.putIfAbsent('${r['exam']}', () => []).add(r);
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.student.name)),
      body: error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: _load),
            )
          : rows == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : byExam.isEmpty
          ? const EmptyNote('No results for this session yet.')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                for (final e in byExam.entries) ...[SectionLabel(e.key), ExamCard(rows: e.value..sort((a, b) => '${a['subject']}'.compareTo('${b['subject']}')))],
              ],
            ),
    );
  }
}

// One exam: the total and percentage, then each subject (with its grade
// and the teacher's remark when there is one). isNew: marks changed since
// a parent last looked.
class ExamCard extends StatelessWidget {
  const ExamCard({super.key, required this.rows, this.isNew});
  final List<DbRow> rows;
  final bool Function(DbRow)? isNew;

  @override
  Widget build(BuildContext context) {
    final scored = rows.where((r) => r['marks'] != null && r['max_marks'] != null);
    final total = scored.fold<num>(0, (t, r) => t + (r['marks'] as num));
    final max = scored.fold<num>(0, (t, r) => t + (r['max_marks'] as num));
    final p = _pct(total, max);
    return Tile(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (max > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  MiniRing((p ?? 0) / 100, size: 58, color: _tone(p).$1),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Total', style: TextStyle(fontSize: 12.5, color: C.text3, fontWeight: FontWeight.w600)),
                      Text('${_num(total)} / ${_num(max)}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                    ]),
                  ),
                ],
              ),
            ),
          for (final r in rows) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: Text('${r['subject']}', style: const TextStyle(fontWeight: FontWeight.w500))),
                            if (isNew?.call(r) ?? false) ...[const SizedBox(width: 6), const Pill('New', color: C.danger, soft: C.dangerSoft)],
                          ],
                        ),
                        if ('${r['remarks'] ?? ''}'.trim().isNotEmpty)
                          Text('${r['remarks']}', style: const TextStyle(color: C.text3, fontSize: 12.5)),
                        if (_pct(r['marks'] as num?, r['max_marks'] as num?) case final v?)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, right: 14),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(value: v / 100, minHeight: 5, backgroundColor: C.surface2, color: _tone(v).$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if ('${r['grade'] ?? ''}'.trim().isNotEmpty)
                    Padding(padding: const EdgeInsets.only(right: 10), child: Text('${r['grade']}', style: TextStyle(color: C.brand, fontWeight: FontWeight.w700))),
                  Text(
                    r['marks'] == null ? 'Not entered' : '${_num(r['marks'] as num)}${r['max_marks'] == null ? '' : ' / ${_num(r['max_marks'] as num)}'}',
                    style: TextStyle(color: r['marks'] == null ? C.text3 : C.text, fontWeight: FontWeight.w600),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      _pct(r['marks'] as num?, r['max_marks'] as num?)?.let((v) => '$v%') ?? '',
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: C.text3, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
