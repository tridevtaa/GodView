import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../screens/messages.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/home_extras.dart';
import '../widgets/receipt.dart';
import 'parent_api.dart';
import 'parent_home.dart';
import 'parent_more.dart';
import 'parent_state.dart';
import 'upi_pay.dart';

// The parent's Fees, Homework and Messages tabs, for the child open on Home.

class _New extends StatelessWidget {
  const _New();

  @override
  Widget build(BuildContext context) => const Pill('New', color: C.danger, soft: C.dangerSoft);
}

// ------------------------------------------------------------------ fees ---

class ParentFees extends StatelessWidget {
  const ParentFees({super.key});

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: childTitle(st, 'Fees'),
        actions: [
          if ((st.children?.length ?? 0) > 1)
            TextButton.icon(
              icon: const Icon(Icons.people_outline),
              label: const Text('Family'),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                builder: (ctx) => _FamilyFees(st: st),
              ),
            ),
        ],
      ),
      body: _FeesBody(key: ValueKey(st.childId), child: st.child!),
    );
  }
}

class _FamilyFees extends StatefulWidget {
  const _FamilyFees({required this.st});
  final ParentState st;
  @override
  State<_FamilyFees> createState() => _FamilyFeesState();
}

class _FamilyFeesState extends State<_FamilyFees> {
  late final kids = List<Child>.of(widget.st.children!);
  late Future<List<num?>> totals = load();
  Future<List<num?>> load() => Future.wait(
    kids.map((child) async {
      try {
        final ledger = await studentLedger(child.schoolId, child.id);
        return FeeView(ledger.$1, localDay()).dueTotal;
      } catch (_) {
        return null;
      }
    }),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<List<num?>>(
    future: totals,
    builder: (ctx, snapshot) {
      final values = snapshot.data;
      if (values == null || snapshot.connectionState != ConnectionState.done) return const SizedBox(height: 170, child: Center(child: CircularProgressIndicator()));
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Family fees', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20)),
            if (values.contains(null))
              ErrorNote('Some balances are unavailable.', onRetry: () => setState(() => totals = load()))
            else
              Text('Due now · ${rupees(values.whereType<num>().fold<num>(0, (a, b) => a + b))}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const Text('Choose a child to view or pay their fees separately.'),
            for (final (i, k) in kids.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(k.name),
                subtitle: Text(k.schoolName),
                trailing: Text(values[i] == null ? 'Unavailable' : rupees(values[i]!)),
                onTap: () {
                  Navigator.pop(context);
                  widget.st.pick(k.id);
                },
              ),
          ],
        ),
      );
    },
  );
}

class _FeesBody extends StatefulWidget {
  const _FeesBody({super.key, required this.child});
  final Child child;

  @override
  State<_FeesBody> createState() => _FeesBodyState();
}

