import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/swipe_back.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/list_page.dart';
import '../widgets/upi_claims.dart';
import 'student_fees.dart';
import 'collection_report.dart';

// Fees: an indigo card with what's due, how much of the session is in, and
// today's takings; then who owes (overdue first), overdue only, today's
// payments, or the classes by what they owe. Tap anyone to see or collect.
class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  DbRow? summary;
  List<DbRow>? today;
  String error = '';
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
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StudentFees(student: s, app: app, collectNow: collect),
      ),
    );
    if (mounted) _load(app);
  }

  num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

  // Pinned list: due, overdue, today's payments, or by class.
  String view = 'due';
  String? open; // a class ('klass|section') opened from the tiles
  int wave = 0;

  void _show(String v, [String? cls]) {
    HapticFeedback.selectionClick();
    setState(() {
      view = v;
      open = cls;
      wave++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.session != null && loadedFor != app.session!.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(app));
      loadedFor = app.session!.id;
    }
    final due = (app.students ?? const <Student>[]).where((s) => s.status != 'left' && (s.fees?.dueNow ?? 0) > 0).toList()
      ..sort((a, b) {
        final o = (b.fees!.status == 'overdue' ? 1 : 0).compareTo(a.fees!.status == 'overdue' ? 1 : 0);
        return o != 0 ? o : b.fees!.dueNow.compareTo(a.fees!.dueNow);
      });
    final overdue = due.where((s) => s.fees!.status == 'overdue').toList();
    final paid = today ?? const <DbRow>[];
    final todayTotal = paid.fold<num>(0, (t, p) => t + _n(p['amount']));
    final billed = summary == null ? 0 : _n(summary!['billed']);
    final share = billed == 0 ? 0.0 : (_n(summary!['collected']) / billed).clamp(0, 1).toDouble();

    // Who owes, by class: the most owed first.
    final classes = <String, List<Student>>{};
    for (final s in due) {
      classes.putIfAbsent('${s.klass}|${s.section ?? ''}', () => []).add(s);
    }
    num owed(List<Student> l) => l.fold<num>(0, (t, s) => t + s.fees!.dueNow);
    final byClass = classes.keys.toList()..sort((a, b) => owed(classes[b]!).compareTo(owed(classes[a]!)));
    String label(String key) {
      final [k, sec] = key.split('|');
      return app.classText(k, sec);
    }

    final views = {'due': 'Due now', 'overdue': 'Overdue', if (paid.isNotEmpty) 'today': 'Today', 'classes': 'Classes'};
    final sizes = {'due': due.length, 'overdue': overdue.length, 'today': paid.length, 'classes': 0};
    if (!views.containsKey(view)) view = 'due';
    final List<Student> listed = switch (view) {
      'overdue' => overdue,
      'classes' => open == null ? const [] : (classes[open] ?? const []),
      _ => due,
    };

    if (app.session == null) {
      return const Scaffold(
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Import your students first; fees are tracked per session.', style: TextStyle(color: C.text3)),
          ),
        ),
      );
    }

    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _show('classes'),
      child: SwipeBack(on: () => open != null, onBack: () => _show('classes'), child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () => Future.wait([_load(app), app.load()]),
              edgeOffset: PinnedChips.height,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  SliverToBoxAdapter(
                    child: Row(
                      children: [
                        const Expanded(child: PageTitle('Fees')),
                        TextButton.icon(
                          icon: const Icon(Icons.bar_chart_rounded),
                          label: const Text('Report'),
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CollectionReport(app: app))),
                        ),
                        const SizedBox(width: 12),
                      ],
                    ),
                  ),
                  if (error.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: ErrorNote(error, onRetry: () => _load(app)),
                      ),
                    ),
                  if (app.collectsFees)
                    SliverToBoxAdapter(
                      child: UpiClaims(
                        key: ValueKey('upi-${app.school.id}'),
                        app: app,
                        onChanged: () {
                          _load(app);
                          app.load();
                        },
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: IndigoCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BigStat(
                              label: 'Due now',
                              value: summary == null ? null : _n(summary!['due_now']),
                              format: rupees,
                              sub: summary == null ? '' : plural(_n(summary!['students_due']).toInt(), 'student'),
                              onTap: () => _show('due'),
                            ),
                            if (summary != null) ...[
                              const SizedBox(height: 14),
                              _SessionBar(share: share, label: '${(share * 100).round()}% of ${app.session!.name} collected'),
                            ],
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: MiniStat(label: 'Today', value: today == null ? null : todayTotal, format: short, onTap: paid.isEmpty ? null : () => _show('today')),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: MiniStat(
                                    label: 'Overdue',
                                    value: app.students == null ? null : overdue.length,
                                    format: count,
                                    alert: overdue.isNotEmpty,
                                    onTap: () => _show('overdue'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: MiniStat(label: 'Still to come', value: summary == null ? null : _n(summary!['outstanding']), format: short),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (app.collectsFees && (app.role == 'owner' || app.role == 'admin'))
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: Tile(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          onTap: () async {
                            try {
                              if (await launchUrl(Uri.https('godview.in', '/').replace(fragment: 'upi-statement'), mode: LaunchMode.externalApplication)) return;
                            } on PlatformException {
                              // Offer the same path when the browser is unavailable.
                            }
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Open Fees on godview.in to match a statement.')));
                          },
                          child: const Row(children: [
                            Pic('magnifier', size: 38),
                            SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Match bank statement', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                                SizedBox(height: 2),
                                Text('Opens godview.in', style: TextStyle(fontSize: 13, color: C.text3)),
                              ]),
                            ),
                            Icon(Icons.open_in_new_rounded, size: 20, color: C.text3),
                          ]),
                        ),
                      ),
                    ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: PinnedChips(
                      chips: [
                        for (final v in views.keys)
                          FilterPill(label: (sizes[v] ?? 0) == 0 ? views[v]! : '${views[v]} ${count(sizes[v]!)}', on: view == v, onTap: () => _show(v)),
                      ],
                    ),
                  ),
                  if (app.students == null && view != 'today')
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
                      ),
                    )
                  else if (view == 'today')
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 180),
                      sliver: SliverList.builder(
                        itemCount: paid.length,
                        itemBuilder: (context, i) => _InCard(first: i == 0, last: i == paid.length - 1, child: _todayRow(paid[i])),
                      ),
                    )
                  else if (view == 'classes' && open == null)
                    byClass.isEmpty
                        ? const SliverToBoxAdapter(child: EmptyState(text: 'Nothing is due right now.'))
                        : SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 180),
                            sliver: SliverGrid.builder(
                              gridDelegate: classGrid(),
                              itemCount: byClass.length,
                              itemBuilder: (context, i) {
                                final key = byClass[i];
                                final l = classes[key]!;
                                final late = l.where((s) => s.fees!.status == 'overdue').length;
                                return ClassTile(
                                  title: label(key),
                                  sub: '${rupees(owed(l))} due',
                                  faces: l,
                                  tag: StatusTag(late > 0 ? '$late overdue' : '${l.length} owe', late > 0 ? C.danger : C.warning, late > 0 ? C.dangerSoft : C.warningSoft),
                                  onTap: () => _show('classes', key),
                                );
                              },
                            ),
                          )
                  else ...[
                    if (open != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
                          child: Row(
                            children: [
                              TextButton.icon(
                                onPressed: () => _show('classes'),
                                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                                label: Text(label(open!), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                              ),
                              const Spacer(),
                              Text('${rupees(owed(listed))} due', style: const TextStyle(color: C.text3, fontSize: 12.5)),
                            ],
                          ),
                        ),
                      ),
                    if (listed.isEmpty)
                      SliverToBoxAdapter(child: EmptyState(text: view == 'overdue' ? 'Nothing is overdue.' : 'Nothing is due right now.'))
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(16, open == null ? 6 : 0, 16, 180),
                        sliver: SliverList.builder(
                          key: ValueKey(wave),
                          itemCount: listed.length,
                          itemBuilder: (context, i) => _InCard(
                            first: i == 0,
                            last: i == listed.length - 1,
                            onTap: () => _open(app, listed[i]),
                            child: _dueRow(app, listed[i], showClass: open == null),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      )),
    );
  }

  Widget _todayRow(DbRow p) {
    final student = p['student'] as Map?;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: C.successSoft, borderRadius: BorderRadius.circular(999)),
          child: const Icon(Icons.check_rounded, color: C.success, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${student?['name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
              const SizedBox(height: 2),
              Text('${p['receipt_no']} · ${methodLabel[p['method']] ?? p['method']}', style: const TextStyle(color: C.text3, fontSize: 13)),
            ],
          ),
        ),
        Text(rupees(_n(p['amount'])), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      ],
    );
  }

  Widget _dueRow(AppState app, Student s, {required bool showClass}) {
    final late = s.fees!.status == 'overdue';
    return Row(
      children: [
        Photo(student: s, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
              const SizedBox(height: 2),
              Text(
                showClass ? app.classText(s.klass, s.section) : [if (s.rollNo != null) 'Roll ${s.rollNo}', if (s.fatherName != null) s.fatherName!].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: C.text3, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(rupees(s.fees!.dueNow), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 3),
            StatusTag(late ? 'Overdue' : 'Due', late ? C.danger : C.warning, late ? C.dangerSoft : C.warningSoft),
          ],
        ),
      ],
    );
  }
}

