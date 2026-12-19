import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_form.dart';
import 'student_profile.dart';

// Every student in the session, by class: search by name, parent or
// admission no., or pick a class.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final search = TextEditingController();
  String query = '';
  String? grade; // null: every class
  int wave = 0; // bumps when the class changes, so its cards rise in again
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
    search.dispose();
    super.dispose();
  }

  bool _matches(Student s, String q) {
    if (q.isEmpty) return true;
    return '${s.name} ${s.fatherName ?? ''} ${s.motherName ?? ''} ${s.admissionNo ?? ''}'.toLowerCase().contains(q);
  }

  void _pick(String? g) => setState(() {
    grade = g;
    wave++;
    _rise();
  });

  Future<void> _add(AppState app) async {
    final added = await openStudentForm(context, app);
    if (added != null && mounted) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: added, app: app)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = (app.students ?? []).where((s) => s.status != 'left').toList();
    final perGrade = <String, int>{};
    for (final s in all) {
      if (s.klass.isNotEmpty) perGrade[s.klass] = (perGrade[s.klass] ?? 0) + 1;
    }
    final q = query.trim().toLowerCase();
    final shown = all.where((s) => (grade == null || s.klass == grade) && _matches(s, q)).toList();

    // One card for each class and section.
    final sections = <(String, List<Student>)>[];
    for (final s in shown) {
      final key = app.classText(s.klass, s.section);
      if (sections.isEmpty || sections.last.$1 != key) sections.add((key, []));
      sections.last.$2.add(s);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: app.load,
            edgeOffset: _Bar.height,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Students', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.1)),
                          const SizedBox(height: 4),
                          Text(app.students == null ? ' ' : _countText(all), style: const TextStyle(color: C.text3, fontSize: 13.5)),
                        ]),
                      ),
                      if (app.editsStudents) _AddButton(onTap: () => _add(app)),
                    ]),
                  ),
                ),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _Bar(
                    search: TextField(
                      controller: search,
                      onChanged: (v) => setState(() => query = v),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded, color: C.text3),
                        hintText: 'Name, parent or admission no.',
                        border: _searchBorder(C.border),
                        enabledBorder: _searchBorder(const Color(0xFFECECF1)),
                        focusedBorder: _searchBorder(C.brand, 1.5),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear',
                                icon: const Icon(Icons.close_rounded, size: 20, color: C.text3),
                                onPressed: () => setState(() {
                                  search.clear();
                                  query = '';
                                }),
                              ),
                      ),
                    ),
                    chips: [
                      _GradeChip(label: 'All', on: grade == null, onTap: () => _pick(null)),
                      for (final g in perGrade.keys) _GradeChip(label: app.gradeLabel(g), on: grade == g, onTap: () => _pick(grade == g ? null : g)),
                    ],
                  ),
                ),
                if (app.students == null)
                  SliverToBoxAdapter(
                    child: app.error != null
                        ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote(app.error!, onRetry: app.load))
                        : const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(strokeWidth: 2.5))),
                  )
                else if (shown.isEmpty)
                  SliverToBoxAdapter(child: _Empty(text: all.isEmpty ? 'No students in this session yet.' : 'No one matches "${query.trim()}".'))
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 120),
                    sliver: SliverList.builder(
                      itemCount: sections.length,
                      itemBuilder: (context, i) {
                        final card = _ClassCard(title: sections[i].$1, students: sections[i].$2);
                        return rising && i < 5 ? Rise(key: ValueKey('$wave-$i'), delay: Duration(milliseconds: 60 * i), child: card) : card;
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

OutlineInputBorder _searchBorder(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));

// "9 students · 1 inactive", like the web app.
String _countText(List<Student> list) {
  final inactive = list.where((s) => s.status == 'inactive').length;
  return plural(list.length - inactive, 'student') + (inactive > 0 ? ' · ${count(inactive)} inactive' : '');
}

// Search and classes, pinned under the status bar on frosted glass.
class _Bar extends SliverPersistentHeaderDelegate {
  _Bar({required this.search, required this.chips});
  final Widget search;
  final List<Widget> chips;
  static const height = 118.0;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: C.appBg.withValues(alpha: overlapsContent ? 0.82 : 1),
            border: Border(bottom: BorderSide(color: overlapsContent ? const Color(0xFFE9E9EE) : const Color(0x00E9E9EE))),
          ),
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: SizedBox(height: 50, child: search)),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                children: chips,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_Bar old) => true;
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Add student',
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: C.brand.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6), spreadRadius: -4)],
      ),
      child: Material(
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          width: 46,
          height: 46,
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF6F7BD6), Color(0xFF3F4AAE)])),
          child: InkWell(onTap: onTap, child: const Icon(Icons.add_rounded, color: Colors.white, size: 26)),
        ),
      ),
    ),
  );
}

class _GradeChip extends StatelessWidget {
  const _GradeChip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? C.brand : C.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: on ? C.brand : const Color(0xFFE6E6EB)),
          boxShadow: on ? [BoxShadow(color: C.brand.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4), spreadRadius: -4)] : const [],
        ),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? Colors.white : C.text2)),
      ),
    ),
  );
}

// A class and section: its name and size, then its students in one card.
class _ClassCard extends StatelessWidget {
  const _ClassCard({required this.title, required this.students});
  final String title;
  final List<Student> students;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2))),
          Text(plural(students.length, 'student'), style: const TextStyle(color: C.text3, fontSize: 12.5)),
        ]),
      ),
      Tile(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < students.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, indent: 72, color: Color(0xFFF0F0F3)),
            _StudentRow(student: students[i]),
          ],
        ]),
      ),
    ]),
  );
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.student});
  final Student student;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final sub = [if (s.rollNo != null) 'Roll ${s.rollNo}', if (s.fatherName != null) s.fatherName!].join(' · ');
    final fee = switch (s.fees?.status) {
      'overdue' => ('Overdue', C.danger, C.dangerSoft),
      'due' => ('Due', C.warning, C.warningSoft),
      _ => null,
    };
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: AppScope.of(context)))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(children: [
          Opacity(opacity: s.status == 'inactive' ? 0.5 : 1, child: Photo(student: s, size: 44)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: s.status == 'inactive' ? C.text3 : C.text),
              ),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text3, fontSize: 13)),
              ],
            ]),
          ),
          if (s.status == 'inactive')
            const _Tag('Inactive', C.text3, C.surface2)
          else if (fee != null)
            _Tag(fee.$1, fee.$2, fee.$3),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color, this.soft);
  final String text;
  final Color color, soft;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
    child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
    child: Column(children: [
      const IconChip(Icons.search_off_rounded, size: 56),
      const SizedBox(height: 14),
      Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.text3, fontSize: 14)),
    ]),
  );
}
