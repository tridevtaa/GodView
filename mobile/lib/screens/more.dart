import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/ph.dart';
import 'academics.dart';
import 'checkin.dart';
import 'notices.dart';
import 'planner.dart';

// Every screen the tab bar has no room for, as on the web's More: found by
// Search, and laid out by section in the More sheet.
class Place {
  const Place(this.section, this.label, this.words, this.pic, this.icon, this.open);
  final String section, label, words, pic; // words: what else it's found by
  final IconData icon;
  final void Function(BuildContext, AppState) open;
}

void _push(BuildContext context, AppState app, Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: screen)));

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
  if (app.level('staff') >= 1) Place('Office', 'Staff attendance', 'check-in teachers late', 'staff-checkin', Ph.identificationBadge, (c, a) => _push(c, a, const StaffAttendanceScreen())),
];

Future<void> showMore(BuildContext context, AppState app) => showModalBottomSheet(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  backgroundColor: C.appBg,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusTile))),
  builder: (sheet) {
    final places = placesFor(app);
    final sections = {for (final p in places) p.section};
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Center(
          child: Container(width: 36, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2))),
        ),
        for (final s in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
            child: Text(s, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text3, letterSpacing: 0.2)),
          ),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.92,
            children: [
              for (final p in places.where((p) => p.section == s))
                Material(
                  color: C.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: C.border)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      Navigator.of(sheet).pop();
                      p.open(context, app);
                    },
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Pic(p.pic, size: 40),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(p.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text, height: 1.2)),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        ],
      ]),
    );
  },
);
