import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../screens/notices.dart' show DateLeaf;
import '../theme.dart';
import 'common.dart';

// The school calendar, shared by the staff Planner and the parents' app.

// One entry: a school event (row is its database row), or a notice with a date.
class CalItem {
  CalItem(this.title, this.kind, this.start, this.end, this.note, {this.row, this.staffOnly = false});
  final String title, kind, start;
  final String? end, note;
  final DbRow? row;
  final bool staffOnly;
  String get last => end ?? start;
}

// A getter, so the school's colour is read each time.
Map<String, (String, Color, Color)> get calKinds => {
  'holiday': ('Holiday', C.success, C.successSoft),
  'exam': ('Exam', C.danger, C.dangerSoft),
  'event': ('Event', C.brand, C.brandSoft),
  'meeting': ('Meeting', C.warning, C.warningSoft),
  'other': ('Other', C.text2, C.surface2),
  'notice': ('Notice', C.text2, C.surface2),
};

// Calendar rows and dated notices, as one list in date order.
List<CalItem> calendarItems(List<DbRow> events, List<Notice> notices, {bool parents = false}) =>
    [
      for (final e in events) CalItem('${e['title']}', '${e['kind'] ?? 'event'}', '${e['starts_on']}', e['ends_on'] as String?, e['note'] as String?, row: e, staffOnly: e['for_parents'] == false),
      for (final n in notices)
        if (n.eventOn != null && (!parents || n.forParents)) CalItem(n.title, 'notice', n.eventOn!, null, null),
    ]..sort((a, b) {
      final x = a.start.compareTo(b.start);
      return x != 0 ? x : a.title.compareTo(b.title);
    });

String _day(String iso) => DateFormat('d MMM', 'en_IN').format(DateTime.parse(iso));

// Month by month from today, earlier ones on request. onTap: change an entry
// (staff who can edit; notices aren't tappable here).
class CalendarAgenda extends StatefulWidget {
  const CalendarAgenda({super.key, required this.items, this.onTap, this.onRefresh, this.bottom = 40, this.empty = 'Nothing on the calendar yet. Holidays, exams and events show up here.'});
  final List<CalItem> items;
  final ValueChanged<CalItem>? onTap;
  final Future<void> Function()? onRefresh;
  final double bottom;
  final String empty;

  @override
  State<CalendarAgenda> createState() => _CalendarAgendaState();
}

class _CalendarAgendaState extends State<CalendarAgenda> {
  bool earlier = false;

  @override
  Widget build(BuildContext context) {
    final today = localDay();
    final items = widget.items;
    final past = items.where((it) => it.last.compareTo(today) < 0).toList();
    final shown = earlier ? items : items.where((it) => it.last.compareTo(today) >= 0).toList();
    final months = <String, List<CalItem>>{};
    for (final it in shown) {
      months.putIfAbsent(it.start.substring(0, 7), () => []).add(it);
    }
    final list = ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, widget.bottom),
      children: [
        if (past.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => earlier = !earlier), child: Text(earlier ? 'Hide earlier' : 'Show earlier (${past.length})')),
          ),
        if (items.isEmpty) EmptyNote(widget.empty) else if (shown.isEmpty) const EmptyNote('Nothing coming up.'),
        for (final m in months.entries) ...[
          SectionLabel(DateFormat('MMMM yyyy', 'en_IN').format(DateTime.parse('${m.key}-01'))),
          Tile(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              children: [
                for (final (i, it) in m.value.indexed) ...[
                  if (i > 0) const Divider(indent: 10, endIndent: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.onTap != null && it.row != null ? () => widget.onTap!(it) : null,
                    child: Opacity(
                      opacity: it.last.compareTo(today) < 0 ? 0.5 : 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
                                      if (it.end != null && it.end != it.start) Text('${_day(it.start)} to ${_day(it.end!)}', style: const TextStyle(color: C.text3, fontSize: 13)),
                                      if (it.staffOnly) const Text('Staff only', style: TextStyle(color: C.text3, fontSize: 13)),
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
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
    return widget.onRefresh == null ? list : RefreshIndicator(onRefresh: widget.onRefresh!, child: list);
  }
}
