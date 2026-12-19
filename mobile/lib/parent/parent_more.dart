import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../push.dart' as push;
import '../screens/notices.dart';
import '../screens/results.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'parent_api.dart';
import 'parent_home.dart';
import 'parent_state.dart';

// The rest of the parent app: Results (a tab), Syllabus (in Homework), the
// Datesheet and Timetable, the school Calendar, and the parent's profile.

// Loads a list once per child, with an error and a retry (like the web's useLoad).
class _Load<T> extends StatefulWidget {
  const _Load({super.key, required this.load, required this.builder, this.empty});
  final Future<List<T>> Function() load;
  final Widget Function(List<T> items, Future<void> Function() reload) builder;
  final String? empty;

  @override
  State<_Load<T>> createState() => _LoadState<T>();
}

class _LoadState<T> extends State<_Load<T>> {
  List<T>? items;
  String? error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final got = await widget.load();
      if (mounted) {
        setState(() {
          items = got;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load this. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    if (list == null) {
      return error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: _run),
            )
          : const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    if (list.isEmpty && widget.empty != null) {
      return RefreshIndicator(
        onRefresh: _run,
        child: ListView(children: [EmptyNote(widget.empty!)]),
      );
    }
    return RefreshIndicator(onRefresh: _run, child: widget.builder(list, _run));
  }
}

// A row of choices under the title (Homework | Syllabus, Datesheet | Timetable).
PreferredSizeWidget switchBar(List<(String, String)> views, String on, ValueChanged<String> pick) => PreferredSize(
  preferredSize: const Size.fromHeight(50),
  child: SizedBox(
    height: 50,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      children: [for (final (k, l) in views) PickChip(label: l, on: on == k, onTap: () => pick(k))],
    ),
  ),
);

Widget childTitle(ParentState st, String text) {
  final many = (st.children?.length ?? 0) > 1;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text),
      if (many)
        Text(
          st.child!.name,
          style: const TextStyle(fontSize: 12.5, color: C.text3, fontWeight: FontWeight.w400),
        ),
    ],
  );
}

// --------------------------------------------------------------- results ---

class ParentResults extends StatelessWidget {
  const ParentResults({super.key});

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final child = st.child!;
    return Scaffold(
      appBar: AppBar(title: childTitle(st, 'Results')),
      body: _Load<DbRow>(
        key: ValueKey(child.id),
        load: () async => child.sessionId == null ? <DbRow>[] : await studentResults(child.id, child.sessionId!),
        empty: 'No results yet. Marks show up here once the school enters them.',
        builder: (rows, _) {
          // Exams, the latest entered first; subjects in order within each.
          final byExam = <String, List<DbRow>>{};
          for (final r in rows) {
            byExam.putIfAbsent('${r['exam']}', () => []).add(r);
          }
          String latest(List<DbRow> l) => l.map((r) => '${r['updated_at'] ?? ''}').reduce((a, b) => a.compareTo(b) > 0 ? a : b);
          final exams = byExam.entries.toList()..sort((a, b) => latest(b.value).compareTo(latest(a.value)));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
            children: [
              for (final e in exams) ...[
                SectionLabel(e.key),
                ExamCard(rows: e.value..sort((a, b) => '${a['subject']}'.compareTo('${b['subject']}')), isNew: (r) => st.isNew('results', r['updated_at'])),
              ],
            ],
          );
        },
      ),
    );
  }
}

// -------------------------------------------------------------- syllabus ---

// Unit by unit, grouped by subject, as the teachers posted it.
class SyllabusList extends StatelessWidget {
  const SyllabusList({super.key, required this.child});
  final Child child;

