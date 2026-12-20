import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import 'messages.dart';
import 'results.dart';
import 'student_fees.dart';
import 'student_form.dart';

// One student: photo, class, a call or WhatsApp to the parent, details and
// (for the office) fees.
class StudentProfile extends StatelessWidget {
  const StudentProfile({super.key, required this.student, required this.app});
  final Student student;
  final AppState app;

  // Ten digits, without a leading 0 or +91.
  static String? _tenDigits(String? phone) {
    final d = (phone ?? '').replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^(91|0)(?=\d{10}$)'), '');
    return d.length == 10 ? d : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    // The latest copy, so an edit shows straight away.
    final s = app.students?.where((x) => x.id == student.id).firstOrNull ?? student;
    final phone = _tenDigits(s.parentPhone);
    final facts = <(String, String?)>[
      ('Admission no.', s.admissionNo),
      ('Date of birth', longDate(s.dob)),
      ('Gender', s.genderText),
      ('Father', s.fatherName),
      ('Mother', s.motherName),
      ('Father’s phone', s.fatherPhone),
      ('Mother’s phone', s.motherPhone),
      ('Address', s.address),
      ('Pickup point', s.pickupPoint),
      ('Admitted on', longDate(s.admissionDate)),
    ].where((f) => f.$2 != null && f.$2!.isNotEmpty).toList();
    final fees = s.fees;
    // Messages and Results, side by side (or one, full width)
    final links = <Widget>[
      if (app.classroom)
        SmallTile(
          pic: 'speech-balloon',
          label: 'Messages',
          value: app.writesMessages ? 'Message parents' : 'Conversation',
          sub: 'With ${s.name.split(' ').first}’s family',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(app: app, studentId: s.id))),
        ),
      if (app.role != 'accountant' && app.role != 'receptionist' && app.session != null)
        SmallTile(
          pic: 'results',
          label: 'Results',
          value: 'Every exam',
          sub: 'Marks this session',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentResults(app: app, student: s))),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (app.editsStudents) IconButton(tooltip: 'Edit details', onPressed: () => openStudentForm(context, app, s), icon: const Icon(Icons.edit_outlined)),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          IndigoCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x40FFFFFF)),
                  child: Photo(student: s, size: 72),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15)),
                    const SizedBox(height: 6),
                    Text(
                      [app.classText(s.klass, s.section), if (s.rollNo != null) 'Roll ${s.rollNo}'].join(' · '),
                      style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                    if (s.status != 'active') ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
                        child: Text(s.status[0].toUpperCase() + s.status.substring(1), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ]),
                ),
              ]),
              if (phone != null) ...[
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: _GlassButton(icon: Icons.call_rounded, label: 'Call', onTap: () => launchUrl(Uri.parse('tel:+91$phone')))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GlassButton(
                      icon: Icons.chat_rounded,
                      label: 'WhatsApp',
                      onTap: () => launchUrl(Uri.parse('https://wa.me/91$phone'), mode: LaunchMode.externalApplication),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
          if (app.seesFees && fees != null)
            HomeCard(
              icon: Icons.currency_rupee_rounded,
              title: 'Fees this session',
              action: app.collectsFees ? 'Collect' : 'Open',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentFees(student: s, app: app))),
              child: fees.billed <= 0
                  ? const Text('No fees set for this session yet.', style: TextStyle(color: C.text3))
                  : Row(children: [
                      MiniRing(fees.paid / fees.billed, size: 66, color: fees.status == 'overdue' ? C.danger : C.success),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(fees.dueNow > 0 ? (fees.status == 'overdue' ? 'Overdue' : 'Due now') : 'Nothing due now', style: const TextStyle(fontSize: 13, color: C.text3, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(
                            rupees(fees.dueNow),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: fees.dueNow > 0 ? (fees.status == 'overdue' ? C.danger : C.warning) : C.success,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('${rupees(fees.paid)} paid of ${rupees(fees.billed)}', style: const TextStyle(fontSize: 13, color: C.text2)),
                        ]),
                      ),
                    ]),
            ),
          if (links.length == 2) TilePair(links[0], links[1]) else if (links.length == 1) Padding(padding: const EdgeInsets.only(top: 12), child: links.first),
          if (facts.isNotEmpty)
            HomeCard(
              icon: Icons.badge_outlined,
              title: 'Details',
              child: Column(children: [
                for (var i = 0; i < facts.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 120, child: Text(facts[i].$1, style: const TextStyle(color: C.text3, fontSize: 13.5))),
                      Expanded(child: Text(facts[i].$2!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    ]),
                  ),
                ],
              ]),
            ),
        ],
      ),
    );
  }
}

// A see-through button on the coloured card.
class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0x29FFFFFF),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 46,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x3DFFFFFF))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: Colors.white, size: 19),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5)),
        ]),
      ),
    ),
  );
}
