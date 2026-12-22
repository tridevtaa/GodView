import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/home_facts.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fact_card.dart';
import 'student_profile.dart';

// Opens a student from their id, as on a card's line.
void openStudentId(BuildContext context, AppState app, String id) {
  final s = (app.students ?? const <Student>[]).where((s) => s.id == id).firstOrNull;
  if (s != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app)));
}

// Whose birthday is today (or whose is next), then the faces of the ones
// after, each with its day.
class BirthdaysTile extends StatelessWidget {
  const BirthdaysTile({super.key, required this.app});
  final AppState app;

  static String _first(Student s) => s.name.trim().split(RegExp(r'\s+')).first;
  static Widget _cake(double size) => Image.asset('assets/icons/cake.webp', width: size, height: size);

  @override
  Widget build(BuildContext context) {
    if (app.students == null) return const FactCard(null);
    final byId = {for (final s in app.students!) if (s.active) s.id: s};
    final born = birthdays([for (final s in byId.values) (id: s.id, name: s.name, dob: s.dob)], DateTime.now());
    final small = SmallCard.of(context);
    if (born.lead.isEmpty) {
      return HomeTile(child: Row(children: [Expanded(child: FactText(born.text)), const SizedBox(width: 14), _cake(34)]));
    }
    return HomeTile(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FactText(born.text),
        for (final id in small ? born.lead.take(1) : born.lead) _lead(context, byId[id]!, born.today, small),
        if (born.soon.isNotEmpty && !small) ...[
          const SizedBox(height: 18),
          Row(children: [
            for (var i = 0; i < 5; i++) Expanded(child: i < born.soon.length ? _soon(context, byId[born.soon[i].id]!, born.soon[i].day) : const SizedBox()),
          ]),
        ],
      ]),
    );
  }

  Widget _lead(BuildContext context, Student s, bool today, bool small) => InkWell(
    onTap: () => openStudentId(context, app, s.id),
    child: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          Photo(student: s, size: 46),
          if (today)
            Positioned(
              right: -5,
              bottom: -4,
              child: Container(padding: const EdgeInsets.all(3), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: _cake(16)),
            ),
        ]),
        const SizedBox(width: 13),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(small ? _first(s) : s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.text)),
            Text(app.classText(s.klass, s.section), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: C.text3)),
          ]),
        ),
      ]),
    ),
  );

  // The face and its day: a tap says who.
  Widget _soon(BuildContext context, Student s, String day) => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      label: '${s.name}, $day',
      button: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => openStudentId(context, app, s.id),
        child: SizedBox(
          width: 46,
          child: Column(children: [
            Photo(student: s, size: 40),
            const SizedBox(height: 6),
            Text(day, style: const TextStyle(fontSize: 12.5, color: C.text3)),
          ]),
        ),
      ),
    ),
  );
}
