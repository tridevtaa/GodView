import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_profile.dart';

// Every student in the session, by class: search by name, parent or
// admission no., or pick a class.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  String query = '';
  String? grade; // null: every class

  bool _matches(Student s, String q) {
    if (q.isEmpty) return true;
    return '${s.name} ${s.fatherName ?? ''} ${s.motherName ?? ''} ${s.admissionNo ?? ''}'.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = (app.students ?? []).where((s) => s.status != 'left').toList();
    final grades = <String>[];
    for (final s in all) {
      if (s.klass.isNotEmpty && !grades.contains(s.klass)) grades.add(s.klass);
    }
    final q = query.trim().toLowerCase();
    final shown = all.where((s) => (grade == null || s.klass == grade) && _matches(s, q)).toList();

    // A header row before each class and section.
    final items = <Object>[];
    String? last;
    for (final s in shown) {
      final key = app.classText(s.klass, s.section);
      if (key != last) items.add(key);
      last = key;
      items.add(s);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Students'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: C.text3), hintText: 'Name, parent or admission no.'),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  _GradeChip(label: 'All', on: grade == null, onTap: () => setState(() => grade = null)),
                  for (final g in grades) _GradeChip(label: app.gradeLabel(g), on: grade == g, onTap: () => setState(() => grade = grade == g ? null : g)),
                ],
              ),
            ),
          ]),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: app.load,
        child: app.students == null
            ? ListView(children: [
                if (app.error != null) Padding(padding: const EdgeInsets.all(16), child: ErrorNote(app.error!, onRetry: app.load)),
                if (app.error == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(strokeWidth: 2.5))),
              ])
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                itemCount: items.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                      child: Text(
                        shown.isEmpty ? (all.isEmpty ? 'No students in this session yet.' : 'No one matches.') : _countText(shown),
                        style: const TextStyle(color: C.text3, fontSize: 13),
                      ),
                    );
                  }
                  final item = items[i - 1];
                  if (item is String) return SectionLabel(item);
                  return _StudentRow(student: item as Student);
                },
              ),
      ),
    );
  }
}

// "9 students · 1 inactive", like the web app.
String _countText(List<Student> list) {
  final inactive = list.where((s) => s.status == 'inactive').length;
  return plural(list.length - inactive, 'student') + (inactive > 0 ? ' · ${count(inactive)} inactive' : '');
}

class _GradeChip extends StatelessWidget {
  const _GradeChip({required this.label, required this.on, required this.onTap});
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

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.student});
  final Student student;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final dot = feeColor(s.fees);
    final sub = [if (s.rollNo != null) 'Roll ${s.rollNo}', if (s.fatherName != null) s.fatherName!].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tile(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: AppScope.of(context)))),
        child: Row(children: [
          Photo(student: s),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text3, fontSize: 13)),
              ],
            ]),
          ),
          if (s.status == 'inactive')
            const Padding(padding: EdgeInsets.only(left: 8), child: Text('Inactive', style: TextStyle(color: C.text3, fontSize: 12))),
          if (dot != null) Container(margin: const EdgeInsets.only(left: 10), width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        ]),
      ),
    );
  }
}