// Short money for the small tiles: ₹7,300, ₹44.5L, ₹2.0Cr.
String short(num n) {
  if (n >= 10000000) return '₹${(n / 10000000).toStringAsFixed(1)}Cr';
  if (n >= 100000) return '₹${(n / 100000).toStringAsFixed(1)}L';
  return rupees(n);
}

// How much of the session's fees are in, as a thin bar on the indigo card.
class _SessionBar extends StatelessWidget {
  const _SessionBar({required this.share, required this.label});
  final double share;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Stack(
          children: [
            Container(height: 6, color: Colors.white.withValues(alpha: 0.22)),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FractionallySizedBox(
                widthFactor: v,
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(colors: [Color(0xBFFFFFFF), Colors.white]),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 7),
      Text(
        label,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: const Color(0xEBFFFFFF)),
      ),
    ],
  );
}

// One row of a long list drawn as a single card: the first row has the
// card's top corners, the last its bottom, with hairlines between.
class _InCard extends StatelessWidget {
  const _InCard({required this.first, required this.last, required this.child, this.onTap});
  final bool first, last;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.vertical(top: Radius.circular(first ? radiusTile : 0), bottom: Radius.circular(last ? radiusTile : 0));
    const edge = BorderSide(color: Color(0xFFECECF1));
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: r),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: edge, right: edge, top: first ? edge : BorderSide.none, bottom: last ? edge : BorderSide.none),
            borderRadius: r,
          ),
          child: Column(
            children: [
              if (!first) const Divider(height: 1, thickness: 1, indent: 66, color: Color(0xFFF0F0F3)),
              Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 11), child: child),
            ],
          ),
        ),
      ),
    );
  }
}
