import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/home_api.dart';
import '../data/home_facts.dart' show dayMonth;
import '../data/models.dart';
import '../theme.dart';
import 'common.dart';
import 'home_extras.dart';

const _kinds = {'sports': 'Sports', 'academic': 'Academic', 'cultural': 'Cultural', 'environment': 'Environment', 'other': 'Other'};

// One student's awards: on their profile for staff, under Results for
// parents. Nothing at all when there are none and none can be added.
class StudentAwards extends StatefulWidget {
  const StudentAwards({super.key, required this.schoolId, required this.studentId, this.canAdd = false, this.mayRemove});
  final String schoolId, studentId;
  final bool canAdd;
  final bool Function(DbRow)? mayRemove;

  @override
  State<StudentAwards> createState() => _StudentAwardsState();
}

class _StudentAwardsState extends State<StudentAwards> {
  List<DbRow>? rows;

  @override
  void initState() {
    super.initState();
    listAwards(studentId: widget.studentId).then((r) {
      if (mounted) setState(() => rows = r);
    }, onError: (_) {});
  }

  Future<void> _add() async {
    final saved = await showModalBottomSheet<DbRow>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddAward(schoolId: widget.schoolId, studentId: widget.studentId),
    );
    if (saved != null && mounted) setState(() => rows = [saved, ...?rows]..sort((a, b) => '${b['won_on']}'.compareTo('${a['won_on']}')));
  }

  Future<void> _remove(DbRow r) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove “${r['title']}”?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove', style: TextStyle(color: C.danger))),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await deleteAward('${r['id']}');
      if (mounted) setState(() => rows = rows?.where((x) => x['id'] != r['id']).toList());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t remove it. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    if (list == null || (list.isEmpty && !widget.canAdd)) return const SizedBox.shrink();
    return HomeCard(
      icon: Icons.emoji_events_outlined,
      title: 'Awards',
      action: widget.canAdd ? 'Add' : null,
      onTap: widget.canAdd ? _add : null,
      child: list.isEmpty
          ? const Text('No awards yet.', style: TextStyle(color: C.text3))
          : Column(children: [
              for (final r in list)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['title']}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                        Text('${_kinds[r['category']] ?? 'Other'} · ${dayMonth('${r['won_on']}')} ${'${r['won_on']}'.substring(0, 4)}', style: const TextStyle(fontSize: 13, color: C.text3)),
                      ]),
                    ),
                    if (widget.mayRemove?.call(r) ?? false) IconButton(tooltip: 'Remove', visualDensity: VisualDensity.compact, onPressed: () => _remove(r), icon: const Icon(Icons.close_rounded, size: 18, color: C.text3)),
                  ]),
                ),
            ]),
    );
  }
}

class _AddAward extends StatefulWidget {
  const _AddAward({required this.schoolId, required this.studentId});
  final String schoolId, studentId;

  @override
  State<_AddAward> createState() => _AddAwardState();
}

class _AddAwardState extends State<_AddAward> {
  final title = TextEditingController();
  String kind = 'sports', on = localDay();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await addAward(widget.schoolId, widget.studentId, title: title.text, category: kind, on: on);
      if (mounted) Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save it. Try again.';
        });
      }
    }
  }

  Future<void> _day() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.parse(on), firstDate: DateTime(now.year - 15), lastDate: now);
    if (d != null && mounted) setState(() => on = localDay(d));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      TextField(
        controller: title,
        autofocus: true,
        maxLength: 120,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Award', hintText: 'e.g. Gold in the district relay', counterText: ''),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      Wrap(runSpacing: 8, children: [for (final e in _kinds.entries) SizedBox(height: 40, child: PickChip(label: e.value, on: kind == e.key, onTap: () => setState(() => kind = e.key)))]),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: _day, icon: const Icon(Icons.event_rounded, size: 18), label: Text('${dayMonth(on)} ${on.substring(0, 4)}')),
      if (error case final e?) ...[const SizedBox(height: 12), ErrorNote(e)],
      const SizedBox(height: 18),
      FilledButton(onPressed: busy || title.text.trim().isEmpty ? null : _save, child: Text(busy ? 'Saving…' : 'Save')),
    ]),
  );
}
