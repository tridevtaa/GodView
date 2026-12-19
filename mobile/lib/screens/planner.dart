import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/calendar.dart';
import '../widgets/common.dart';
import 'homework.dart' show ClassGroup, classGroups;
import 'notices.dart' show DateLeaf;

// The Planner, as on the web: the school calendar, the exam datesheet and the
// weekly timetable. Who can change what is in AppState (editsCalendar,
// writesPlanner, setsTimetable); the database checks it again.

const subjects = ['English', 'Hindi', 'Maths', 'EVS', 'Science', 'Social Studies', 'Punjabi', 'Sanskrit', 'Computer', 'GK', 'Drawing'];
const _exams = ['Unit Test 1', 'Unit Test 2', 'Half Yearly', 'Term 1', 'Term 2', 'Final Exam'];
const _days = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat'};

String _longDay(String iso) => DateFormat('EEE, d MMM yyyy', 'en_IN').format(DateTime.parse(iso));

Future<String?> pickDay(BuildContext context, String? current, {String? from}) async {
  final now = DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: DateTime.tryParse(current ?? '') ?? DateTime.tryParse(from ?? '') ?? now,
    firstDate: DateTime.tryParse(from ?? '') ?? DateTime(now.year - 1),
    lastDate: DateTime(now.year + 2, 12, 31),
  );
  return d == null ? null : localDay(d);
}

void openPlanner(BuildContext context, AppState app, [String view = 'calendar']) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => AppScope(
      state: app,
      child: PlannerScreen(view: view),
    ),
  ),
);

// A row of class choices (one class at a time, as on the web).
class ClassChips extends StatelessWidget {
  const ClassChips({super.key, required this.app, required this.groups, required this.on, required this.onPick});
  final AppState app;
  final List<ClassGroup> groups;
  final String? on;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      children: [for (final g in groups) PickChip(label: app.classText(g.klass, g.section), on: on == g.key, onTap: () => onPick(g.key))],
    ),
  );
}

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({super.key, this.view = 'calendar'});
  final String view;

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  late String view = widget.view;
  String? klass; // the class picked for the datesheet and timetable

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final groups = classGroups(app);
    final group = groups.where((g) => g.key == klass).firstOrNull ?? groups.firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Planner'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              children: [
                for (final (k, l) in const [('calendar', 'Calendar'), ('datesheet', 'Datesheet'), ('timetable', 'Timetable')]) PickChip(label: l, on: view == k, onTap: () => setState(() => view = k)),
              ],
            ),
          ),
        ),
      ),
      body: switch (view) {
        'datesheet' => _Datesheet(app: app, groups: groups, group: group, onPick: (k) => setState(() => klass = k)),
        'timetable' => _Timetable(app: app, groups: groups, group: group, onPick: (k) => setState(() => klass = k)),
        _ => _Calendar(app: app),
      },
    );
  }
}

// -------------------------------------------------------------- calendar ---

class _Calendar extends StatefulWidget {
  const _Calendar({required this.app});
  final AppState app;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  List<DbRow>? events;
  List<Notice> notices = const [];
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.app.school.id;
    try {
      final got = await Future.wait([listCalendar(id), listNotices(id).catchError((_) => <Notice>[])]);
      if (mounted) {
        setState(() {
          events = got[0] as List<DbRow>;
          notices = got[1] as List<Notice>;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the calendar. Check your internet and try again.');
    }
  }

  Future<void> _edit([DbRow? row]) async {
    final got = await Navigator.of(context).push<(DbRow, bool)>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EventEditor(schoolId: widget.app.school.id, entry: row),
      ),
    );
    if (got == null || !mounted) return;
    final (saved, gone) = got;
    setState(() => events = [...?events?.where((e) => e['id'] != saved['id']), if (!gone) saved]..sort((a, b) => '${a['starts_on']}'.compareTo('${b['starts_on']}')));
  }

