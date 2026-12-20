import 'package:flutter/material.dart';

import '../theme.dart';

// The app colour. Owners set the school's, for everyone ([saveForSchool]);
// anyone else's pick stays on their phone. Tap one to see it at once.
class AccentPicker extends StatefulWidget {
  const AccentPicker({super.key, this.saveForSchool});
  final Future<void> Function(String key)? saveForSchool;

  @override
  State<AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends State<AccentPicker> {
  bool saving = false;

  Future<void> _pick(Accent a) async {
    final save = widget.saveForSchool;
    if (a == accent.value || saving) return;
    if (save == null) {
      useMyAccent(a.key);
      return setState(() {});
    }
    final was = schoolAccent;
    useMyAccent(null);
    useAccent(a.key);
    setState(() => saving = true);
    try {
      await save(a.key);
    } catch (_) {
      useAccent(was.key);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t save the colour. Check your internet and try again.')));
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.saveForSchool != null
        ? 'Buttons, the tab bar and the main cards take this colour, for everyone at your school.'
        : 'Buttons, the tab bar and the main cards take this colour on your phone. ${schoolAccent.name} is your school’s.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(note, style: const TextStyle(color: C.text3, fontSize: 13)),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 0,
            runSpacing: 14,
            children: [
              for (final a in accents)
                SizedBox(
                  width: box.maxWidth / 4,
                  child: Semantics(
                    button: true,
                    selected: a == accent.value,
                    label: '${a.name} colour',
                    child: GestureDetector(
                      onTap: () => _pick(a),
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            width: 48,
                            height: 48,
                            padding: EdgeInsets.all(a == accent.value ? 3 : 0),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: a == accent.value ? a.main : Colors.transparent, width: 2),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a.light, a.main, a.deep]),
                                boxShadow: [BoxShadow(color: a.main.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4), spreadRadius: -3)],
                              ),
                              child: a == accent.value ? const Center(child: Icon(Icons.check_rounded, color: Colors.white, size: 20)) : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            a.name,
                            style: TextStyle(fontSize: 12, fontWeight: a == accent.value ? FontWeight.w700 : FontWeight.w500, color: a == accent.value ? C.text : C.text2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