class _FeesBodyState extends State<_FeesBody> {
  List<Due>? dues;
  List<Payment> payments = [];
  int revision = 0;
  String? error;
  bool all = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final current = ++revision;
    try {
      final (d, p) = await studentLedger(widget.child.schoolId, widget.child.id);
      if (current != revision) return;
      if (mounted) {
        setState(() {
          dues = d;
          payments = p;
          error = null;
        });
      }
    } catch (_) {
      if (mounted && current == revision) setState(() => error = 'Couldn’t load fees. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    if (dues == null) {
      return error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: _load),
            )
          : const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    final today = localDay();
    final f = FeeView(dues!, today);
    final now = f.dueNow, upi = widget.child.school['upi_id'] != null;
    final later = all ? f.upcoming : f.upcoming.take(3).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        children: [
          if (error != null) ErrorNote('Couldn’t refresh balances. Check before paying.', onRetry: _load),
          if (error == null && upi)
            UpiPayCard(child: widget.child, due: f.dueTotal, revision: revision, onSent: _load, hero: (action) => _FeesHero(f: f, dues: dues!, upi: true, action: action))
          else
            _FeesHero(f: f, dues: dues!, upi: upi),
          if (now.isNotEmpty) ...[const SectionLabel('To pay now'), _Dues(dues: now, today: today, isNew: (d) => st.isNew('fees', d.raw['created_at']))],
          if (f.upcoming.isNotEmpty) ...[
            const SectionLabel('Coming up'),
            _Dues(dues: later, today: today, isNew: (d) => st.isNew('fees', d.raw['created_at'])),
            if (f.upcoming.length > 3)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => setState(() => all = !all), child: Text(all ? 'Show fewer' : 'Show all ${f.upcoming.length}')),
              ),
          ],
          if (payments.isNotEmpty) ...[
            const SectionLabel('Paid'),
            Tile(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < payments.length; i++) ...[
                    if (i > 0) const Divider(),
                    InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ReceiptScreen(
                            school: widget.child.school,
                            studentName: widget.child.name,
                            admissionNo: widget.child.student.admissionNo,
                            classText: st.classText(widget.child),
                            payment: payments[i],
                            dues: dues!,
                          ),
                        ),
                      ),
                      child: _paid(payments[i], st.isNew('fees', payments[i].raw['created_at'])),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _paid(Payment p, bool fresh) {
    final cancelled = p.status == 'cancelled';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(color: C.successSoft, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, size: 17, color: C.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      rupees(p.amount),
                      style: TextStyle(fontWeight: FontWeight.w700, color: cancelled ? C.text3 : C.text, decoration: cancelled ? TextDecoration.lineThrough : null),
                    ),
                    if (fresh) ...[const SizedBox(width: 8), const _New()],
                  ],
                ),
                Text(
                  [longDate(p.paidOn), methodLabel[p.method] ?? p.method, p.receiptNo, if (cancelled) 'Cancelled'].where((x) => x.isNotEmpty).join(' · '),
                  style: const TextStyle(color: C.text3, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Text(
            'Receipt',
            style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
        ],
      ),
    );
  }
}

class _Dues extends StatelessWidget {
  const _Dues({required this.dues, required this.today, required this.isNew});
  final List<Due> dues;
  final String today;
  final bool Function(Due) isNew;

  @override
  Widget build(BuildContext context) => Tile(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Column(
      children: [
        for (var i = 0; i < dues.length; i++) ...[if (i > 0) const Divider(), _row(dues[i])],
      ],
    ),
  );

  Widget _row(Due d) {
    final overdue = d.dueDate != null && d.dueDate!.compareTo(today) < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          d.dueDate == null
              ? Container(
                  width: 46,
                  height: 50,
                  decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.currency_rupee_rounded, color: C.text3),
                )
              : DateBlock(d.dueDate!, color: overdue ? C.danger : (d.dueDate!.compareTo(today) <= 0 ? C.warning : C.brand)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        [d.headName, d.label].where((x) => x.isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                    ),
                    if (isNew(d)) ...[const SizedBox(width: 8), const _New()],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [overdue ? 'Overdue' : (d.dueDate == null ? 'Due now' : 'Due ${longDate(d.dueDate)}'), if (d.paid > 0) '${rupees(d.paid)} paid'].join(' · '),
                  style: TextStyle(color: overdue ? C.danger : C.text3, fontSize: 12.5, fontWeight: overdue ? FontWeight.w600 : FontWeight.w400),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(rupees(d.balance), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ],
      ),
    );
  }
}

// The top of Fees: what's due now on the coloured card, how much of the
// year is paid, and what's next.
class _FeesHero extends StatelessWidget {
  const _FeesHero({required this.f, required this.dues, this.upi = false, this.action});
  final FeeView f;
  final List<Due> dues;
  final bool upi; // the school takes UPI (see UpiPayCard)
  final Widget? action; // its Pay by UPI buttons