  @override
  Widget build(BuildContext context) {
    final edits = widget.app.editsCalendar;
    final list = events;
    return Scaffold(
      floatingActionButton: edits && list != null ? _Fab(label: 'Add to calendar', onTap: _edit) : null,
      body: list == null
          ? (error != null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: ErrorNote(error!, onRetry: _load),
                  )
                : const Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
          : CalendarAgenda(
              items: calendarItems(list, notices),
              onTap: edits ? (it) => _edit(it.row) : null,
              onRefresh: _load,
              bottom: 100,
              empty: edits ? 'Nothing on the calendar yet. Add holidays, exams and events; parents see them in their app.' : 'Nothing on the calendar yet.',
            ),
    );
  }
}

class _Fab extends StatelessWidget {
  const _Fab({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    onPressed: onTap,
    backgroundColor: C.brand,
    foregroundColor: Colors.white,
    shape: const StadiumBorder(),
    icon: const Icon(Icons.add_rounded),
    label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
  );
}

// Add or change a calendar entry: which kind, what, when (a day or a few),
// a short note, and who sees it. Pops (row, removed).
class EventEditor extends StatefulWidget {
  const EventEditor({super.key, required this.schoolId, this.entry});
  final String schoolId;
  final DbRow? entry;

  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  late final DbRow e = widget.entry ?? const {};
  late String kind = '${e['kind'] ?? 'event'}';
  late final title = TextEditingController(text: '${e['title'] ?? ''}');
  late final note = TextEditingController(text: '${e['note'] ?? ''}');
  late String start = '${e['starts_on'] ?? localDay()}';
  late String? end = e['ends_on'] as String?;
  late bool days = end != null;
  late bool parents = e['for_parents'] != false;
  bool busy = false;
  String? error;

  bool get _isNew => widget.entry == null;

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty) return setState(() => error = 'Give it a name.');
    if (days && (end == null || end!.compareTo(start) < 0)) return setState(() => error = 'Pick when it ends (not before it starts).');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await saveCalendarEvent(widget.schoolId, {
        'title': title.text,
        'kind': kind,
        'starts_on': start,
        'ends_on': days ? end : null,
        'note': note.text,
        'for_parents': parents,
      }, id: _isNew ? null : '${e['id']}');
      if (mounted) Navigator.of(context).pop((saved, false));
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _remove() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove from the calendar?'),
        content: Text(parents ? 'Parents stop seeing it too.' : 'Staff stop seeing it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove', style: TextStyle(color: C.danger)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    setState(() => busy = true);
    try {
      await deleteCalendarEvent('${e['id']}');
      if (mounted) Navigator.of(context).pop((e, true));
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t remove it. Check your connection.';
        });
      }
    }
  }

  Widget _dateButton(String label, String? iso, ValueChanged<String> onPick, {String? from}) => Expanded(
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
      onPressed: () async {
        final d = await pickDay(context, iso, from: from);
        if (d != null) onPick(d);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: C.text3, fontWeight: FontWeight.w500),
          ),
          Text(
            iso == null ? 'Pick a day' : _longDay(iso),
            style: const TextStyle(color: C.text, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const hints = {'holiday': 'e.g. Diwali holidays', 'exam': 'e.g. Half Yearly exams', 'meeting': 'e.g. Parent-teacher meeting'};
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add to the calendar' : 'Calendar entry'),
        actions: [
          if (!_isNew) IconButton(tooltip: 'Remove', onPressed: busy ? null : _remove, icon: const Icon(Icons.delete_outline_rounded)),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            runSpacing: 8,
            children: [
              for (final k in const ['holiday', 'exam', 'event', 'meeting', 'other']) PickChip(label: calKinds[k]!.$1, on: kind == k, onTap: () => setState(() => kind = k)),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: title,
            autofocus: _isNew,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'What', hintText: hints[kind] ?? 'e.g. Annual sports day', counterText: ''),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _dateButton(
                days ? 'From' : 'On',
                start,
                (d) => setState(() {
                  start = d;
                  if (end != null && end!.compareTo(d) < 0) end = d;
                }),
              ),
              if (days) ...[const SizedBox(width: 10), _dateButton('To', end, (d) => setState(() => end = d), from: start)],
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => days = !days), child: Text(days ? 'Just one day' : 'More than a day?')),
          ),
          TextField(
            controller: note,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'e.g. School closed', counterText: ''),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              PickChip(label: 'Parents & staff', on: parents, onTap: () => setState(() => parents = true)),
              PickChip(label: 'Staff only', on: !parents, onTap: () => setState(() => parents = false)),
            ],
          ),
          if (error != null) ...[const SizedBox(height: 16), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Saving…' : (_isNew ? 'Add' : 'Save'))),
      ),
    );
  }
}

