import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'account.dart';
import 'shell.dart';

// Home, kept calm: a greeting, then the few numbers worth a glance.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final students = app.students;
    final active = students?.where((s) => s.active).toList() ?? [];
    final classes = {for (final s in active) '${s.klass}|${s.section ?? ''}'}.length;
    final fees = app.seesFees ? active.where((s) => s.fees != null).toList() : const [];
    final dueNow = fees.fold<num>(0, (t, s) => t + s.fees!.dueNow);
    final overdue = fees.where((s) => s.fees!.status == 'overdue').length;
    final first = app.displayName.split(' ').first;

    return Scaffold(
      appBar: AppBar(
        title: Text(app.school.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Account',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const AccountScreen()))),
              icon: CircleAvatar(
                radius: 17,
                backgroundColor: C.brandSoft,
                child: Text(initials(app.displayName), style: const TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: app.load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('${_greeting()}${first.contains('@') ? '' : ', $first'}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.3)),
            ),
            if (app.session != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Text('Session ${app.session!.name}', style: const TextStyle(color: C.text3)),
              ),
            const SizedBox(height: 18),
            if (app.error != null) ...[ErrorNote(app.error!, onRetry: app.load), const SizedBox(height: 12)],
            Row(children: [
              Expanded(
                child: _Stat(
                  label: app.leads ? 'Students' : 'My students',
                  value: students == null ? null : count(active.length),
                  sub: students == null ? '' : plural(classes, 'class', 'classes'),
                  onTap: () => Shell.goTo(context, 'students'),
                ),
              ),
              if (app.seesFees) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: _Stat(
                    label: 'Fees due now',
                    value: students == null ? null : rupees(dueNow),
                    sub: overdue == 0 ? 'Nothing overdue' : '${plural(overdue, 'student')} overdue',
                    subColor: overdue == 0 ? C.success : C.danger,
                    onTap: () => Shell.goTo(context, 'fees'),
                  ),
                ),
              ],
            ]),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.sub, this.subColor, this.onTap});
  final String label;
  final String? value;
  final String sub;
  final Color? subColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tile(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: C.text2)),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value ?? '…', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
        ),
        const SizedBox(height: 4),
        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: subColor ?? C.text3)),
      ]),
    );
  }
}
