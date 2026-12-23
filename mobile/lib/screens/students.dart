import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/swipe_back.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/list_page.dart';
import 'student_profile.dart';
import 'student_fees.dart';
import 'messages.dart';
import 'package:url_launcher/url_launcher.dart';

// Students: a card with the numbers that matter (active, fees due,
// inactive, birthdays), then the classes as tiles, each opening its
// students. Fees due, Inactive and Birthdays are lists of their own.
// (Adding a student is in the + menu; search is the bar above the tabs.)
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

const _views = {'classes': 'Classes', 'all': 'All', 'recent': 'Recent', 'due': 'Fees due', 'inactive': 'Inactive', 'birthdays': 'Birthdays'};

class _StudentsScreenState extends State<StudentsScreen> {
  String view = 'classes';
  String sort = 'Class';
  String? open; // a class ('klass|section') opened from the tiles
  int wave = 0; // bumps when the list changes, so its cards rise in again
  bool rising = true;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    _rise();
  }

  // The first few cards rise in for a moment after the list changes; after
  // that, scrolling shows cards as they are.
  void _rise() {
    _settle?.cancel();
    rising = true;
    _settle = Timer(const Duration(milliseconds: 900), () => mounted ? setState(() => rising = false) : null);
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  void _show(String v, [String? cls]) {
    HapticFeedback.selectionClick();
    setState(() {
      view = v;
      open = cls;
      wave++;
      _rise();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = (app.students ?? const <Student>[]).where((s) => s.status != 'left').toList();
    final active = all.where((s) => s.active).toList();
    final inactive = all.where((s) => s.status == 'inactive').toList();
    final due = active.where((s) => (s.fees?.dueNow ?? 0) > 0).toList();
    final overdue = due.where((s) => s.fees!.status == 'overdue').length;
    final today = localDay().substring(5); // MM-DD
    final birthdays = active.where((s) => (s.dob ?? '').length >= 10 && s.dob!.substring(5, 10) == today).toList();

    // The classes, in the school's order, each with its active students.
    final classes = <String, List<Student>>{};
    for (final s in active) {
      classes.putIfAbsent('${s.klass}|${s.section ?? ''}', () => []).add(s);
    }
    String label(String key) {
      final [k, sec] = key.split('|');
      return app.classText(k, sec);
    }

    final views = [
      for (final v in _views.keys)
        if ((v != 'birthdays' || birthdays.isNotEmpty) && (v != 'due' || app.seesFees) && (v != 'recent' || app.recentStudents.isNotEmpty)) v,
    ];
    final sizes = {'all': active.length, 'classes': classes.length, 'due': due.length, 'inactive': inactive.length, 'birthdays': birthdays.length};

    // What's listed below the chips.
    final List<Student> listed = switch (view) {
      'all' => active,
      'recent' => app.recentStudents,
      'due' => due,
      'inactive' => inactive,
      'birthdays' => birthdays,
      _ => open == null ? const [] : (classes[open] ?? const []),
    };
    final order = view == 'recent' ? 'Recent' : sort == 'Fees due' && !app.seesFees ? 'Class' : sort;
    if (order != 'Class' && order != 'Recent' && listed.length > 1) {
      listed.sort((a, b) => compareStudents(a, b, order));
    }
    Widget rise(int i, Widget child) => rising && i < 8
        ? Rise(
            key: ValueKey('$wave-$i'),
            delay: Duration(milliseconds: 50 * i),
            child: child,
          )
        : child;

    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _show('classes'),
      child: SwipeBack(on: () => open != null, onBack: () => _show('classes'), child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: app.load,
              edgeOffset: PinnedChips.height,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  const SliverToBoxAdapter(child: PageTitle('Students')),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: IndigoCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BigStat(
                              label: 'Active students',
                              value: app.students == null ? null : active.length,
                              format: count,
                              sub: app.students == null ? '' : plural(classes.length, 'class', 'classes'),
                              onTap: () => _show('all'),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                if (app.seesFees) Expanded(
                                  child: MiniStat(label: 'Fees due', value: app.students == null ? null : due.length, format: count, alert: overdue > 0, onTap: () => _show('due')),
                                ),
                                if (app.seesFees) const SizedBox(width: 8),
                                Expanded(
                                  child: MiniStat(label: 'Inactive', value: app.students == null ? null : inactive.length, format: count, onTap: () => _show('inactive')),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: MiniStat(label: 'Birthdays', value: app.students == null ? null : birthdays.length, format: count, onTap: birthdays.isEmpty ? null : () => _show('birthdays')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: PinnedChips(
                      chips: [for (final v in views) FilterPill(label: v == 'classes' || (sizes[v] ?? 0) == 0 ? _views[v]! : '${_views[v]} ${count(sizes[v]!)}', on: view == v, onTap: () => _show(v))],
                    ),
                  ),
                  if (app.students == null)
                    SliverToBoxAdapter(
                      child: app.error != null
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: ErrorNote(app.error!, onRetry: app.load),
                            )
                          : const Padding(
                              padding: EdgeInsets.all(40),
                              child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
                            ),
                    )
                  else if (view == 'classes' && open == null)
                    classes.isEmpty
                        ? const SliverToBoxAdapter(child: EmptyState(text: 'No students in this session yet.'))
                        : SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 180),
                            sliver: SliverGrid.builder(
                              gridDelegate: classGrid(),
                              itemCount: classes.length,
                              itemBuilder: (context, i) {
                                final key = classes.keys.elementAt(i);
                                return rise(i, _classTile(label(key), classes[key]!, app.seesFees, () => _show('classes', key)));
                              },
                            ),
                          )
                  else ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                        child: Row(children: [
                          if (open != null)
                            IconButton(tooltip: 'All classes', onPressed: () => _show('classes'), icon: const Icon(Icons.arrow_back_rounded)),
                          Expanded(child: Text(open == null ? plural(listed.length, 'student') : '${label(open!)} · ${listed.length}',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
                          if (view != 'recent') PopupMenuButton<String>(
                            tooltip: 'Sort students',
                            initialValue: order,
                            onSelected: (v) => setState(() => sort = v),
                            itemBuilder: (_) => [
                              for (final option in ['Class', 'Name', 'Roll no.', 'Newest', if (app.seesFees) 'Fees due'])
                                PopupMenuItem(value: option, child: Text(option)),
                            ],
                            child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
                              const Icon(Icons.sort_rounded, size: 20), const SizedBox(width: 6), Text(order),
                            ])),
                          ),
                        ]),
                      ),
                    ),
                    if (listed.isEmpty)
                      SliverToBoxAdapter(
                        child: EmptyState(
                          text: switch (view) {
                            'due' => 'Nothing is due right now.',
                            'inactive' => 'No inactive students.',
                            _ => 'No students here.',
                          },
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 180),
                        sliver: SliverList.builder(
                          itemCount: listed.length,
                          itemBuilder: (context, i) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Tile(padding: EdgeInsets.zero, child: _StudentRow(student: listed[i], showDue: view == 'due' || order == 'Fees due')),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      )),
    );
  }
}