  @override
  Widget build(BuildContext context) {
    return _Load<DbRow>(
      key: ValueKey('syllabus-${child.id}'),
      load: () => childSyllabus(child.id),
      empty: 'No syllabus yet. It shows up here as soon as the teachers post it.',
      builder: (rows, _) {
        final bySubject = <String, List<DbRow>>{};
        for (final y in rows) {
          bySubject.putIfAbsent('${y['subject'] ?? 'General'}', () => []).add(y);
        }
        final subjects = bySubject.keys.toList()..sort();
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          itemCount: subjects.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final units = bySubject[subjects[i]]!;
            final authors = {
              for (final y in units)
                if (y['author_name'] != null) '${y['author_name']}',
            };
            return Tile(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(subjects[i], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                      if (authors.length == 1) Text('By ${authors.first}', style: const TextStyle(color: C.text3, fontSize: 12.5)),
                    ],
                  ),
                  for (final y in units) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Pill('${y['unit'] ?? ''}'.trim().isEmpty ? 'General' : '${y['unit']}', color: C.brand, soft: C.brandSoft),
                        if ('${y['chapter'] ?? ''}'.trim().isNotEmpty) Text('${y['chapter']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (authors.length > 1 && y['author_name'] != null) Text('By ${y['author_name']}', style: const TextStyle(color: C.text3, fontSize: 12.5)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if ('${y['unit'] ?? ''}'.trim().isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in '${y['body'] ?? ''}'.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty))
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
                              child: Text(t, style: const TextStyle(fontSize: 13)),
                            ),
                        ],
                      )
                    else
                      Text('${y['body'] ?? ''}', style: const TextStyle(height: 1.4)),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ------------------------------------------------- datesheet & timetable ---

void openDatesheet(BuildContext context, ParentState st) {
  st.enter('datesheet');
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ParentScope(state: st, child: const DatesheetScreen()),
    ),
  );
}

class DatesheetScreen extends StatefulWidget {
  const DatesheetScreen({super.key});

  @override
  State<DatesheetScreen> createState() => _DatesheetScreenState();
}

class _DatesheetScreenState extends State<DatesheetScreen> {
  String view = 'datesheet';

