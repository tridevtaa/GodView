import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import 'common.dart';

// Search for a student and pick one (to collect a fee, start a conversation).
Future<Student?> pickStudent(BuildContext context, AppState app, {bool showDue = false}) => showModalBottomSheet<Student>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.appBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusTile))),
      builder: (_) => StudentPicker(app: app, showDue: showDue),
    );

class StudentPicker extends StatefulWidget {
  const StudentPicker({super.key, required this.app, this.showDue = false});
  final bool showDue;
  final AppState app;

  @override
  State<StudentPicker> createState() => StudentPickerState();
}

class StudentPickerState extends State<StudentPicker> {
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
                    trailing: widget.showDue && (s.fees?.dueNow ?? 0) > 0 ? Text(rupees(s.fees!.dueNow), style: const TextStyle(fontWeight: FontWeight.w600)) : null,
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
