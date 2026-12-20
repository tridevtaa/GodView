import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_profile.dart';

// Home's birthdays card: shows only when it has someone today.


// Students whose birthday is today: a warm card, with their photos and the
// age they turn.
class BirthdaysTile extends StatelessWidget {
  const BirthdaysTile({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final md = '-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final kids = (app.students ?? const <Student>[]).where((s) => s.active && (s.dob?.endsWith(md) ?? false)).toList()..sort((a, b) => a.name.compareTo(b.name));
    if (kids.isEmpty) return const SizedBox.shrink();
    int? age(Student s) => int.tryParse(s.dob!.substring(0, 4)) == null ? null : now.year - int.parse(s.dob!.substring(0, 4));
    const rose = Color(0xFFBE185D);
    Widget dot(double r, double t, double size, Color c) => Positioned(right: r, top: t, child: Container(width: size, height: size, decoration: BoxDecoration(color: c, shape: BoxShape.circle)));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radiusTile),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF7EC), Color(0xFFFFEAF2)]),
          border: Border.all(color: const Color(0xFFFFE0EA)),
          boxShadow: const [BoxShadow(color: Color(0x14BE185D), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -8)],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          // A little confetti, and the cake
          dot(92, 10, 6, const Color(0xFFF59E0B)),
          dot(78, 64, 4, const Color(0xFF8B5CF6)),
          dot(18, 88, 5, const Color(0xFF22C55E)),
          dot(66, 30, 3.5, const Color(0xFFEC4899)),
          Positioned(right: -4, top: -2, child: Transform.rotate(angle: 0.16, child: const Pic('cake', size: 86))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('BIRTHDAYS TODAY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: rose)),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 84),
                child: Text(
                  kids.length == 1 ? 'Happy birthday, ${kids.first.name.split(' ').first}!' : '${kids.length} students celebrate today',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.2),
                ),
              ),
              const SizedBox(height: 14),
              for (final s in kids.take(4))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app))),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                        child: Row(children: [
                          Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFEC4899)])),
                            child: Container(padding: const EdgeInsets.all(1.5), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Photo(student: s, size: 36)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                              const SizedBox(height: 2),
                              Text(
                                [if (age(s) != null && age(s)! > 0) 'Turns ${age(s)}', app.classText(s.klass, s.section)].join(' · '),
                                style: const TextStyle(fontSize: 12.5, color: C.text3),
                              ),
                            ]),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: rose, size: 20),
                        ]),
                      ),
                    ),
                  ),
                ),
              if (kids.length > 4) Text('and ${kids.length - 4} more', style: const TextStyle(fontSize: 13, color: C.text3)),
            ]),
          ),
        ]),
      ),
    );
  }
}
