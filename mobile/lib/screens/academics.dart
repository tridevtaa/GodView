import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../theme.dart';
import 'attendance.dart';
import 'homework.dart';
import 'results.dart';

// Attendance, Homework and Results under one tab (the web's Academics),
// with a switch in the title when someone has more than one.
class AcademicsScreen extends StatefulWidget {
  const AcademicsScreen({super.key, this.initial});
  final String? initial; // the view to open on: attendance, homework, syllabus or results

  @override
  State<AcademicsScreen> createState() => _AcademicsScreenState();
}

const _labels = {'attendance': 'Attendance', 'homework': 'Homework', 'results': 'Results'};

class _AcademicsScreenState extends State<AcademicsScreen> {
  late String? view = widget.initial == 'syllabus' ? 'homework' : widget.initial;
  final _built = <String>{};

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final views = [if (app.seesAttendance) 'attendance', if (app.classroom) 'homework', if (app.seesResults) 'results'];
    if (views.isEmpty) return const SizedBox();
    final now = views.contains(view) ? view! : views.first;
    _built.add(now);
    Widget title(String v) => views.length > 1 ? _Switch(views: views, on: now, onPick: (v) => setState(() => view = v)) : Text(_labels[v]!);
    return IndexedStack(
      index: views.indexOf(now),
      children: [
        for (final v in views)
          if (!_built.contains(v))
            const SizedBox()
          else
            switch (v) {
              'attendance' => AttendanceScreen(title: title(v)),
              'homework' => HomeworkScreen(title: title(v), start: widget.initial == 'syllabus' ? 'syllabus' : 'homework'),
              _ => ResultsScreen(title: title(v)),
            },
      ],
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.views, required this.on, required this.onPick});
  final List<String> views;
  final String on;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final three = views.length > 2;
    Widget part(String v) => Semantics(
          button: true,
          selected: on == v,
          child: GestureDetector(
            onTap: () => onPick(v),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.symmetric(horizontal: three ? 12 : 16, vertical: 8),
              decoration: BoxDecoration(
                color: on == v ? C.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                boxShadow: on == v ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 1))] : null,
              ),
              child: Text(_labels[v]!, style: TextStyle(fontSize: three ? 14 : 15, fontWeight: FontWeight.w600, color: on == v ? C.text : C.text3)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [for (final v in views) part(v)]),
    );
  }
}
