import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../widgets/home_extras.dart';
import '../widgets/upi_claims.dart';
import 'shell.dart';

class StaffHomeDetails extends StatefulWidget {
  const StaffHomeDetails({super.key, required this.app, required this.results, this.refresh = 0});
  final AppState app;
  final List<DbRow>? results;
  final int refresh;

  @override
  State<StaffHomeDetails> createState() => _StaffHomeDetailsState();
}

class _StaffHomeDetailsState extends State<StaffHomeDetails> {
  final counts = <String, int>{};
  List<DbRow> claims = [];
  List<DbRow> exams = [];
  int request = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(StaffHomeDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) load();
  }

  Future<void> load() async {
    final app = widget.app;
    final id = app.school.id;
    final version = ++request;
    Future<void> read<T>(Future<T> Function() source, void Function(T) apply) async {
      try {
        final result = await source();
        if (mounted && version == request) setState(() => apply(result));
      } catch (_) {
        // Other sources can still provide cards when a request fails.
      }
    }

    Future<int> pending(String table) => db.from(table).count(CountOption.exact).eq('school_id', id).eq('status', 'pending');
    await Future.wait([
      if (app.level('admissions') >= 1)
        read(
          () async => await db.from('admissions').count(CountOption.exact).eq('school_id', id).inFilter('stage', ['enquiry', 'registered']).lte('follow_up', localDay()),
          (value) => counts['callbacks'] = value,
        ),
      if (app.level('fees') >= 2) read(() => loadPendingUpi(id), (value) => claims = value),
      if (app.role == 'owner')
        for (final table in ['access_requests', 'class_allocation_requests', 'export_requests', 'fee_structure_requests'])
          read(() => pending(table), (value) => counts[table] = value),
      if (app.seesResults && app.session != null) read(() => listDatesheet(id, app.session!.id), (value) => exams = value),
    ]);
  }

  List<(DbRow, int, int)> incomplete(List<Student> students) {
    final rows = widget.results;
    if (rows == null) return [];
    final entered = {for (final row in rows) (row['student_id'], row['exam'], row['subject'])};
    final seen = <(Object?, Object?, Object?, Object?)>{};
    final today = localDay();
    final papers = <(DbRow, int, int)>[];
    for (final exam in exams) {
      final date = exam['exam_date'] as String?;
      if (date == null || date.compareTo(today) >= 0) continue;
      final section = exam['section'] as String?;
      if (!seen.add((exam['class'], section, exam['exam_name'], exam['subject']))) continue;
      final expected = students.where((s) => s.klass == exam['class'] && (section == null || section.isEmpty || section == s.section));
      if (expected.isEmpty) continue;
      final got = expected.where((student) => entered.contains((student.id, exam['exam_name'], exam['subject']))).length;
      if (got < expected.length) papers.add((exam, got, expected.length));
    }
    return papers;
  }

  static const approvals = {
    'access_requests': 'Staff access',
    'class_allocation_requests': 'Class allocation',
    'export_requests': 'Data exports',
    'fee_structure_requests': 'Fee changes',
  };

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final students = (app.students ?? const <Student>[]).where((s) => s.active).toList();
    final gaps = app.level('students') >= 1 && app.leads
        ? {
            'Date of birth': students.where((s) => s.dob == null).length,
            'Parent phone': students.where((s) => s.parentPhone == null).length,
            'Photo': students.where((s) => s.photoPath == null && s.photoUrl == null).length,
          }
        : <String, int>{};
    final marks = app.seesResults ? incomplete(students) : <(DbRow, int, int)>[];
    final callbacks = counts['callbacks'] ?? 0;
    Future<void> officeOnWeb() async {
      final ok = await launchUrl(Uri.https('godview.in'), mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Open godview.in to continue.')));
    }

    return Column(
      children: [
        if (app.level('fees') >= 2 && claims.isNotEmpty)
          HomeCard(
            pic: 'rupee',
            title: 'UPI verification',
            action: 'Fees',
            onTap: () => Shell.goTo(context, 'fees'),
            child: Text('${rupees(claims.fold<num>(0, (total, row) => total + ((row['amount'] as num?) ?? 0)))} awaiting verification · ${claims.length} pending'),
          ),
        if (app.role == 'owner' && approvals.keys.any((key) => (counts[key] ?? 0) > 0))
          HomeCard(
            pic: 'key',
            title: 'Pending approvals',
            action: 'Open website',
            onTap: officeOnWeb,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in approvals.entries)
                  if ((counts[entry.key] ?? 0) > 0) Text('${entry.value} · ${counts[entry.key]} pending'),
              ],
            ),
          ),
        if (app.level('admissions') >= 1 && callbacks > 0)
          HomeCard(pic: 'admission', title: 'Admission follow-ups', action: 'Open website', onTap: officeOnWeb, child: Text('$callbacks callbacks due')),
        if (gaps.values.any((value) => value > 0))
          HomeCard(
            pic: 'id-card',
            title: 'Student record gaps',
            action: 'Students',
            onTap: () => Shell.goTo(context, 'students'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in gaps.entries)
                  if (entry.value > 0) Text('${entry.key} · ${entry.value} missing'),
              ],
            ),
          ),
        if (marks.isNotEmpty)
          HomeCard(
            pic: 'results',
            title: 'Incomplete marks',
            action: 'Results',
            onTap: () => Shell.goTo(context, 'academics', 'results'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${marks.length} papers still need marks'),
                for (final (paper, got, expected) in marks.take(3))
                  Text('${paper['subject']} · ${app.classText('${paper['class']}', paper['section'] as String?)} · $got/$expected entered'),
              ],
            ),
          ),
      ],
    );
  }
}
