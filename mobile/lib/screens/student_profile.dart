import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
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

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (app.editsStudents) IconButton(tooltip: 'Edit details', onPressed: () => openStudentForm(context, app, s), icon: const Icon(Icons.edit_outlined)),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Center(child: Photo(student: s, size: 96)),
          const SizedBox(height: 14),
          Text(s.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          const SizedBox(height: 4),
          Text(
            [app.classText(s.klass, s.section), if (s.rollNo != null) 'Roll ${s.rollNo}', if (s.status != 'active') s.status[0].toUpperCase() + s.status.substring(1)].join(' · '),
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.text3),
          ),
          if (phone != null) ...[
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('tel:+91$phone')),
                  icon: const Icon(Icons.call_outlined, size: 19),
                  label: const Text('Call'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('https://wa.me/91$phone'), mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.chat_outlined, size: 19),
                  label: const Text('WhatsApp'),
                ),
              ),
            ]),
          ],
          if (app.seesFees && fees != null) ...[
            const SectionLabel('Fees this session'),
            Tile(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentFees(student: s, app: app))),
              child: Column(children: [
                if (fees.billed > 0) ...[
                  _Line('Due now', rupees(fees.dueNow), strong: true, color: fees.dueNow > 0 ? (fees.status == 'overdue' ? C.danger : C.warning) : C.success),
                  _Line('Paid', rupees(fees.paid)),
                  _Line('Still to pay this session', rupees(fees.balance)),
                ] else
                  const _Line('No fees set for this session yet.', ''),
                const SizedBox(height: 6),
                Row(children: [
                  Text(app.collectsFees ? 'Dues, payments and collect' : 'Dues and payments', style: TextStyle(color: C.brand, fontWeight: FontWeight.w600)),
                  Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
                ]),
              ]),
            ),
          ],
          if (app.classroom) ...[
            const SectionLabel('Messages'),
            Tile(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(app: app, studentId: s.id))),
              child: Row(children: [
                Expanded(child: Text(app.writesMessages ? 'Message the parents' : 'Conversation with the parents', style: const TextStyle(fontWeight: FontWeight.w500))),
                const Icon(Icons.chevron_right_rounded, color: C.text3),
              ]),
            ),
          ],
          if (app.role != 'accountant' && app.role != 'receptionist' && app.session != null) ...[
            const SectionLabel('Results'),
            Tile(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentResults(app: app, student: s))),
              child: const Row(children: [
                Expanded(child: Text('Marks for each exam this session', style: TextStyle(fontWeight: FontWeight.w500))),
                Icon(Icons.chevron_right_rounded, color: C.text3),
              ]),
            ),
          ],
          if (facts.isNotEmpty) ...[
            const SectionLabel('Details'),
            Tile(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(children: [
                for (var i = 0; i < facts.length; i++) ...[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 128, child: Text(facts[i].$1, style: const TextStyle(color: C.text3, fontSize: 14))),
                      Expanded(child: Text(facts[i].$2!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
                    ]),
                  ),
                ],
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false, this.color});
  final String label;
  final String value;
  final bool strong;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: strong ? C.text : C.text3, fontWeight: strong ? FontWeight.w600 : FontWeight.w400))),
          Text(value, style: TextStyle(fontWeight: strong ? FontWeight.w700 : FontWeight.w500, fontSize: strong ? 17 : 14, color: color)),
        ]),
      );
}
