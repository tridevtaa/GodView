import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'student_fees.dart';

// Fees at a glance: the session's totals, what came in today, and who has
// something due now (overdue first). Tap anyone to see or collect.
class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  DbRow? summary;
  List<DbRow>? today;
  String error = '';
  String query = '';
  String? loadedFor; // the session the numbers are for

  Future<void> _load(AppState app) async {
    final session = app.session;
    if (session == null) return;
    loadedFor = session.id;
    try {
      final day = localDay();
      final results = await Future.wait([feeSessionSummary(session.id), feeCollection(app.school.id, day, day)]);
      if (!mounted) return;
      setState(() {
        summary = results[0] as DbRow?;
        today = results[1] as List<DbRow>;
        error = '';
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load fees. Check your internet and try again.');
    }
  }

  void _open(AppState app, Student s, {bool collect = false}) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentFees(student: s, app: app, collectNow: collect)));
    if (mounted) _load(app);
  }

  Future<void> _pickAndCollect(AppState app) async {
    final s = await showModalBottomSheet<Student>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.appBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusTile))),
      builder: (_) => _StudentPicker(app: app),
    );
    if (s != null && mounted) _open(app, s, collect: true);
  }

  num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.session != null && loadedFor != app.session!.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(app));
      loadedFor = app.session!.id;
    }
    final q = query.trim().toLowerCase();
    final due = (app.students ?? const <Student>[])
        .where((s) => s.status != 'left' && (s.fees?.dueNow ?? 0) > 0)
        .where((s) => q.isEmpty || '${s.name} ${s.fatherName ?? ''} ${s.admissionNo ?? ''}'.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        final o = (b.fees!.status == 'overdue' ? 1 : 0).compareTo(a.fees!.status == 'overdue' ? 1 : 0);
        return o != 0 ? o : b.fees!.dueNow.compareTo(a.fees!.dueNow);
      });
    final todayTotal = (today ?? const []).fold<num>(0, (t, p) => t + _n(p['amount']));

    return Scaffold(
      appBar: AppBar(title: const Text('Fees')),
      floatingActionButton: app.collectsFees && app.session != null
          ? Padding(
              padding: const EdgeInsets.only(bottom: 78),
              child: FloatingActionButton.extended(
                onPressed: () => _pickAndCollect(app),
                backgroundColor: C.brand,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Collect', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            )
          : null,
      body: app.session == null
          ? const Padding(padding: EdgeInsets.all(24), child: Text('Import your students first; fees are tracked per session.', style: TextStyle(color: C.text3)))
          : RefreshIndicator(
              onRefresh: () => Future.wait([_load(app), app.load()]),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 170),
                children: [
                  if (error.isNotEmpty) ...[ErrorNote(error, onRetry: () => _load(app)), const SizedBox(height: 12)],
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: _Stat(
                        label: 'Due now',
                        value: summary == null ? null : rupees(_n(summary!['due_now'])),
                        sub: summary == null ? '' : '${plural(_n(summary!['students_due']).toInt(), 'student')} owe',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Stat(
                        label: 'Collected today',
                        value: today == null ? null : rupees(todayTotal),
                        sub: today == null ? '' : plural(today!.length, 'payment'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  if (summary != null)
                    Tile(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Session ${app.session!.name}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: C.text2)),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: _n(summary!['billed']) == 0 ? 0 : (_n(summary!['collected']) / _n(summary!['billed'])).clamp(0, 1).toDouble(),
                            minHeight: 8,
                            backgroundColor: C.surface2,
                            color: C.brand,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('${rupees(_n(summary!['collected']))} collected of ${rupees(_n(summary!['billed']))}', style: const TextStyle(fontSize: 13, color: C.text2)),
                        Text('${rupees(_n(summary!['outstanding']))} still to come this session', style: const TextStyle(fontSize: 13, color: C.text3)),
                      ]),
                    ),
                  if ((today ?? const []).isNotEmpty) ...[
                    const SectionLabel('Today'),
                    Tile(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Column(children: [
                        for (var i = 0; i < today!.length; i++) ...[
                          if (i > 0) const Divider(),
                          _todayRow(today![i]),
                        ],
                      ]),
                    ),
                  ],
                  const SectionLabel('Due now'),
                  TextField(
                    onChanged: (v) => setState(() => query = v),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: C.text3), hintText: 'Find a student'),
                  ),
                  const SizedBox(height: 10),
                  if (app.students == null)
                    const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
                  else if (due.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(q.isEmpty ? 'Nothing is due right now.' : 'No one matches.', style: const TextStyle(color: C.text3)),
                    )
                  else
                    for (final s in due.take(200)) _dueRow(app, s),
                ],
              ),
            ),
    );
  }

  Widget _todayRow(DbRow p) {
    final student = p['student'] as Map?;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${student?['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${p['receipt_no']} · ${methodLabel[p['method']] ?? p['method']}', style: const TextStyle(color: C.text3, fontSize: 12)),
          ]),
        ),
        Text(rupees(_n(p['amount'])), style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _dueRow(AppState app, Student s) {
    final overdue = s.fees!.status == 'overdue';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tile(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _open(app, s),
        child: Row(children: [
          Photo(student: s, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(app.classText(s.klass, s.section), style: const TextStyle(color: C.text3, fontSize: 12)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(rupees(s.fees!.dueNow), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(overdue ? 'Overdue' : 'Due', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: overdue ? C.danger : C.warning)),
          ]),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.sub});
  final String label;
  final String? value;
  final String sub;

  @override
  Widget build(BuildContext context) => Tile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: C.text2)),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value ?? '…', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
          ),
          const SizedBox(height: 4),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: C.text3)),
        ]),
      );
}

// Pick the student who's paying.
class _StudentPicker extends StatefulWidget {
  const _StudentPicker({required this.app});
  final AppState app;

  @override
  State<_StudentPicker> createState() => _StudentPickerState();
}

class _StudentPickerState extends State<_StudentPicker> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final matches = q.isEmpty
        ? const <Student>[]
        : (widget.app.students ?? const <Student>[])
            .where((s) => s.status != 'left' && '${s.name} ${s.fatherName ?? ''} ${s.admissionNo ?? ''}'.toLowerCase().contains(q))
            .take(30)
            .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: C.text3), hintText: 'Which student?'),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                for (final s in matches)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: Photo(student: s, size: 40),
                    title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text([widget.app.classText(s.klass, s.section), if (s.fatherName != null) s.fatherName!].join(' · ')),
                    trailing: (s.fees?.dueNow ?? 0) > 0 ? Text(rupees(s.fees!.dueNow), style: const TextStyle(fontWeight: FontWeight.w600)) : null,
                    onTap: () => Navigator.of(context).pop(s),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
