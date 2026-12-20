import 'package:flutter/material.dart';

import '../data/app_state.dart';
import 'attendance.dart';
import 'homework.dart';
import 'results.dart';

// Attendance, Homework, Syllabus or Results, one at a time (each has its own
// place in More).
class AcademicsScreen extends StatelessWidget {
  const AcademicsScreen({super.key, this.initial});
  final String? initial; // attendance, homework, syllabus or results

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final views = [if (app.seesAttendance) 'attendance', if (app.classroom) 'homework', if (app.classroom) 'syllabus', if (app.seesResults) 'results'];
    if (views.isEmpty) return const SizedBox();
    final v = views.contains(initial) ? initial! : views.first;
    return switch (v) {
      'attendance' => const AttendanceScreen(title: Text('Attendance')),
      'homework' => const HomeworkScreen(title: Text('Homework')),
      'syllabus' => const HomeworkScreen(title: Text('Syllabus'), start: 'syllabus'),
      _ => const ResultsScreen(title: Text('Results')),
    };
  }
}
