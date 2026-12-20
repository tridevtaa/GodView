import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_profile.dart';

// Home's birthdays card: shows only when it has someone today.

TextSpan _num(String n) => TextSpan(text: n, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.text));
TextSpan _rest(String s, {Color color = C.text2, FontWeight weight = FontWeight.w400}) => TextSpan(text: s, style: TextStyle(color: color, fontWeight: weight));

// Students whose birthday is today, with their photos.
class BirthdaysTile extends StatelessWidget {
  const BirthdaysTile({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final md = '-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final kids = (app.students ?? const <Student>[]).where((s) => s.active && (s.dob?.endsWith(md) ?? false)).toList()..sort((a, b) => a.name.compareTo(b.name));
    if (kids.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Tile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Pic('cake'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Birthdays today', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
                const SizedBox(height: 6),
                Text.rich(TextSpan(children: [_num('${kids.length}'), _rest(kids.length == 1 ? ' student' : ' students')])),
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          for (final s in kids.take(4))
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Photo(student: s, size: 34),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500))),
                  Text(app.classText(s.klass, s.section), style: const TextStyle(fontSize: 13, color: C.text3)),
                ]),
              ),
            ),
          if (kids.length > 4) Padding(padding: const EdgeInsets.only(top: 4), child: Text('and ${kids.length - 4} more', style: const TextStyle(fontSize: 13, color: C.text3))),
        ]),
      ),
    );
  }
}