  @override
  Widget build(BuildContext context) {
    final billed = dues.fold<num>(0, (t, d) => t + d.amount - d.concession);
    final paid = dues.fold<num>(0, (t, d) => t + d.paid);
    final next = f.next;
    return IndigoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BigStat(
            label: f.dueNow.isEmpty ? (f.open.isEmpty ? 'All paid' : 'Nothing due now') : (f.overdue ? 'Overdue' : 'Due now'),
            value: f.dueTotal,
            format: rupees,
            sub: f.dueNow.isEmpty || upi ? '' : 'Pay at the school office',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: MiniStat(label: 'Paid', value: paid, format: rupees),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MiniStat(label: 'Still to pay', value: f.open.fold<num>(0, (t, d) => t + d.balance), format: rupees),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MiniStat(label: 'Next due', value: next?.balance ?? 0, format: (v) => next == null ? 'None' : shortDay(next.dueDate)),
              ),
            ],
          ),
          if (billed > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: (paid / billed).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: const Color(0x33FFFFFF), color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(
              '${(paid * 100 / billed).round()}% of this year’s fees paid',
              style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ],
          ?action,
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- homework ---

// Homework, and the syllabus beside it (as on the web).
class ParentHomework extends StatefulWidget {
  const ParentHomework({super.key});

  @override
  State<ParentHomework> createState() => _ParentHomeworkState();
}

class _ParentHomeworkState extends State<ParentHomework> {
  String view = 'homework';

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: childTitle(st, view == 'homework' ? 'Homework' : 'Syllabus'),
        bottom: switchBar(const [('homework', 'Homework'), ('syllabus', 'Syllabus')], view, (v) => setState(() => view = v)),
      ),
      body: view == 'homework' ? _HomeworkBody(key: ValueKey(st.childId), child: st.child!) : SyllabusList(key: ValueKey(st.childId), child: st.child!),
    );
  }
}

class _HomeworkBody extends StatefulWidget {
  const _HomeworkBody({super.key, required this.child});
  final Child child;

  @override
  State<_HomeworkBody> createState() => _HomeworkBodyState();
}

