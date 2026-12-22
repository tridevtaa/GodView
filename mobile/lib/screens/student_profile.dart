import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../data/api.dart' show studentResults, studentLedger;
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/awards.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import 'messages.dart';
import '../parent/parent_api.dart' show attendanceMonth;

import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'results.dart';
import 'student_fees.dart';
import 'student_form.dart';

// One student: photo, class, a call or WhatsApp to the parent, details and
// (for the office) fees.
class StudentProfile extends StatefulWidget {
  const StudentProfile({super.key, required this.student, required this.app});
  final Student student;
  final AppState app;

  @override
  State<StudentProfile> createState() => _StudentProfileState();
}

String? parentNumber(Student student) {
  for (final number in [student.parentPhone, student.fatherPhone, student.motherPhone]) {
    final digits = (number ?? '').replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^(91|0)(?=\d{10}$)'), '');
    if (digits.length == 10) return digits;
  }
  return null;
}

class _StudentProfileState extends State<StudentProfile> {
  AppState get app => widget.app;
  Student get student => widget.student;

  @override
  void initState() {
    super.initState();
    final school = app.school.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && school == app.school.id) app.rememberStudent(student.id);
    });
  }

  void _viewPhoto(Student s) {
    showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              ListTile(
                title: Text(s.name, style: const TextStyle(color: Colors.white)),
                trailing: CloseButton(color: Colors.white, onPressed: () => Navigator.pop(ctx)),
              ),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: CachedNetworkImage(
                      imageUrl: s.photo!,
                      cacheKey: s.photoPath ?? s.photo,
                      fit: BoxFit.contain,
                      placeholder: (_, _) => const CircularProgressIndicator(),
                      errorWidget: (_, _, _) => const Text('Photo unavailable', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    // The latest copy, so an edit shows straight away.
    final s = app.students?.where((x) => x.id == student.id).firstOrNull ?? student;
    final phone = parentNumber(s);
    final group = s.text('sibling_group');
    final siblings = group.isEmpty
        ? <Student>[]
        : (app.students ?? const <Student>[]).where((other) => other.id != s.id && other.status != 'left' && other.text('sibling_group') == group).toList();
    final facts = <(String, String?)>[
      ('Parent phone', s.parentPhone != s.fatherPhone && s.parentPhone != s.motherPhone ? s.parentPhone : null),
      ('Date of birth', longDate(s.dob)),
      ('Gender', s.genderText),
      ('Father', s.fatherName),
      ('Mother', s.motherName),
      ('Father’s phone', s.fatherPhone),
      ('Mother’s phone', s.motherPhone),
      ('Address', s.address),
      if (s.usesBus) ('Bus route', s.text('transport_route')),
      if (s.usesBus) ('Pickup point', s.pickupPoint),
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
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatScreen(app: app, studentId: s.id),
            ),
          ),
        ),
      if (app.role != 'accountant' && app.role != 'receptionist' && app.session != null)
        SmallTile(
          pic: 'results',
          label: 'Results',
          value: 'Every exam',
          sub: 'Marks this session',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => StudentResults(app: app, student: s),
            ),
          ),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x40FFFFFF)),
                      child: s.photo == null
                          ? Photo(student: s, size: 72)
                          : Semantics(
                              button: true,
                              label: 'View photo',
                              child: GestureDetector(
                                onTap: () => _viewPhoto(s),
                                child: Photo(student: s, size: 72),
                              ),
                            ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [app.classText(s.klass, s.section), if (s.rollNo != null) 'Roll ${s.rollNo}'].join(' · '),
                            style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14, fontWeight: FontWeight.w500),
                          ),
                          if (s.admissionNo != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('Admission #${s.admissionNo}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                            ),
                          if (s.status != 'active') ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
                              child: Text(
                                s.status[0].toUpperCase() + s.status.substring(1),
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (phone != null) ...[
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _GlassButton(icon: Icons.call_rounded, label: 'Call', onTap: () => launchUrl(Uri.parse('tel:+91$phone'))),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _GlassButton(
                          icon: Icons.chat_rounded,
                          label: 'WhatsApp',
                          onTap: () => launchUrl(Uri.parse('https://wa.me/91$phone'), mode: LaunchMode.externalApplication),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (app.seesFees && fees != null)
            HomeCard(
              icon: Icons.currency_rupee_rounded,
              title: 'Fees this session',
              action: app.collectsFees ? 'Collect' : 'Open',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => StudentFees(student: s, app: app),
                ),
              ),
              child: fees.billed <= 0
                  ? const Text('No fees set for this session yet.', style: TextStyle(color: C.text3))
                  : Row(
                      children: [
                        MiniRing(fees.paid / fees.billed, size: 66, color: fees.status == 'overdue' ? C.danger : C.success),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                fees.dueNow > 0 ? (fees.status == 'overdue' ? 'Overdue' : 'Due now') : 'Nothing due now',
                                style: const TextStyle(fontSize: 13, color: C.text3, fontWeight: FontWeight.w600),
                              ),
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
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          if (links.length == 2) TilePair(links[0], links[1]) else if (links.length == 1) Padding(padding: const EdgeInsets.only(top: 12), child: links.first),
          _Activity(app: app, student: s),
          if (app.seesAttendance) _AttendanceHistory(studentId: s.id),
          StudentAwards(
            key: ValueKey('awards-${s.id}'),
            schoolId: app.school.id,
            studentId: s.id,
            canAdd: app.level('students') >= 2 || app.role == 'teacher',
            mayRemove: (r) => (app.leads && app.level('students') >= 2) || r['created_by'] == app.email,
          ),
          if (siblings.isNotEmpty)
            HomeCard(
              icon: Icons.people_outline,
              title: 'Siblings',
              child: Column(
                children: [
                  for (final other in siblings)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Photo(student: other),
                      title: Text(other.name),
                      subtitle: Text(app.classText(other.klass, other.section)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => StudentProfile(student: other, app: app),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (facts.isNotEmpty)
            HomeCard(
              icon: Icons.badge_outlined,
              title: 'Details',
              child: Column(
                children: [
                  for (var i = 0; i < facts.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 120,
                            child: Text(facts[i].$1, style: const TextStyle(color: C.text3, fontSize: 13.5)),
                          ),
                          Expanded(
                            child: Text(facts[i].$2!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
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
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x3DFFFFFF)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 19),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AttendanceHistory extends StatefulWidget {
  const _AttendanceHistory({required this.studentId});
  final String studentId;

  @override
  State<_AttendanceHistory> createState() => _AttendanceHistoryState();
}

class _AttendanceHistoryState extends State<_AttendanceHistory> {
  final now = DateTime.now();
  late DateTime month = DateTime(now.year, now.month);
  late Future<List<DbRow>> days = attendanceMonth(widget.studentId, localDay(month));

  void move(int delta) => setState(() {
    month = DateTime(month.year, month.month + delta);
    days = attendanceMonth(widget.studentId, localDay(month));
  });

  @override
  Widget build(BuildContext context) => HomeCard(
    title: 'Attendance',
    icon: Icons.event_available_outlined,
    child: Column(
      children: [
        Row(
          children: [
            IconButton(tooltip: 'Previous month', icon: const Icon(Icons.chevron_left), onPressed: () => move(-1)),
            Expanded(
              child: Text(
                DateFormat('MMMM yyyy', 'en_IN').format(month),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(tooltip: 'Next month', icon: const Icon(Icons.chevron_right), onPressed: month.year == now.year && month.month == now.month ? null : () => move(1)),
          ],
        ),
        FutureBuilder<List<DbRow>>(
          future: days,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
            if (snapshot.hasError) return ErrorNote('Couldn’t load attendance.', onRetry: () => move(0));
            final rows = snapshot.data!;
            if (rows.isEmpty) return const Text('No attendance recorded this month.');
            final present = rows.where((r) => r['status'] == 'present' || r['status'] == 'late').length;
            return Column(
              children: [
                LinearProgressIndicator(value: present / rows.length, minHeight: 6, borderRadius: BorderRadius.circular(8)),
                const SizedBox(height: 10),
                Text('Present $present of ${rows.length} days · ${(100 * present / rows.length).round()}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                ExpansionTile(
                  key: ValueKey(month),
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Daily records'),
                  children: [for (final row in rows.reversed) ListTile(dense: true, title: Text(longDate(row['day'])), trailing: Text('${row['status']}'))],
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _Activity extends StatefulWidget {
  const _Activity({required this.app, required this.student});
  final AppState app;
  final Student student;
  @override
  State<_Activity> createState() => _ActivityState();
}

class _ActivityState extends State<_Activity> {
  Future<List<(String, String)>>? source;
  Future<List<(String, String)>> load() async {
    final app = widget.app, s = widget.student;
    final events = <(String, String)>[];
    if (s.admissionDate != null) events.add((s.admissionDate!, 'Admitted'));
    await Future.wait([
      if (app.seesFees)
        studentLedger(app.school.id, s.id).then((ledger) {
          for (final p in ledger.$2) {
            events.add((p.paidOn, 'Receipt ${p.receiptNo} · ${rupees(p.amount)}'));
            if (p.status == 'cancelled') events.add(('${p.raw['cancelled_at'] ?? p.paidOn}', 'Receipt ${p.receiptNo} cancelled'));
          }
        }),
      if (app.seesResults && app.session != null)
        studentResults(s.id, app.session!.id).then((rows) {
          final exams = <String, (num, num, String)>{};
          for (final r in rows) {
            final grade = num.tryParse('${r['marks']}'), max = num.tryParse('${r['max_marks']}');
            if (grade == null || max == null || max <= 0) continue;
            final exam = '${r['exam']}';
            final prev = exams[exam] ?? (0, 0, '');
            final date = '${r['updated_at'] ?? ''}';
            exams[exam] = (prev.$1 + grade, prev.$2 + max, date.compareTo(prev.$3) > 0 ? date : prev.$3);
          }
          for (final e in exams.entries) {
            events.add((e.value.$3, '${e.key} · ${(100 * e.value.$1 / e.value.$2).round()}%'));
          }
        }),
      if (app.seesAttendance)
        attendanceMonth(s.id, localDay()).then((rows) {
          for (final r in rows.where((r) => r['status'] != 'present')) {
            events.add(('${r['day']}', 'Attendance · ${r['status']}'));
          }
        }),
    ]);
    return events..sort((a, b) => b.$1.compareTo(a.$1));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Tile(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        title: const Text('Student activity'),
        onExpansionChanged: (open) => setState(() => source = open ? load() : null),
        children: [
          if (source != null)
            FutureBuilder<List<(String, String)>>(
              future: source,
              builder: (_, snap) {
                if (snap.hasError) return ErrorNote('Couldn’t load activity.', onRetry: () => setState(() => source = load()));
                if (!snap.hasData) return const LinearProgressIndicator();
                if (snap.data!.isEmpty) return const ListTile(title: Text('No activity recorded.'));
                return Column(
                  children: [for (final item in snap.data!.take(20)) ListTile(dense: true, title: Text(item.$2), subtitle: Text(longDate(item.$1)))],
                );
              },
            ),
        ],
      ),
    ),
  );
}
