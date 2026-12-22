import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/home_api.dart' show listHandIns;
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hand_ins.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import 'syllabus.dart';

// Homework, as on the web: teachers give it to a class (or some students in
// it) and parents see it in their app; leads see every class's, read only.

const _subjects = ['English', 'Hindi', 'Maths', 'EVS', 'Science', 'Social Studies', 'Punjabi', 'Sanskrit', 'Computer', 'GK', 'Drawing'];

String _dayText(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : DateFormat('EEE, d MMM', 'en_IN').format(d);
}

class ClassGroup {
  ClassGroup(this.klass, this.section, this.kids);
  final String klass;
  final String section;
  final List<Student> kids;
  String get key => '$klass|$section';
}

// The classes this person can set work for, from the students they see.
List<ClassGroup> classGroups(AppState app) {
  final byKey = <String, ClassGroup>{};
  for (final s in app.students ?? const <Student>[]) {
    if (s.klass.isEmpty || s.status != 'active') continue;
    byKey.putIfAbsent('${s.klass}|${s.section ?? ''}', () => ClassGroup(s.klass, s.section ?? '', [])).kids.add(s);
  }
  final list = byKey.values.toList()
    ..sort((a, b) {
      final r = app.gradeRank(a.klass).compareTo(app.gradeRank(b.klass));
      return r != 0 ? r : a.section.compareTo(b.section);
    });
  for (final c in list) {
    c.kids.sort((x, y) => x.name.compareTo(y.name));
  }
  return list;
}

// The students one piece of homework was given to.
List<Student> _given(List<ClassGroup> classes, DbRow h) {
  final some = {for (final x in (h['students'] as List?) ?? const []) '${(x as Map)['student_id']}'}, section = '${h['section'] ?? ''}';
  return [
    for (final c in classes)
      if (c.klass == h['class'] && (section.isEmpty || c.section == section))
        for (final k in c.kids)
          if (some.isEmpty || some.contains(k.id)) k,
  ];
}

