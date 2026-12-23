import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/home_facts.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/card_shapes.dart';
import '../widgets/fact_card.dart';
import 'student_profile.dart';

// Opens a student from their id, as on a card's line.
void openStudentId(BuildContext context, AppState app, String id) {
  final s = (app.students ?? const <Student>[]).where((s) => s.id == id).firstOrNull;
  if (s != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app)));
}

// A student's face for a card, and their class to say under the name.
Who studentWho(AppState app) => (id) {
  final s = (app.students ?? const <Student>[]).where((s) => s.id == id).firstOrNull;
  return s == null ? null : (photo: Photo(student: s, size: 34), sub: app.classText(s.klass, s.section).replaceFirst(RegExp(r'^(Grade|Class) '), ''));
};

// Whose birthday is today (or whose is next), then the ones after, each with
// its day.
class BirthdaysTile extends StatelessWidget {
  const BirthdaysTile({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    if (app.students == null) return const FactCard(null);
    final names = {for (final s in app.students!) if (s.active) s.id: s.name};
    final born = birthdays([for (final s in app.students!) if (s.active) (id: s.id, name: s.name, dob: s.dob)], DateTime.now());
    if (born.lead.isEmpty) return FactCard(Fact.none(born.text));
    final small = SmallCard.of(context);
    final rows = [
      for (final id in born.lead) row(names[id]!, born.today ? 'Today' : '', student: id),
      for (final b in born.soon) row(names[b.id]!, b.day, student: b.id),
    ];
    return CardFrame(
      text: born.text,
      note: small ? [for (final id in born.lead) names[id]!.trim().split(RegExp(r'\s+')).first].join(', ') : null,
      child: small ? null : cardShape('faces', Fact.none('', rows), CardFrame.hueOf(context), who: studentWho(app), open: (r) => () => openStudentId(context, app, r.student!)),
    );
  }
}