int compareStudents(Student a, Student b, String order) {
  int numbered(String? a, String? b) {
    if (a == null || b == null) return a == b ? 0 : a == null ? 1 : -1;
    final x = int.tryParse(a), y = int.tryParse(b);
    if (x == null || y == null) return x == y ? a.compareTo(b) : x == null ? 1 : -1;
    return x.compareTo(y);
  }
  final result = switch (order) {
    'Roll no.' => numbered(a.rollNo, b.rollNo),
    'Newest' => (b.admissionDate ?? '').compareTo(a.admissionDate ?? ''),
    'Fees due' => (b.fees?.dueNow ?? 0).compareTo(a.fees?.dueNow ?? 0),
    _ => 0,
  };
  if (result != 0) return result;
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.student, this.showDue = false});
  final Student student;
  final bool showDue;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final app = AppScope.of(context);
    final sub = [app.classText(s.klass, s.section), if (s.rollNo != null) 'Roll ${s.rollNo}', if (s.admissionNo != null) '#${s.admissionNo}'].join(' · ');
    final owed = showDue ? rupees(s.fees?.dueNow ?? 0) : null;
    final fee = switch (app.seesFees ? s.fees?.status : null) {
      'overdue' => (owed ?? 'Overdue', C.danger, C.dangerSoft),
      'due' => (owed ?? 'Due', C.warning, C.warningSoft),
      _ => null,
    };
    final phone = parentNumber(s);
    final actions = <String, VoidCallback>{
      if (phone != null) 'Call parent': () => launchUrl(Uri.parse('tel:+91$phone')),
      if (app.writesMessages) 'Message parents': () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(app: app, studentId: s.id))),
      if (app.collectsFees && app.session != null) 'Collect fee': () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentFees(student: s, app: app, collectNow: true))),
    };
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StudentProfile(student: s, app: AppScope.of(context)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(
          children: [
            Opacity(
              opacity: s.status == 'inactive' ? 0.5 : 1,
              child: Photo(student: s, size: 44),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: s.status == 'inactive' ? C.text3 : C.text),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: C.text3, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            if (s.status == 'inactive') const StatusTag('Inactive', C.text3, C.surface2) else if (fee != null) StatusTag(fee.$1, fee.$2, fee.$3),
            if (actions.isNotEmpty) PopupMenuButton<String>(
              tooltip: 'Actions for ${s.name}',
              onSelected: (key) => actions[key]?.call(),
              itemBuilder: (_) => [for (final key in actions.keys) PopupMenuItem(value: key, child: Text(key))],
            ),
          ],
        ),
      ),
    );
  }
}

Widget _classTile(String title, List<Student> students, bool seesFees, VoidCallback onTap) {
  final due = students.where((s) => (s.fees?.dueNow ?? 0) > 0).length;
  final overdue = students.any((s) => s.fees?.status == 'overdue');
  return ClassTile(
    title: title,
    sub: plural(students.length, 'student'),
    faces: students,
    tag: !seesFees || due == 0 ? null : StatusTag('$due due', overdue ? C.danger : C.warning, overdue ? C.dangerSoft : C.warningSoft),
    onTap: onTap,
  );
}