class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({super.key, this.title, this.start = 'homework'});
  final Widget? title;
  final String start; // homework or syllabus

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  List<DbRow>? items;
  Map<String, Map<String, String>>? handIns; // homework: { student: 'in' or 'late' }
  String? error;
  String? sessionId;
  String? filter; // a class key, or null for every class
  late String view = widget.start; // or 'syllabus'
  String? syllabusClass; // one class at a time for the syllabus
  final _syllabus = GlobalKey<SyllabusViewState>();

  Future<void> _load(AppState app) async {
    final id = app.session?.id;
    if (id == null) return;
    setState(() => error = null);
    try {
      final got = await listHomework(app.school.id, id);
      if (mounted) setState(() => items = got);
      _loadHandIns(got);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load homework. Check your internet and try again.');
    }
  }

  // On its own: the homework shows whether or not this loads.
  Future<void> _loadHandIns(List<DbRow> of) async {
    try {
      final rows = await listHandIns([for (final h in of) '${h['id']}']);
      final by = <String, Map<String, String>>{};
      for (final r in rows) {
        (by['${r['homework_id']}'] ??= {})['${r['student_id']}'] = r['late'] == true ? 'late' : 'in';
      }
      if (mounted) setState(() => handIns = by);
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app.session?.id != sessionId) {
      sessionId = app.session?.id;
      items = null;
      _load(app);
    }
  }

  Future<void> _give(AppState app, List<ClassGroup> classes) async {
    final saved = await Navigator.of(context).push<DbRow>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => _GiveHomework(app: app, classes: classes, initial: filter)),
    );
    if (saved != null) setState(() => items = [saved, ...?items]);
  }

  Future<void> _remove(DbRow h) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this homework?'),
        content: const Text('Parents stop seeing it too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove', style: TextStyle(color: C.danger))),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await deleteHomework('${h['id']}');
      setState(() => items = items?.where((x) => x['id'] != h['id']).toList());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t remove that homework.')));
    }
  }

  bool _inFilter(DbRow h) {
    if (filter == null) return true;
    final [c, s] = filter!.split('|');
    return h['class'] == c && (h['section'] == null || s.isEmpty || h['section'] == s);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final classes = classGroups(app);
    final shown = (items ?? const <DbRow>[]).where(_inFilter).toList();
    final byDay = <String, List<DbRow>>{};
    for (final h in shown) {
      byDay.putIfAbsent('${h['created_at']}'.substring(0, 10), () => []).add(h);
    }
    final today = localDay();
    final gives = app.givesHomework && classes.isNotEmpty && app.session != null;
    final posts = app.writesPlanner && classes.isNotEmpty && app.session != null;
    Widget fab(String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FloatingActionButton.extended(
            onPressed: onTap,
            backgroundColor: C.brand,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            icon: const Icon(Icons.add_rounded),
            label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: widget.title ?? const Text('Homework'),
      ),
      floatingActionButton: view == 'syllabus'
          ? (posts ? fab('Post syllabus', () => _syllabus.currentState?.post()) : null)
          : (gives ? fab('Give homework', () => _give(app, classes)) : null),
      body: app.session == null
          ? const EmptyNote('Import your students first; homework is kept per session.')
          : view == 'syllabus'
          ? SyllabusView(key: _syllabus, app: app, groups: classes, on: syllabusClass ?? filter, onPick: (k) => setState(() => syllabusClass = k))
          : error != null && items == null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote(error!, onRetry: () => _load(app)))
              : items == null
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
                  : RefreshIndicator(
                      onRefresh: () => _load(app),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
                          if (classes.length > 1 && items!.isNotEmpty)
                            SizedBox(
                              height: 48,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                children: [
                                  PickChip(label: 'All classes', on: filter == null, onTap: () => setState(() => filter = null)),
                                  for (final c in classes) PickChip(label: app.classText(c.klass, c.section), on: filter == c.key, onTap: () => setState(() => filter = c.key)),
                                ],
                              ),
                            ),
                          if (shown.isNotEmpty) ...[
                            _Summary(items: shown, today: today, classes: {for (final h in shown) '${h['class']}|${h['section'] ?? ''}'}.length),
                            const SizedBox(height: 4),
                          ],
                          if (classes.isEmpty && app.givesHomework)
                            const EmptyNote('You don’t have any classes this session yet. Ask the school’s owner to assign your classes.')
                          else if (byDay.isEmpty)
                            EmptyNote(app.givesHomework ? 'No homework yet. Homework you give shows here and in parents’ Godview app the moment you send it.' : 'No homework yet. Homework teachers give shows here.')
                          else
                            for (final e in byDay.entries) ...[
                              SectionLabel(e.key == today ? 'Today' : _dayText(e.key)),
                              for (final h in e.value) ...[
                                _Card(
                                  app: app,
                                  h: h,
                                  kids: _given(classes, h),
                                  marks: handIns == null ? null : handIns!['${h['id']}'] ??= {},
                                  onRemove: app.givesHomework && '${h['created_by']}'.toLowerCase() == app.email ? () => _remove(h) : null,
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                        ],
                      ),
                    ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.app, required this.h, required this.kids, this.marks, this.onRemove});
  final List<Student> kids; // who it was given to
  final Map<String, String>? marks; // who has handed it in; null when that's not known
  final AppState app;
  final DbRow h;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final some = (h['students'] as List?)?.length ?? 0;
    final section = h['section'] as String?;
    final due = h['due_date'] as String?;
    return Tile(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        due == null
            ? Container(
                width: 46,
                height: 50,
                decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.menu_book_rounded, color: C.text3, size: 22),
              )
            : DateBlock(due, color: due.compareTo(localDay()) <= 0 ? C.danger : C.brand),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(
                  '${h['subject'] ?? 'Homework'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: -0.2),
                ),
              ),
              if (onRemove != null)
                SizedBox(
                  width: 34,
                  height: 30,
                  child: IconButton(padding: EdgeInsets.zero, onPressed: onRemove, tooltip: 'Remove homework', icon: const Icon(Icons.delete_outline_rounded, size: 19, color: C.text3)),
                ),
            ]),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              Pill(section == null ? '${app.gradeLabel('${h['class']}')} · all sections' : app.classText('${h['class']}', section), color: C.text2, soft: C.surface2),
              if (some > 0) Pill('For ${plural(some, 'student')}', color: C.brand, soft: C.brandSoft),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 10),
              child: Text('${h['body']}', style: const TextStyle(height: 1.45, fontSize: 14.5, color: C.text)),
            ),
            const SizedBox(height: 10),
            Text(
              [due == null ? 'No due date' : 'Due ${_dayText(due)}', '${h['author_name'] ?? h['created_by'] ?? ''}'].where((x) => x.isNotEmpty).join(' · '),
              style: const TextStyle(fontSize: 12.5, color: C.text3),
            ),
            if (marks case final m?) HandIns(key: ValueKey('hand-${h['id']}'), schoolId: app.school.id, homeworkId: '${h['id']}', kids: kids, marks: m, edits: app.givesHomework),
          ]),
        ),
      ]),
    );
  }
}

// The top of the list: what's due tomorrow, given today and this week.
class _Summary extends StatelessWidget {
  const _Summary({required this.items, required this.today, required this.classes});
  final List<DbRow> items;
  final String today;
  final int classes;

