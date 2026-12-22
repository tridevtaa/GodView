import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/home_api.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _purposes = ['Meet a teacher', 'Admission', 'Fees', 'Pick up a child', 'Delivery', 'Other'];

DateTime _at(Object? iso) => DateTime.tryParse('$iso')?.toLocal() ?? DateTime.now();
String _time(Object? iso) => DateFormat('h:mm a', 'en_IN').format(_at(iso)).toLowerCase();
String _dayName(String day) => day == localDay() ? 'Today' : DateFormat('EEE, d MMM', 'en_IN').format(DateTime.parse(day));

Future<void> openVisitors(BuildContext context, AppState app) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VisitorsScreen(app: app)));

// The front desk's register, as on the web: who's here now, and the last
// seven days.
class VisitorsScreen extends StatefulWidget {
  const VisitorsScreen({super.key, required this.app});
  final AppState app;

  @override
  State<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends State<VisitorsScreen> {
  List<DbRow>? rows;
  String? error;
  bool busy = false;
  bool get edits => widget.app.level('admissions') >= 2;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    try {
      final got = await listVisitors(widget.app.school.id, DateTime(now.year, now.month, now.day - 6));
      if (mounted) {
        setState(() {
          rows = got;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the register. Check your internet and try again.');
    }
  }

  Future<void> _change(Future<void> Function() change, String failed) async {
    setState(() => busy = true);
    try {
      await change();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failed)));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _signIn() async {
    final saved = await showModalBottomSheet<DbRow>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SignIn(schoolId: widget.app.school.id),
    );
    if (saved != null && mounted) setState(() => rows = [saved, ...?rows]);
  }

  Future<void> _remove(DbRow v) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${v['name']} from the register?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove', style: TextStyle(color: C.danger))),
        ],
      ),
    );
    if (sure != true) return;
    await _change(() async {
      await deleteVisitor('${v['id']}');
      rows = rows?.where((x) => x['id'] != v['id']).toList();
    }, 'Couldn’t remove them. Try again.');
  }

  Widget _card(DbRow v) {
    final out = v['out_at'], day = localDay(_at(v['in_at']));
    final about = [v['purpose'], if (v['meeting'] != null) 'to see ${v['meeting']}', v['phone']].nonNulls.join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Tile(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${v['name']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(about, style: const TextStyle(fontSize: 13.5, color: C.text3)),
              const SizedBox(height: 3),
              Text(out != null ? '${_time(v['in_at'])} to ${_time(out)}' : 'In ${day == localDay() ? '' : '${_dayName(day)}, '}${_time(v['in_at'])}', style: const TextStyle(fontSize: 13.5, color: C.text2)),
            ]),
          ),
          if (edits && out == null)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => _change(() async {
                      final saved = await signOutVisitor('${v['id']}');
                      rows = [for (final x in rows ?? const <DbRow>[]) x['id'] == v['id'] ? saved : x];
                    }, 'Couldn’t sign them out. Try again.'),
              child: const Text('Sign out'),
            ),
          if (edits && out != null) IconButton(tooltip: 'Remove', onPressed: busy ? null : () => _remove(v), icon: const Icon(Icons.delete_outline_rounded, size: 20, color: C.text3)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = rows ?? const <DbRow>[];
    final here = list.where((v) => v['out_at'] == null).toList();
    final gone = <String, List<DbRow>>{};
    for (final v in list.where((v) => v['out_at'] != null)) {
      (gone[localDay(_at(v['in_at']))] ??= []).add(v);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Visitors')),
      floatingActionButton: edits
          ? FloatingActionButton.extended(
              onPressed: _signIn,
              backgroundColor: C.brand,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Sign in a visitor', style: TextStyle(fontWeight: FontWeight.w600)),
            )
          : null,
      body: rows == null && error == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
                if (error case final e?) ErrorNote(e, onRetry: _load) else if (list.isEmpty) const EmptyNote('No visitors this week.'),
                if (here.isNotEmpty) ...[SectionLabel('On campus · ${here.length}'), for (final v in here) _card(v)],
                for (final e in gone.entries) ...[SectionLabel(_dayName(e.key)), for (final v in e.value) _card(v)],
              ]),
            ),
    );
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn({required this.schoolId});
  final String schoolId;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final name = TextEditingController(), phone = TextEditingController(), meeting = TextEditingController();
  String purpose = _purposes.first;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    meeting.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await addVisitor(widget.schoolId, name: name.text, phone: phone.text, purpose: purpose, meeting: meeting.text);
      if (mounted) Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t sign them in. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: name, autofocus: true, maxLength: 80, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name', counterText: ''), onChanged: (_) => setState(() {})),
      const SizedBox(height: 14),
      TextField(controller: phone, maxLength: 20, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone', counterText: '')),
      const SizedBox(height: 14),
      Wrap(runSpacing: 8, children: [for (final p in _purposes) SizedBox(height: 40, child: PickChip(label: p, on: purpose == p, onTap: () => setState(() => purpose = p)))]),
      const SizedBox(height: 14),
      TextField(controller: meeting, maxLength: 80, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Who they’re here to see', counterText: '')),
      if (error case final e?) ...[const SizedBox(height: 12), ErrorNote(e)],
      const SizedBox(height: 18),
      FilledButton(onPressed: busy || name.text.trim().isEmpty ? null : _save, child: Text(busy ? 'Saving…' : 'Sign in')),
    ]),
  );
}
