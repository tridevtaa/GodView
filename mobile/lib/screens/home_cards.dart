import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/home_facts.dart';
import '../data/models.dart';
import '../widgets/fact_card.dart';
import 'student_profile.dart';

// Opens a student from their id, as on a card's line.
void openStudentId(BuildContext context, AppState app, String id) {
  final s = (app.students ?? const <Student>[]).where((s) => s.id == id).firstOrNull;
  if (s != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app)));
}

// Students whose birthday is today.
class BirthdaysTile extends StatelessWidget {
  const BirthdaysTile({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return FactCard(
      app.students == null ? null : birthdays([for (final s in app.students!) if (s.active) (id: s.id, name: s.name, dob: s.dob, klass: app.classText(s.klass, s.section))]..sort((a, b) => a.name.compareTo(b.name)), DateTime.now()),
      onStudent: (id) => openStudentId(context, app, id),
    );
  }
}
