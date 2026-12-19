import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../theme.dart';
import 'attendance.dart';
import 'results.dart';

// Attendance and Results under one tab (the web's Academics), with a
// switch in the title when someone has both.
class AcademicsScreen extends StatefulWidget {
  const AcademicsScreen({super.key});

  @override
  State<AcademicsScreen> createState() => _AcademicsScreenState();
}

class _AcademicsScreenState extends State<AcademicsScreen> {
  String? view;
  final _built = <String>{};

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final views = [if (app.seesAttendance) 'attendance', if (app.seesResults) 'results'];
    if (views.isEmpty) return const SizedBox();
    final now = views.contains(view) ? view! : views.first;
    _built.add(now);
    Widget title(String fallback) => views.length > 1 ? _Switch(on: now, onPick: (v) => setState(() => view = v)) : Text(fallback);
    return IndexedStack(
      index: views.indexOf(now),
      children: [
        for (final v in views)
          !_built.contains(v)
              ? const SizedBox()
              : v == 'attendance'
              ? AttendanceScreen(title: title('Attendance'))
              : ResultsScreen(title: title('Results')),
      ],
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.on, required this.onPick});
  final String on;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    Widget part(String v, String label) => Semantics(
      button: true,
      selected: on == v,
      child: GestureDetector(
        onTap: () => onPick(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: on == v ? C.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: on == v ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 1))] : null,
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: on == v ? C.text : C.text3),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [part('attendance', 'Attendance'), part('results', 'Results')]),
    );
  }
}