class _HomeworkBodyState extends State<_HomeworkBody> {
  List<DbRow>? items;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await childHomework(widget.child.id);
      if (mounted) {
        setState(() {
          items = got;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load homework. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final list = items;
    if (list == null) {
      return error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: _load),
            )
          : const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    final today = localDay();
    final tomorrow = localDay(DateTime.now().add(const Duration(days: 1)));
    return RefreshIndicator(
      onRefresh: _load,
      child: list.isEmpty
          ? ListView(children: const [EmptyNote('No homework yet. Homework from the teachers shows up here as soon as it’s given.')])
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final h = list[i];
                final due = h['due_date'] as String?;
                final (dueText, dueColor) = due == null
                    ? (null, C.text3)
                    : due.compareTo(today) < 0
                    ? ('Was due ${shortDay(due)}', C.text3)
                    : due == today
                    ? ('Due today', C.danger)
                    : due == tomorrow
                    ? ('Due tomorrow', C.warning)
                    : ('Due ${shortDay(due, 'EEE, d MMM')}', C.text2);
                return Tile(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      due == null
                          ? Container(
                              width: 46,
                              height: 50,
                              decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.menu_book_rounded, color: C.text3, size: 22),
                            )
                          : DateBlock(due, color: due.compareTo(today) < 0 ? C.text3 : (due == today ? C.danger : (due == tomorrow ? C.warning : C.brand))),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${h['subject'] ?? ''}'.trim().isEmpty ? 'Homework' : '${h['subject']}',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                                ),
                                if (st.isNew('homework', h['created_at'])) const _New(),
                                if (h['just_some'] == true) Pill('Just for ${widget.child.first}', color: C.brand, soft: C.brandSoft),
                              ],
                            ),
                            if (dueText != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                dueText,
                                style: TextStyle(color: dueColor, fontWeight: FontWeight.w600, fontSize: 12.5),
                              ),
                            ],
                            const SizedBox(height: 8),
                            SelectableText('${h['body'] ?? ''}', style: const TextStyle(fontSize: 14.5, height: 1.45)),
                            const SizedBox(height: 8),
                            Text(
                              ['Given ${shortDay('${h['created_at']}'.split('T').first)}', if (h['author_name'] != null) 'by ${h['author_name']}'].join(' '),
                              style: const TextStyle(color: C.text3, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

// -------------------------------------------------------------- messages ---

// The child's conversation with the school (teachers and the office), with
// Leave and Certificate buttons that send a request card into it.
class ParentMessages extends StatefulWidget {
  const ParentMessages({super.key});

  @override
  State<ParentMessages> createState() => _ParentMessagesState();
}

class _ParentMessagesState extends State<ParentMessages> {
  int tick = 0;

  Future<void> _ask(ParentState st, String kind) async {
    final sent = await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (_) => _RequestSheet(child: st.child!, kind: kind),
    );
    if (sent == true && mounted) setState(() => tick++);
  }

  @override
  Widget build(BuildContext context) {
    final st = ParentScope.of(context);
    final child = st.child!;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Photo(student: child.student, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(child.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const Text(
                    'Teachers and school office',
                    style: TextStyle(fontSize: 12.5, color: C.text3, fontWeight: FontWeight.w400),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      // Clear of the tab bar.
      body: Padding(
        padding: const EdgeInsets.only(bottom: 78),
        child: ChatThread(
          key: ValueKey(child.id),
          studentId: child.id,
          me: st.me,
          parent: true,
          refresh: tick,
          emptyText: 'No messages yet. Write to the school below, or ask for leave or a certificate.',
          onRead: () => st.enter('inbox'),
          tools: Row(
            children: [
              ActionChip(avatar: const Icon(Icons.event_busy_outlined, size: 17), label: const Text('Leave'), onPressed: () => _ask(st, 'leave')),
              const SizedBox(width: 8),
              ActionChip(avatar: const Icon(Icons.description_outlined, size: 17), label: const Text('Certificate'), onPressed: () => _ask(st, 'certificate')),
            ],
          ),
        ),
      ),
    );
  }
}

const certificates = ['Bonafide certificate', 'Character certificate', 'Transfer certificate', 'Fee certificate', 'Other'];

// Leave (dates and a reason) or a certificate (which one, and details).
class _RequestSheet extends StatefulWidget {
  const _RequestSheet({required this.child, required this.kind});
  final Child child;
  final String kind;

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  late DateTime from = DateTime.now(), to = DateTime.now();
  String type = certificates.first;
  final body = TextEditingController();
  bool busy = false;
  String? error;

  bool get leave => widget.kind == 'leave';

  @override
  void dispose() {
    body.dispose();
    super.dispose();
  }

  Future<void> _pick(bool first) async {
    final now = DateTime.now();
    final got = await showDatePicker(
      context: context,
      initialDate: first ? from : to,
      firstDate: first ? DateTime(now.year, now.month - 1) : from,
      lastDate: DateTime(now.year + 1, now.month),
    );
    if (got == null) return;
    setState(() {
      if (first) {
        from = got;
        if (to.isBefore(from)) to = from;
      } else {
        to = got;
      }
    });
  }

  Future<void> _send() async {
    setState(() {
      busy = true;
      error = null;
    });
    final first = widget.child.first;
    try {
      await createRequest(
        widget.child.id,
        kind: widget.kind,
        subject: leave ? 'Leave for $first' : '$type for $first',
        body: body.text,
        leaveFrom: leave ? localDay(from) : null,
        leaveTo: leave ? localDay(to) : null,
        certificateType: leave ? null : type,
      );
      HapticFeedback.lightImpact();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t send the request. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget date(String label, DateTime d, bool first) => Expanded(
      child: OutlinedButton(
        onPressed: () => _pick(first),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusField)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: C.text3, fontWeight: FontWeight.w500),
            ),
            Text(shortDay(localDay(d), 'EEE, d MMM'), style: const TextStyle(fontSize: 15)),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(leave ? 'Leave for ${widget.child.first}' : 'Certificate for ${widget.child.first}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (leave)
              Row(children: [date('From', from, true), const SizedBox(width: 10), date('To', to, false)])
            else
              Wrap(
                runSpacing: 8,
                children: [for (final c in certificates) PickChip(label: c, on: type == c, onTap: () => setState(() => type = c))],
              ),
            const SizedBox(height: 14),
            TextField(
              controller: body,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: leave ? 'Reason' : 'Details (optional)',
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radiusField),
                  borderSide: const BorderSide(color: C.border),
                ),
              ),
            ),
            if (error != null) ...[const SizedBox(height: 10), ErrorNote(error!)],
            const SizedBox(height: 14),
            FilledButton(onPressed: busy ? null : _send, child: Text(busy ? 'Sending…' : 'Send to the school')),
          ],
        ),
      ),
    );
  }
}
