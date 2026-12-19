import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../data/api.dart';
import '../data/models.dart';
import 'account.dart';
import 'notices.dart';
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
            if (app.seesNotices) ...[const SizedBox(height: 12), _LatestNotices(key: ValueKey(app.school.id), app: app)],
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

// The newest notices (pinned first), with the way to the noticeboard.
class _LatestNotices extends StatefulWidget {
  const _LatestNotices({super.key, required this.app});
  final AppState app;

  @override
  State<_LatestNotices> createState() => _LatestNoticesState();
}

class _LatestNoticesState extends State<_LatestNotices> {
  List<Notice>? notices;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await listNotices(widget.app.school.id);
      if (mounted) setState(() => notices = got);
    } catch (_) {
      if (mounted) setState(() => notices = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final top = (notices ?? const <Notice>[]).take(3).toList();
    return Tile(
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
        _load();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.campaign_outlined, size: 20, color: C.brand),
          const SizedBox(width: 8),
          const Expanded(child: Text('Notices', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          Text(app.postsNotices ? 'See all or post' : 'See all', style: const TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13)),
          const Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
        ]),
        if (notices != null && top.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 10), child: Text('Nothing posted yet.', style: TextStyle(color: C.text3))),
        for (final n in top)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 24,
                height: 20,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Icon(n.pinned ? Icons.push_pin_rounded : Icons.circle, size: n.pinned ? 15 : 7, color: n.pinned ? C.brand : C.text3),
                ),
              ),
              Expanded(child: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, height: 1.3))),
              const SizedBox(width: 10),
              Text(noticeWhen(n.createdAt), style: const TextStyle(fontSize: 12.5, color: C.text3)),
            ]),
          ),
      ]),
    );
  }
}