// ------------------------------------------------------------- datesheet ---

class _Datesheet extends StatefulWidget {
  const _Datesheet({required this.app, required this.groups, required this.group, required this.onPick});
  final AppState app;
  final List<ClassGroup> groups;
  final ClassGroup? group;
  final ValueChanged<String> onPick;

  @override
  State<_Datesheet> createState() => _DatesheetState();
}

class _DatesheetState extends State<_Datesheet> {
  List<DbRow>? rows;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.app.session;
    if (s == null) return;
    try {
      final got = await listDatesheet(widget.app.school.id, s.id);
      if (mounted) {
        setState(() {
          rows = got;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the datesheet. Check your internet and try again.');
    }
  }

  Future<void> _add() async {
    final added = await Navigator.of(context).push<List<DbRow>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _AddExams(app: widget.app, groups: widget.groups, initial: widget.group?.key),
      ),
    );
    if (added != null && added.isNotEmpty && mounted) setState(() => rows = [...?rows, ...added]);
  }

  Future<void> _remove(DbRow d) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${d['subject']} (${d['exam_name']})?'),
        content: const Text('Parents stop seeing it too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove', style: TextStyle(color: C.danger)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await deleteDatesheetEntry('${d['id']}');
      if (mounted) setState(() => rows = rows?.where((x) => x['id'] != d['id']).toList());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t remove that exam.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app, g = widget.group;
    if (app.session == null) return const EmptyNote('Import your students first; the datesheet is kept per session.');
    if (g == null) return const EmptyNote('You don’t have any classes this session yet. Ask the school’s owner to assign your classes.');
    final today = localDay();
    final shown = (rows ?? const <DbRow>[]).where((d) => d['class'] == g.klass && (d['section'] == null || g.section.isEmpty || d['section'] == g.section)).toList()
      ..sort((a, b) => '${a['exam_date']}'.compareTo('${b['exam_date']}'));
    return Scaffold(
      floatingActionButton: app.writesPlanner && rows != null ? _Fab(label: 'Add exam', onTap: _add) : null,
      body: Column(
        children: [
          if (widget.groups.length > 1) ClassChips(app: app, groups: widget.groups, on: g.key, onPick: widget.onPick),
          Expanded(
            child: rows == null
                ? (error != null
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: ErrorNote(error!, onRetry: _load),
                        )
                      : const Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      children: [
                        if (shown.isEmpty)
                          EmptyNote(
                            app.writesPlanner
                                ? 'No exams for ${app.classText(g.klass, g.section)} yet. Add them; parents see the datesheet in their app.'
                                : 'No exams for ${app.classText(g.klass, g.section)} yet.',
                          )
                        else
                          for (final d in shown)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Opacity(
                                opacity: '${d['exam_date']}'.compareTo(today) < 0 ? 0.55 : 1,
                                child: Tile(
                                  padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                                  child: Row(
                                    children: [
                                      DateLeaf('${d['exam_date']}'),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${d['subject']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                            const SizedBox(height: 2),
                                            Text(
                                              [
                                                '${d['exam_name']}',
                                                if ('${d['start_time'] ?? ''}'.isNotEmpty) '${d['start_time']}',
                                                if (d['section'] == null && g.section.isNotEmpty) 'All sections',
                                                if ('${d['notes'] ?? ''}'.trim().isNotEmpty) '${d['notes']}',
                                              ].join(' · '),
                                              style: const TextStyle(color: C.text3, fontSize: 13),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (app.writesPlanner && ('${d['created_by']}'.toLowerCase() == app.email || app.isAdmin))
                                        IconButton(
                                          tooltip: 'Remove',
                                          onPressed: () => _remove(d),
                                          icon: const Icon(Icons.close_rounded, size: 20, color: C.text3),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// One exam at a time; the class and exam stay picked for the next subject.
// Pops the exams added.
class _AddExams extends StatefulWidget {
  const _AddExams({required this.app, required this.groups, this.initial});
  final AppState app;
  final List<ClassGroup> groups;
  final String? initial;

  @override
  State<_AddExams> createState() => _AddExamsState();
}

class _AddExamsState extends State<_AddExams> {
  late String target = widget.initial ?? widget.groups.first.key;
  bool whole = false;
  final exam = TextEditingController();
  final subject = TextEditingController();
  final time = TextEditingController();
  final notes = TextEditingController();
  String? date;
  bool noteOpen = false, busy = false;
  String? error;
  final added = <DbRow>[];

  @override
  void dispose() {
    for (final c in [exam, subject, time, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final g = widget.groups.firstWhere((g) => g.key == target);
    if (exam.text.trim().isEmpty || subject.text.trim().isEmpty || date == null) return setState(() => error = 'Fill in the exam, subject and date.');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await addDatesheetEntry(
        widget.app.school.id,
        widget.app.session!.id,
        klass: g.klass,
        section: whole ? null : g.section,
        examName: exam.text,
        subject: subject.text,
        examDate: date!,
        startTime: time.text,
        notes: notes.text,
      );
      setState(() {
        added.add(saved);
        subject.clear();
        notes.clear();
        date = null;
        noteOpen = false;
        busy = false;
      });
    } catch (_) {
      setState(() {
        busy = false;
        error = 'Couldn’t add the exam. Check you teach this class and try again.';
      });
    }
  }

  Widget _suggest(TextEditingController c, List<String> options) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [for (final o in options) PickChip(label: o, on: c.text == o, onTap: () => setState(() => c.text = o))],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final g = widget.groups.firstWhere((g) => g.key == target);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) Navigator.of(context).pop(added);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Add exams')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
          children: [
            if (widget.groups.length > 1) ClassChips(app: app, groups: widget.groups, on: target, onPick: (k) => setState(() => target = k)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (app.isAdmin && g.section.isNotEmpty)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: whole,
                      onChanged: (v) => setState(() => whole = v ?? false),
                      title: Text('All sections of ${app.classText(g.klass)}'),
                    ),
                  if (added.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Added ${added.map((d) => d['subject']).join(', ')}. Keep going, or Done.',
                        style: const TextStyle(color: C.success, fontWeight: FontWeight.w500),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: exam,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Exam', hintText: 'e.g. Half Yearly', counterText: ''),
                    onChanged: (_) => setState(() {}),
                  ),
                  _suggest(exam, _exams),
                  const SizedBox(height: 14),
                  TextField(
                    controller: subject,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Subject', hintText: 'e.g. Maths', counterText: ''),
                    onChanged: (_) => setState(() {}),
                  ),
                  _suggest(subject, subjects),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                          onPressed: () async {
                            final d = await pickDay(context, date);
                            if (d != null) setState(() => date = d);
                          },
                          icon: const Icon(Icons.event_outlined, size: 18),
                          label: Text(date == null ? 'Date' : _longDay(date!)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: time,
                          maxLength: 20,
                          decoration: const InputDecoration(labelText: 'Time', hintText: '9:00 am', counterText: ''),
                        ),
                      ),
                    ],
                  ),
                  if (noteOpen)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: TextField(
                        controller: notes,
                        maxLength: 500,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(labelText: 'Note', hintText: 'e.g. Bring a geometry box', counterText: ''),
                      ),
                    )
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: () => setState(() => noteOpen = true), child: const Text('Add a note')),
                    ),
                  if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => Navigator.of(context).pop(added), child: Text(added.isEmpty ? 'Cancel' : 'Done')),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Adding…' : (added.isEmpty ? 'Add exam' : 'Add next'))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- timetable ---

class _Timetable extends StatefulWidget {
  const _Timetable({required this.app, required this.groups, required this.group, required this.onPick});
  final AppState app;
  final List<ClassGroup> groups;
  final ClassGroup? group;
  final ValueChanged<String> onPick;

  @override
  State<_Timetable> createState() => _TimetableState();
}

class _TimetableState extends State<_Timetable> {
  List<DbRow>? slots;
  Map<String, String> names = const {};
  String? error;
  int day = DateTime.now().weekday.clamp(1, 6);
  int extra = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.app.session;
    if (s == null) return;
    try {
      final got = await listTimetable(widget.app.school.id, s.id);
      final who = await staffNames(widget.app.school.id).catchError((_) => <String, String>{});
      if (mounted) {
        setState(() {
          slots = got;
          names = who;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the timetable. Check your internet and try again.');
    }
  }

  Future<void> _edit(ClassGroup g, int period, DbRow? slot) async {
    final got = await showModalBottomSheet<(DbRow?, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PeriodSheet(app: widget.app, group: g, day: day, period: period, slot: slot, names: names),
    );
    if (got == null || !mounted) return;
    final (saved, gone) = got;
    bool same(DbRow s) => s['class'] == g.klass && '${s['section'] ?? ''}' == g.section && s['day_of_week'] == day && s['period_no'] == period;
    setState(() => slots = [...?slots?.where((s) => !same(s)), if (!gone && saved != null) saved]);
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app, g = widget.group;
    if (app.session == null) return const EmptyNote('Import your students first; the timetable is kept per session.');
    if (g == null) return const EmptyNote('You don’t have any classes this session yet. Ask the school’s owner to assign your classes.');
    final edits = app.setsTimetable(g.klass, g.section);
    final mine = (slots ?? const <DbRow>[]).where((s) => s['class'] == g.klass && '${s['section'] ?? ''}' == g.section).toList();
    final today = {for (final s in mine.where((s) => s['day_of_week'] == day)) (s['period_no'] as num).toInt(): s};
    final most = mine.fold<int>(0, (m, s) => (s['period_no'] as num).toInt() > m ? (s['period_no'] as num).toInt() : m);
    final count = edits ? [8 + extra, most].reduce((a, b) => a > b ? a : b) : most;
    String teacher(String? email) => email == null ? '' : (names[email] ?? email.split('@').first);
    return Column(
      children: [
        if (widget.groups.length > 1) ClassChips(app: app, groups: widget.groups, on: g.key, onPick: widget.onPick),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            children: [for (final e in _days.entries) PickChip(label: e.value, on: day == e.key, onTap: () => setState(() => day = e.key))],
          ),
        ),
        Expanded(
          child: slots == null
              ? (error != null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: ErrorNote(error!, onRetry: _load),
                      )
                    : const Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                    children: [
                      if (count == 0)
                        EmptyNote('No timetable for ${app.classText(g.klass, g.section)} yet. The class teacher or an admin sets it.')
                      else ...[
                        Tile(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Column(
                            children: [
                              for (var p = 1; p <= count; p++) ...[
                                if (p > 1) const Divider(indent: 12, endIndent: 12),
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: edits ? () => _edit(g, p, today[p]) : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 30,
                                          child: Text(
                                            '$p',
                                            style: const TextStyle(color: C.text3, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        Expanded(
                                          child: today[p] == null
                                              ? Text(
                                                  edits ? 'Add a subject' : 'Free',
                                                  style: TextStyle(color: edits ? C.brand : C.text3, fontWeight: edits ? FontWeight.w500 : null),
                                                )
                                              : Text('${today[p]!['subject']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                        ),
                                        if (today[p] != null) Text(teacher(today[p]!['teacher_email'] as String?), style: const TextStyle(color: C.text3, fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (edits)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(onPressed: () => setState(() => extra++), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Another period')),
                          ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

// One period: the subject and (optionally) who teaches it. Pops (row, cleared).
class _PeriodSheet extends StatefulWidget {
  const _PeriodSheet({required this.app, required this.group, required this.day, required this.period, required this.slot, required this.names});
  final AppState app;
  final ClassGroup group;
  final int day, period;
  final DbRow? slot;
  final Map<String, String> names;

  @override
  State<_PeriodSheet> createState() => _PeriodSheetState();
}

class _PeriodSheetState extends State<_PeriodSheet> {
  late final subject = TextEditingController(text: '${widget.slot?['subject'] ?? ''}');
  late String? teacher = widget.slot?['teacher_email'] as String?;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    subject.dispose();
    super.dispose();
  }

  Future<void> _run(Future<(DbRow?, bool)> Function() job) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await job();
      if (mounted) Navigator.of(context).pop(r);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save that period. Check you’re this class’s class teacher and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app, g = widget.group;
    final school = app.school.id, session = app.session!.id;
    final people = widget.names.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${_days[widget.day]} · Period ${widget.period}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Text(app.classText(g.klass, g.section), style: const TextStyle(color: C.text3)),
          const SizedBox(height: 16),
          TextField(
            controller: subject,
            autofocus: widget.slot == null,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Subject', counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [for (final o in subjects) PickChip(label: o, on: subject.text == o, onTap: () => setState(() => subject.text = o))],
              ),
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            initialValue: people.any((p) => p.key == teacher) ? teacher : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Teacher (optional)'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('No one set')),
              for (final p in people)
                DropdownMenuItem<String?>(
                  value: p.key,
                  child: Text(p.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => teacher = v),
          ),
          if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
          const SizedBox(height: 18),
          Row(
            children: [
              if (widget.slot != null) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => _run(() async {
                            await deleteTimetableSlot(school, session, klass: g.klass, section: g.section, day: widget.day, period: widget.period);
                            return (null, true);
                          }),
                    child: const Text('Clear', style: TextStyle(color: C.danger)),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: busy || subject.text.trim().isEmpty
                      ? null
                      : () => _run(
                          () async => (
                            await saveTimetableSlot(school, session, klass: g.klass, section: g.section, day: widget.day, period: widget.period, subject: subject.text, teacherEmail: teacher),
                            false,
                          ),
                        ),
                  child: Text(busy ? 'Saving…' : 'Save'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- on Home ---

// The next exam and the next thing on the calendar, side by side.
class PlannerTiles extends StatefulWidget {
  const PlannerTiles({super.key, required this.app});
  final AppState app;

  @override
  State<PlannerTiles> createState() => _PlannerTilesState();
}

class _PlannerTilesState extends State<PlannerTiles> {
  List<DbRow>? exams;
  List<CalItem>? items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = widget.app;
    final s = app.session;
    final got = await Future.wait<Object>([
      if (s != null) listDatesheet(app.school.id, s.id).catchError((_) => <DbRow>[]) else Future.value(<DbRow>[]),
      listCalendar(app.school.id).catchError((_) => <DbRow>[]),
      listNotices(app.school.id).catchError((_) => <Notice>[]),
    ]);
    if (mounted) {
      setState(() {
        exams = got[0] as List<DbRow>;
        items = calendarItems(got[1] as List<DbRow>, got[2] as List<Notice>);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = localDay();
    final next = ((exams ?? const <DbRow>[]).where((d) => '${d['exam_date']}'.compareTo(today) >= 0).toList()..sort((a, b) => '${a['exam_date']}'.compareTo('${b['exam_date']}'))).firstOrNull;
    final event = (items ?? const <CalItem>[]).where((it) => it.last.compareTo(today) >= 0).firstOrNull;
    String when(String iso) {
      final n = DateTime.parse(iso).difference(DateTime.parse(today)).inDays;
      return n <= 0 ? 'Today' : (n == 1 ? 'Tomorrow' : DateFormat('EEE, d MMM', 'en_IN').format(DateTime.parse(iso)));
    }

    Widget tile(IconChip chip, String label, String? value, String sub, String view) => Expanded(
      child: Tile(
        onTap: () => openPlanner(context, widget.app, view),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            chip,
            const SizedBox(height: 14),
            Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2),
            ),
            const SizedBox(height: 4),
            Text(
              value ?? '…',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.2),
            ),
            const SizedBox(height: 4),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: C.text3),
            ),
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tile(const IconChip(Icons.event_rounded), 'Coming up', items == null ? null : (event?.title ?? 'Nothing yet'), event == null ? 'School calendar' : when(event.start), 'calendar'),
            const SizedBox(width: 12),
            tile(
              const IconChip(Icons.edit_note_rounded, color: C.warning, soft: C.warningSoft),
              next == null ? 'Datesheet' : 'Next exam',
              exams == null ? null : (next == null ? 'No exams yet' : '${next['subject']}'),
              next == null ? 'And the timetable' : when('${next['exam_date']}'),
              'datesheet',
            ),
          ],
        ),
      ),
    );
  }
}
