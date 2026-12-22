import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../theme.dart';
import 'shell.dart';
import '../widgets/common.dart';
import '../widgets/ph.dart';
import 'academics.dart';
import 'checkin.dart';
import 'notices.dart';
import 'planner.dart';
import 'staff_access.dart';
import 'visitors.dart';

// Every screen the tab bar has no room for, as on the web's More: found by
// Search, and laid out by section in the More sheet.
class Place {
  const Place(this.section, this.label, this.words, this.pic, this.icon, this.open);
  final String section, label, words, pic; // words: what else it's found by
  final IconData icon;
  final void Function(BuildContext, AppState) open;
}

void _push(BuildContext context, AppState app, Widget screen) => Shell.nav(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: screen)));

void _academics(BuildContext c, AppState a, String view) => _push(c, a, AcademicsScreen(initial: view));

List<Place> placesFor(AppState app) => [
  if (app.seesAttendance) Place('Academics', 'Attendance', 'register present absent mark', 'attendance', Ph.checkSquareOffset, (c, a) => _academics(c, a, 'attendance')),
  if (app.classroom) Place('Academics', 'Homework', 'give classwork', 'books', Ph.books, (c, a) => _academics(c, a, 'homework')),
  if (app.classroom) Place('Academics', 'Syllabus', 'chapters', 'syllabus', Ph.bookOpenText, (c, a) => _academics(c, a, 'syllabus')),
  if (app.seesResults) Place('Academics', 'Results', 'marks exam test report', 'results', Ph.chartBar, (c, a) => _academics(c, a, 'results')),
  Place('Planner', 'Calendar', 'holidays events', 'calendar', Ph.calendarBlank, (c, a) => openPlanner(c, a, 'calendar')),
  Place('Planner', 'Datesheet', 'exams', 'datesheet', Ph.exam, (c, a) => openPlanner(c, a, 'datesheet')),
  Place('Planner', 'Timetable', 'periods', 'timetable', Ph.table, (c, a) => openPlanner(c, a, 'timetable')),
  if (app.seesNotices) Place('Office', 'Notices', 'noticeboard circular announcements', 'loudspeaker', Ph.megaphone, (c, a) => _push(c, a, const NoticesScreen())),
  if (app.leads && app.level('admissions') >= 1) Place('Office', 'Visitors', 'front desk register gate sign in', 'id-card', Ph.identificationBadge, (c, a) => openVisitors(c, a)),
  if (app.level('staff') >= 1) Place('Office', 'Staff attendance', 'check-in teachers late', 'staff-checkin', Ph.identificationBadge, (c, a) => _push(c, a, const StaffAttendanceScreen())),
  if (app.role == 'owner') Place('Office', 'App access', 'staff roles permissions approve join requests users', 'key', Icons.key_rounded, (c, a) => openStaffAccess(c, a)),
];

Future<void> showMore(BuildContext context, AppState app) => showModalBottomSheet(
  useRootNavigator: true,
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  backgroundColor: C.appBg,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusTile))),
  builder: (sheet) {
    final places = placesFor(app);
    final sections = {for (final p in places) p.section}.toList();
    void open(Place p) {
      Navigator.of(sheet).pop();
      p.open(Shell.nav(context).context, app);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Center(
          child: Container(width: 36, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2))),
        ),
        for (final (i, s) in sections.indexed)
          Rise(
            delay: Duration(milliseconds: 60 * i),
            child: _Section(
              title: s,
              tint: _tint(s),
              children: [for (final p in places.where((p) => p.section == s)) _PlaceTile(place: p, tint: _tint(s), onTap: () => open(p))],
            ),
          ),
      ]),
    );
  },
);

// Each section its own soft colour, so the sheet reads at a glance.
Color _tint(String section) => switch (section) { 'Planner' => const Color(0xFFE8833A), 'Office' => const Color(0xFF14A38B), _ => C.brand };

// A section: its name, then its places four to a row, on a white card.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.tint, required this.children});
  final String title;
  final Color tint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
    decoration: BoxDecoration(
      color: C.surface,
      borderRadius: BorderRadius.circular(radiusTile),
      border: Border.all(color: const Color(0x0F000000)),
      boxShadow: const [BoxShadow(color: Color(0x0D1D2366), blurRadius: 18, offset: Offset(0, 6))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: tint, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(title.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.text3, letterSpacing: 1)),
        ]),
      ),
      LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 3 * 6) / 4;
          return Wrap(spacing: 6, runSpacing: 10, children: [for (final c in children) SizedBox(width: w, child: c)]);
        },
      ),
    ]),
  );
}

// One place: its picture on a tinted tile, its name under it. Gives a
// little when pressed.
class _PlaceTile extends StatefulWidget {
  const _PlaceTile({required this.place, required this.tint, required this.onTap});
  final Place place;
  final Color tint;
  final VoidCallback onTap;

  @override
  State<_PlaceTile> createState() => _PlaceTileState();
}

class _PlaceTileState extends State<_PlaceTile> {
  bool down = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.tint;
    return Semantics(
      button: true,
      label: widget.place.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: down ? 0.92 : 1,
          duration: const Duration(milliseconds: 120),
          child: Column(children: [
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(t, Colors.white, 0.82)!, Color.lerp(t, Colors.white, 0.94)!]),
                border: Border.all(color: Color.lerp(t, Colors.white, 0.75)!),
              ),
              child: Pic(widget.place.pic, size: 38),
            ),
            const SizedBox(height: 7),
            Text(
              widget.place.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text, height: 1.2),
            ),
          ]),
        ),
      ),
    );
  }
}
