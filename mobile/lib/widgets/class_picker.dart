import 'package:flutter/material.dart';

import '../data/models.dart';
import 'common.dart';

// A class and its section; '' is the whole class.
typedef ClassKey = (String, String);

// Picked classes as the database keeps them.
List<DbRow> classRows(Set<ClassKey> picked, ClassKey? inCharge) => [for (final p in picked) {'class': p.$1, 'section': p.$2, 'in_charge': p == inCharge}];

// Every class of the school, to pick the ones a teacher has and the one
// they're class teacher of.
class ClassPicker extends StatelessWidget {
  const ClassPicker({super.key, required this.grades, required this.picked, required this.inCharge, required this.onChanged});
  final List<Grade> grades; // in the school's order
  final Set<ClassKey> picked;
  final ClassKey? inCharge;
  final void Function(Set<ClassKey> picked, ClassKey? inCharge) onChanged;

  // The whole class replaces its sections, and they it.
  void _toggle(String klass, String section) {
    final it = (klass, section), next = {...picked};
    if (!next.remove(it)) {
      next.removeWhere((p) => p.$1 == klass && (section.isEmpty || p.$2.isEmpty));
      next.add(it);
    }
    onChanged(next, next.contains(inCharge) ? inCharge : null);
  }

  @override
  Widget build(BuildContext context) {
    final mine = [
      for (final g in grades)
        for (final s in ['', ...g.sections])
          if (picked.contains((g.code, s))) ((g.code, s), s.isEmpty ? g.label : '${g.label} · $s'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Tile(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          for (final (i, g) in grades.indexed) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                SizedBox(width: 84, child: Text(g.label, style: const TextStyle(fontWeight: FontWeight.w600))),
                Expanded(
                  child: Wrap(runSpacing: 4, children: [
                    PickChip(label: g.sections.length > 1 ? 'All' : g.sections.firstOrNull ?? 'Whole class', on: picked.contains((g.code, '')), onTap: () => _toggle(g.code, '')),
                    if (g.sections.length > 1)
                      for (final s in g.sections) PickChip(label: s, on: picked.contains((g.code, s)), onTap: () => _toggle(g.code, s)),
                  ]),
                ),
              ]),
            ),
          ],
        ]),
      ),
      if (mine.isNotEmpty) ...[
        const SizedBox(height: 18),
        DropdownButtonFormField<ClassKey?>(
          key: ValueKey((inCharge, mine.length)),
          initialValue: inCharge,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Class teacher of'),
          items: [
            const DropdownMenuItem(value: null, child: Text('None')),
            for (final (key, label) in mine) DropdownMenuItem(value: key, child: Text(label)),
          ],
          onChanged: (v) => onChanged(picked, v),
        ),
      ],
    ]);
  }
}
