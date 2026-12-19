import 'package:flutter/material.dart';

import '../widgets/ph.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'academics.dart';
import 'checkin.dart';
import 'notices.dart';
import 'planner.dart';
import 'student_profile.dart';

// Search, from the tab bar: a student by name, father's name, admission
// number or phone, or any screen of the app (where the tab bar has no room).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.app});
  final AppState app;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

// A screen to jump to: label, words it's found by, icon, how to open it.
typedef _Place = (String, String, IconData, void Function(BuildContext, AppState));

void _push(BuildContext context, AppState app, Widget screen) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => AppScope(state: app, child: screen),
  ),
);

List<_Place> _places(AppState app) => [
  if (app.seesAttendance) ('Attendance', 'register present absent mark', Ph.checkSquareOffset, (c, a) => _push(c, a, const AcademicsScreen(initial: 'attendance'))),
  if (app.classroom) ('Homework', 'give classwork', Ph.books, (c, a) => _push(c, a, const AcademicsScreen(initial: 'homework'))),
  if (app.seesResults) ('Results', 'marks exam test report', Ph.chartBar, (c, a) => _push(c, a, const AcademicsScreen(initial: 'results'))),
  ('Calendar', 'planner holidays events', Ph.calendarBlank, (c, a) => openPlanner(c, a, 'calendar')),
  ('Datesheet', 'exams planner', Ph.exam, (c, a) => openPlanner(c, a, 'datesheet')),
  ('Timetable', 'periods planner', Ph.table, (c, a) => openPlanner(c, a, 'timetable')),
  if (app.classroom) ('Syllabus', 'chapters planner', Ph.bookOpenText, (c, a) => _push(c, a, const AcademicsScreen(initial: 'homework'))),
  if (app.seesNotices) ('Notices', 'noticeboard circular announcements', Ph.megaphone, (c, a) => _push(c, a, const NoticesScreen())),
  if (app.level('staff') >= 1) ('Staff attendance', 'check-in teachers late', Ph.identificationBadge, (c, a) => _push(c, a, const StaffAttendanceScreen())),
];

class _SearchScreenState extends State<SearchScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final q = query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    final places = _places(app).where((p) => q.isEmpty || '${p.$1} ${p.$2}'.toLowerCase().contains(q)).toList();
    final students = q.isEmpty
        ? const <Student>[]
        : ((app.students ?? const <Student>[])
              .where(
                (s) =>
                    s.status != 'left' &&
                    ('${s.name} ${s.fatherName ?? ''} ${s.motherName ?? ''} ${s.admissionNo ?? ''}'.toLowerCase().contains(q) ||
                        (digits.length >= 4 && (s.parentPhone ?? '').replaceAll(RegExp(r'\D'), '').contains(digits))),
              )
              .take(40)
              .toList()
            ..sort((a, b) => (a.active == b.active ? 0 : (a.active ? -1 : 1))));

    return Scaffold(
      backgroundColor: C.appBg,
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (v) => setState(() => query = v),
            decoration: InputDecoration(
              hintText: 'Students, parents or screens',
              prefixIcon: const Icon(Ph.magnifyingGlass, size: 20),
              filled: true,
              fillColor: C.surface2,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
            ),
          ),
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (students.isNotEmpty) ...[
            const _Head('Students'),
            Tile(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, s) in students.indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 72),
                    ListTile(
                      leading: Opacity(
                        opacity: s.active ? 1 : 0.5,
                        child: Photo(student: s, size: 42),
                      ),
                      title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        [app.classText(s.klass, s.section), if ((s.fatherName ?? '').isNotEmpty) s.fatherName!, if (!s.active) s.status[0].toUpperCase() + s.status.substring(1)].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => StudentProfile(student: s, app: app),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (places.isNotEmpty) ...[
            _Head(q.isEmpty ? 'Go to' : 'Screens'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in places)
                  ActionChip(
                    avatar: Icon(p.$3, size: 18, color: C.brand),
                    label: Text(p.$1),
                    labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: C.text),
                    backgroundColor: C.surface,
                    side: const BorderSide(color: C.border),
                    shape: const StadiumBorder(),
                    onPressed: () => p.$4(context, app),
                  ),
              ],
            ),
          ],
          if (q.isNotEmpty && students.isEmpty && places.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(
                child: Text('Nothing matches that.', style: TextStyle(color: C.text3)),
              ),
            ),
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text3, letterSpacing: 0.2),
    ),
  );
}