  static const _days = {1: 'Monday', 2: 'Tuesday', 3: 'Wednesday', 4: 'Thursday', 5: 'Friday', 6: 'Saturday', 7: 'Sunday'};

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final child = st.child!;
    final today = localDay();
    return Scaffold(
      appBar: AppBar(
        title: childTitle(st, view == 'datesheet' ? 'Datesheet' : 'Timetable'),
        bottom: switchBar(const [('datesheet', 'Datesheet'), ('timetable', 'Timetable')], view, (v) => setState(() => view = v)),
      ),
      body: view == 'datesheet'
          ? _Load<DbRow>(
              key: ValueKey('ds-${child.id}'),
              load: () => childDatesheet(child.id),
              empty: 'No exams on the datesheet yet. The exam schedule shows up here as soon as the school sets it.',
              builder: (rows, _) {
                final list = [...rows]..sort((a, b) => '${a['exam_date']}'.compareTo('${b['exam_date']}'));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final d = list[i];
                    final past = '${d['exam_date']}'.compareTo(today) < 0;
                    return Opacity(
                      opacity: past ? 0.55 : 1,
                      child: Tile(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            DateLeaf('${d['exam_date']}'),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text('${d['subject']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                      if (st.isNew('datesheet', d['created_at'])) const Pill('New', color: C.danger, soft: C.dangerSoft),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      shortDay('${d['exam_date']}', 'EEEE'),
                                      if (d['start_time'] != null) '${d['start_time']}',
                                      '${d['exam_name'] ?? ''}',
                                      if ('${d['notes'] ?? ''}'.trim().isNotEmpty) '${d['notes']}',
                                    ].where((x) => x.isNotEmpty).join(' · '),
                                    style: const TextStyle(color: C.text3, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            )
          : _Load<DbRow>(
              key: ValueKey('tt-${child.id}'),
              load: () => childTimetable(child.id),
              empty: 'No timetable yet. The weekly timetable shows up here as soon as the school sets it.',
              builder: (rows, _) {
                final days = {for (final r in rows) (r['day_of_week'] as num).toInt()}.toList()..sort();
                final now = DateTime.now().weekday;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  children: [
                    for (final day in days) ...[
                      SectionLabel(day == now ? '${_days[day]} (today)' : _days[day] ?? ''),
                      Tile(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Column(
                          children: [
                            for (final (i, x) in (rows.where((r) => r['day_of_week'] == day).toList()..sort((a, b) => (a['period_no'] as num).compareTo(b['period_no'] as num))).indexed) ...[
                              if (i > 0) const Divider(),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 30,
                                      child: Text(
                                        '${x['period_no']}',
                                        style: const TextStyle(color: C.text3, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text('${x['subject']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                    ),
                                    if (x['teacher_name'] != null) Text('${x['teacher_name']}', style: const TextStyle(color: C.text3, fontSize: 13)),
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
              },
            ),
    );
  }
}

// -------------------------------------------------------------- calendar ---

// One entry on the calendar: a school event, or a notice with a date.
class CalItem {
  CalItem(this.title, this.kind, this.start, this.end, this.note);
  final String title, kind, start;
  final String? end, note;
  String get last => end ?? start;
}

const calKinds = {
  'holiday': ('Holiday', C.success, C.successSoft),
  'exam': ('Exam', C.danger, C.dangerSoft),
  'event': ('Event', C.brand, C.brandSoft),
  'meeting': ('Meeting', C.warning, C.warningSoft),
  'other': ('Other', C.text2, C.surface2),
  'notice': ('Notice', C.text2, C.surface2),
};

Future<List<CalItem>> loadCalendar(String schoolId) async {
  final got = await Future.wait([schoolCalendar(schoolId), listNotices(schoolId).catchError((_) => <Notice>[])]);
  return [
    for (final e in got[0] as List<DbRow>) CalItem('${e['title']}', '${e['kind'] ?? 'event'}', '${e['starts_on']}', e['ends_on'] as String?, e['note'] as String?),
    for (final n in got[1] as List<Notice>)
      if (n.eventOn != null && n.forParents) CalItem(n.title, 'notice', n.eventOn!, null, null),
  ]..sort((a, b) => a.start.compareTo(b.start));
}

void openCalendar(BuildContext context, ParentState st) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => ParentScope(state: st, child: const CalendarScreen()),
  ),
);

// What's coming at school, month by month (earlier ones on request).
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  bool earlier = false;

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final child = st.child!;
    final today = localDay();
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: _Load<CalItem>(
        key: ValueKey(child.schoolId),
        load: () => loadCalendar(child.schoolId),
        empty: 'Nothing on the calendar yet. Holidays, exams and events show up here.',
        builder: (items, _) {
          final past = items.where((it) => it.last.compareTo(today) < 0).toList();
          final shown = earlier ? items : items.where((it) => it.last.compareTo(today) >= 0).toList();
          final months = <String, List<CalItem>>{};
          for (final it in shown) {
            months.putIfAbsent(it.start.substring(0, 7), () => []).add(it);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              if (past.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => setState(() => earlier = !earlier), child: Text(earlier ? 'Hide earlier' : 'Show earlier (${past.length})')),
                ),
              if (shown.isEmpty) const EmptyNote('Nothing coming up.'),
              for (final m in months.entries) ...[
                SectionLabel(DateFormat('MMMM yyyy', 'en_IN').format(DateTime.parse('${m.key}-01'))),
                Tile(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(
                    children: [
                      for (final (i, it) in m.value.indexed) ...[
                        if (i > 0) const Divider(),
                        Opacity(
                          opacity: it.last.compareTo(today) < 0 ? 0.5 : 1,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DateLeaf(it.start),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(it.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Pill(calKinds[it.kind]?.$1 ?? it.kind, color: calKinds[it.kind]?.$2 ?? C.text2, soft: calKinds[it.kind]?.$3 ?? C.surface2),
                                          if (it.end != null && it.end != it.start) Text('${shortDay(it.start)} to ${shortDay(it.end)}', style: const TextStyle(color: C.text3, fontSize: 13)),
                                        ],
                                      ),
                                      if ((it.note ?? '').trim().isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text(it.note!, style: const TextStyle(color: C.text2, height: 1.35)),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// --------------------------------------------------------------- profile ---

void openProfile(BuildContext context, ParentState st) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => ParentScope(state: st, child: const ParentProfile()),
  ),
);

const _relation = {'father': 'Father', 'mother': 'Mother', 'guardian': 'Guardian'};

// The parent's own details (Parent ID, photo, name, email, ID last 4,
// address), the children linked to them, and deleting the account.
class ParentProfile extends StatefulWidget {
  const ParentProfile({super.key});

  @override
  State<ParentProfile> createState() => _ParentProfileState();
}

class _ParentProfileState extends State<ParentProfile> {
  DbRow? me;
  bool loaded = false, photoBusy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await myGuardian();
      if (mounted) {
        setState(() {
          me = got;
          loaded = true;
          error = got == null ? 'No profile found for this number.' : null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loaded = true;
          error = 'Couldn’t load your profile. Check your internet and try again.';
        });
      }
    }
  }

  Future<void> _photo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 480, maxHeight: 480, imageQuality: 82);
    if (file == null) return;
    setState(() => photoBusy = true);
    try {
      final url = await saveMyGuardianPhoto(me!, await file.readAsBytes());
      if (mounted) setState(() => me = {...me!, 'photo_src': url});
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t change the photo. Try again.')));
    }
    if (mounted) setState(() => photoBusy = false);
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<DbRow>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _EditDetails(me: me!)));
    if (saved != null && mounted) setState(() => me = {...me!, ...saved});
  }

  Future<void> _delete() async {
    final typed = TextEditingController();
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Delete your account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This can’t be undone. It removes your sign-in, your photo and the details you added, and notifications on your phones. Attendance, results, fees and messages stay with the school.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: typed,
                decoration: const InputDecoration(hintText: 'Type DELETE'),
                onChanged: (_) => set(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
            TextButton(
              onPressed: typed.text.trim().toUpperCase() == 'DELETE' ? () => Navigator.pop(c, true) : null,
              child: const Text('Delete', style: TextStyle(color: C.danger)),
            ),
          ],
        ),
      ),
    );
    typed.dispose();
    if (sure != true) return;
    try {
      await deleteMyAccount();
      await push.signOut();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t delete the account. Try again, or ask the school office.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final m = me;
    final kids = {for (final c in st.children ?? const <Child>[]) c.id: c};
    String phone(String? p) => (p ?? '').replaceFirstMapped(RegExp(r'^\+?91(\d{5})(\d{5})$'), (x) => '+91 ${x[1]} ${x[2]}');
    final idLast4 = m?['id_last4'] as String?;
    final facts = m == null
        ? const <(IconData, String, String?)>[]
        : [
            (Icons.badge_outlined, 'Parent ID', m['ref_no'] as String?),
            (Icons.phone_outlined, 'Contact number', phone(m['phone'] as String? ?? st.me)),
            (Icons.mail_outline_rounded, 'Email', m['email'] as String?),
            (Icons.credit_card_outlined, 'Aadhaar / PAN', idLast4 == null ? null : '${m['id_type'] == 'pan' ? 'PAN' : 'Aadhaar'} ending $idLast4'),
            (Icons.home_outlined, 'Address', m['address'] as String?),
          ];
    final photo = m?['photo_src'] as String?;
    final name = '${m?['name'] ?? ''}'.trim();
    return Scaffold(
      appBar: AppBar(
        title: const Text('My profile'),
        actions: [
          if (m != null) TextButton(onPressed: _edit, child: const Text('Edit')),
          const SizedBox(width: 8),
        ],
      ),
      body: !loaded
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : m == null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error ?? '', onRetry: _load),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: photoBusy ? null : _photo,
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 36,
                            backgroundColor: C.brandSoft,
                            foregroundImage: photo == null ? null : NetworkImage(photo),
                            child: Text(
                              initials(name.isEmpty ? 'Parent' : name),
                              style: const TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 22),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: C.surface,
                                shape: BoxShape.circle,
                                border: Border.all(color: C.border),
                              ),
                              child: photoBusy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_camera_outlined, size: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name.isEmpty ? 'Your name' : name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          Text('Parent', style: const TextStyle(color: C.text3)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SectionLabel('Your details'),
                Tile(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      for (final (i, f) in facts.indexed) ...[
                        if (i > 0) const Divider(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              Icon(f.$1, size: 20, color: C.text3),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      f.$3 == null || f.$3!.isEmpty ? 'Not added' : f.$3!,
                                      style: TextStyle(fontWeight: FontWeight.w500, color: f.$3 == null || f.$3!.isEmpty ? C.text3 : C.text),
                                    ),
                                    Text(f.$2, style: const TextStyle(color: C.text3, fontSize: 12)),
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
                if ((m['children'] as List?)?.isNotEmpty ?? false) ...[
                  const SectionLabel('Your children'),
                  Tile(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Column(
                      children: [
                        for (final (i, c) in (m['children'] as List).cast<Map>().indexed) ...[
                          if (i > 0) const Divider(),
                          InkWell(
                            onTap: kids.containsKey(c['id'])
                                ? () {
                                    st.pick('${c['id']}');
                                    Navigator.of(context).popUntil((r) => r.isFirst);
                                  }
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  if (kids[c['id']] != null)
                                    Photo(student: kids[c['id']]!.student, size: 40)
                                  else
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: C.brandSoft,
                                      child: Text(initials('${c['name']}'), style: const TextStyle(color: C.brand, fontSize: 13)),
                                    ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                        Text(
                                          [
                                            _relation[c['relation']] ?? 'Guardian',
                                            if (kids[c['id']] != null) st.classText(kids[c['id']]!),
                                            if (c['admission_no'] != null) '#${c['admission_no']}',
                                          ].where((x) => x.isNotEmpty).join(' · '),
                                          style: const TextStyle(color: C.text3, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (kids.containsKey(c['id'])) const Icon(Icons.chevron_right_rounded, color: C.text3),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                Center(
                  child: TextButton(
                    onPressed: _delete,
                    child: const Text('Delete my account', style: TextStyle(color: C.danger)),
                  ),
                ),
              ],
            ),
    );
  }
}

class _EditDetails extends StatefulWidget {
  const _EditDetails({required this.me});
  final DbRow me;

  @override
  State<_EditDetails> createState() => _EditDetailsState();
}

class _EditDetailsState extends State<_EditDetails> {
  late final name = TextEditingController(text: '${widget.me['name'] ?? ''}');
  late final email = TextEditingController(text: '${widget.me['email'] ?? ''}');
  late final last4 = TextEditingController(text: '${widget.me['id_last4'] ?? ''}');
  late final address = TextEditingController(text: '${widget.me['address'] ?? ''}');
  late String idType = '${widget.me['id_type'] ?? 'aadhaar'}';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final c in [name, email, last4, address]) {
      c.dispose();
    }
    super.dispose();
  }

  String get id => last4.text.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');

  Future<void> _save() async {
    if (id.isNotEmpty && id.length != 4) return setState(() => error = 'Enter the last 4 characters of the ID.');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await saveMyGuardian(name: name.text.trim(), email: email.text.trim(), idType: idType, idLast4: id, address: address.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(<String, dynamic>{
        if (name.text.trim().isNotEmpty) 'name': name.text.trim(),
        'email': email.text.trim().isEmpty ? null : email.text.trim().toLowerCase(),
        'id_type': id.isEmpty ? null : idType,
        'id_last4': id.isEmpty ? null : id,
        'address': address.text.trim().isEmpty ? null : address.text.trim(),
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your details')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(labelText: 'Full name'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              PickChip(label: 'Aadhaar', on: idType == 'aadhaar', onTap: () => setState(() => idType = 'aadhaar')),
              PickChip(label: 'PAN', on: idType == 'pan', onTap: () => setState(() => idType = 'pan')),
              Expanded(
                child: TextField(
                  controller: last4,
                  maxLength: 4,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Last 4 only', counterText: ''),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: address,
            textCapitalization: TextCapitalization.sentences,
            autofillHints: const [AutofillHints.fullStreetAddress],
            decoration: const InputDecoration(labelText: 'Address'),
          ),
          if (error != null) ...[const SizedBox(height: 14), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Saving…' : 'Save')),
      ),
    );
  }
}