  @override
  Widget build(BuildContext context) {
    final tomorrow = localDay(DateTime.now().add(const Duration(days: 1)));
    final week = localDay(DateTime.now().subtract(const Duration(days: 6)));
    String made(DbRow h) => localDay(DateTime.tryParse('${h['created_at']}')?.toLocal());
    final dueTomorrow = items.where((h) => h['due_date'] == tomorrow).length;
    final givenToday = items.where((h) => made(h) == today).length;
    final thisWeek = items.where((h) => made(h).compareTo(week) >= 0).length;
    return IndigoCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BigStat(label: 'Due tomorrow', value: dueTomorrow, format: count, sub: DateFormat('EEE, d MMM', 'en_IN').format(DateTime.now().add(const Duration(days: 1)))),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: MiniStat(label: 'Given today', value: givenToday, format: count)),
          const SizedBox(width: 8),
          Expanded(child: MiniStat(label: 'This week', value: thisWeek, format: count)),
          const SizedBox(width: 8),
          Expanded(child: MiniStat(label: 'Classes', value: classes, format: count)),
        ]),
      ]),
    );
  }
}

// Class, subject, the work, when it's due; the whole class or some students.
class _GiveHomework extends StatefulWidget {
  const _GiveHomework({required this.app, required this.classes, this.initial});
  final AppState app;
  final List<ClassGroup> classes;
  final String? initial;

  @override
  State<_GiveHomework> createState() => _GiveHomeworkState();
}

class _GiveHomeworkState extends State<_GiveHomework> {
  late String target = widget.initial ?? widget.classes.first.key;
  final subject = TextEditingController();
  final body = TextEditingController();
  late String due = _plus(1);
  bool some = false;
  final picked = <String>{};
  bool busy = false;
  String? error;

  static String _plus(int days) => localDay(DateTime.now().add(Duration(days: days)));

  @override
  void dispose() {
    subject.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final group = widget.classes.firstWhere((c) => c.key == target);
    if (body.text.trim().isEmpty) return;
    if (some && picked.isEmpty) return setState(() => error = 'Pick at least one student, or send it to the whole class.');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final app = widget.app;
      final saved = await addHomework(app.school.id, app.session!.id,
          klass: group.klass, section: group.section, subject: subject.text, body: body.text, dueDate: due, studentIds: some ? picked.toList() : const []);
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop({...saved, 'author_name': app.displayName});
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t send the homework. Check you teach this class and try again.';
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.parse(due), firstDate: now, lastDate: DateTime(now.year + 1));
    if (d != null) setState(() => due = localDay(d));
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final group = widget.classes.firstWhere((c) => c.key == target, orElse: () => widget.classes.first);
    final typed = subject.text.trim().toLowerCase();
    final suggest = _subjects.where((x) => x.toLowerCase() != typed && x.toLowerCase().contains(typed)).take(typed.isEmpty ? 11 : 6).toList();
    final custom = due != _plus(1) && due != _plus(2);
    return Scaffold(
      appBar: AppBar(title: const Text('Give homework')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (widget.classes.length > 1)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  for (final c in widget.classes)
                    PickChip(
                      label: app.classText(c.klass, c.section),
                      on: c.key == group.key,
                      onTap: () => setState(() {
                        target = c.key;
                        picked.clear();
                      }),
                    ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text(app.classText(group.klass, group.section), style: const TextStyle(fontWeight: FontWeight.w600, color: C.text2)),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: subject,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Subject, e.g. Maths', counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          if (suggest.isNotEmpty)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 6),
                children: [for (final x in suggest) PickChip(label: x, on: false, onTap: () => setState(() => subject.text = x))],
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: body,
            minLines: 3,
            maxLines: 10,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Homework, e.g. Page 24, questions 1 to 10',
              counterText: '',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField), borderSide: const BorderSide(color: C.border)),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          const Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 6), child: Text('Due', style: TextStyle(color: C.text3, fontWeight: FontWeight.w500))),
          Wrap(children: [
            PickChip(label: 'Tomorrow', on: due == _plus(1), onTap: () => setState(() => due = _plus(1))),
            PickChip(label: 'Day after', on: due == _plus(2), onTap: () => setState(() => due = _plus(2))),
            PickChip(label: custom ? _dayText(due) : 'Pick a date', on: custom, onTap: _pickDate),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                some = !some;
                picked.clear();
              }),
              child: Text(some ? 'Send to the whole class (${group.kids.length}) instead' : 'Only for some students?'),
            ),
          ),
          if (some)
            Tile(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final k in group.kids)
                  CheckboxListTile(
                    value: picked.contains(k.id),
                    onChanged: (v) => setState(() => v == true ? picked.add(k.id) : picked.remove(k.id)),
                    secondary: Photo(student: k, size: 36),
                    title: Text(k.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                    activeColor: C.brand,
                    dense: true,
                  ),
              ]),
            ),
          if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: busy || body.text.trim().isEmpty ? null : _send,
          icon: const Icon(Icons.send_rounded, size: 18),
          label: Text(busy
              ? 'Sending…'
              : some
                  ? 'Send to ${picked.isEmpty ? 'selected' : plural(picked.length, 'student')}'
                  : 'Send to class'),
        ),
      ),
    );
  }
}
