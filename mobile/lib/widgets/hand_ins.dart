import 'package:flutter/material.dart';

import '../data/home_api.dart';
import '../data/home_facts.dart' show Tone;
import '../data/models.dart';
import '../theme.dart';
import 'home_art.dart';

const _word = {null: 'Not yet', 'in': 'Handed in', 'late': 'Late'};
const _next = {null: 'in', 'in': 'late', 'late': null};

// Who has handed this homework in. A tap goes from not yet, to handed in, to
// late. marks: student id -> 'in' or 'late'; changed here as they're tapped.
class HandIns extends StatefulWidget {
  const HandIns({super.key, required this.schoolId, required this.homeworkId, required this.kids, required this.marks, this.edits = false});
  final String schoolId, homeworkId;
  final List<Student> kids;
  final Map<String, String> marks;
  final bool edits;

  @override
  State<HandIns> createState() => _HandInsState();
}

class _HandInsState extends State<HandIns> {
  bool open = false;
  final saving = <String>{};

  Future<void> _mark(String id) async {
    final before = widget.marks[id], next = _next[before];
    void put(String? state) => state == null ? widget.marks.remove(id) : widget.marks[id] = state;
    setState(() {
      put(next);
      saving.add(id);
    });
    try {
      await setHandIn(widget.schoolId, widget.homeworkId, id, next);
    } catch (_) {
      put(before);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That didn’t save. Try again.')));
    }
    saving.remove(id);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final kids = widget.kids, got = kids.where((k) => widget.marks.containsKey(k.id)).length;
    if (kids.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 10, 8, 6),
          child: Row(children: [
            Expanded(child: ShareBar(got / kids.length, tone: Tone.good)),
            const SizedBox(width: 12),
            Text('$got of ${kids.length} handed in', style: const TextStyle(fontSize: 13, color: C.text2)),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: C.text3),
          ]),
        ),
      ),
      if (open)
        for (final k in kids)
          Row(children: [
            Expanded(child: Text(k.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5))),
            const SizedBox(width: 8),
            Semantics(
              label: '${k.name}: ${_word[widget.marks[k.id]]}',
              excludeSemantics: true,
              button: widget.edits,
              child: TextButton(
                onPressed: !widget.edits || saving.contains(k.id) ? null : () => _mark(k.id),
                style: TextButton.styleFrom(minimumSize: const Size(92, 36), padding: const EdgeInsets.symmetric(horizontal: 10), visualDensity: VisualDensity.compact),
                child: Text(
                  _word[widget.marks[k.id]]!,
                  style: TextStyle(fontWeight: FontWeight.w700, color: switch (widget.marks[k.id]) { 'in' => C.success, 'late' => C.warning, _ => C.text3 }),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ]),
    ]);
  }
}
