import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/fee_dues.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/collect_sheet.dart';
import '../widgets/common.dart';
import '../widgets/hero_home.dart';
import '../widgets/receipt.dart';

// One student's fees: what's due, what's coming, earlier years, and the
// payments made. Collect from here.
class StudentFees extends StatefulWidget {
  const StudentFees({super.key, required this.student, required this.app, this.collectNow = false});
  final Student student;
  final AppState app;
  final bool collectNow; // open the collect sheet straight away

  @override
  State<StudentFees> createState() => _StudentFeesState();
}

class _StudentFeesState extends State<StudentFees> {
  List<Due>? dues;
  List<Payment> payments = [];
  String error = '';
  int _request = 0;
  bool refreshing = false;
  bool changed = false; // a payment was made: refresh the app's totals

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.collectNow && mounted && dues != null) _collect();
    });
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => refreshing = true);
    try {
      final (d, p) = await studentLedger(widget.app.school.id, widget.student.id);
      if (mounted && request == _request) {
        setState(() {
          dues = d;
          payments = p;
          error = '';
        });
      }
    } catch (_) {
      if (mounted && request == _request) setState(() => error = 'Couldn’t refresh fees. Check your connection and retry.');
    } finally {
      if (mounted && request == _request) setState(() => refreshing = false);
    }
  }

  Future<void> _collect() async {
    final receipt = await showCollectSheet(context, student: widget.student, dues: dues ?? [], sessionId: widget.app.session!.id);
    if (!mounted) return;
    if (receipt == null) {
      await _load();
      return;
    }
    changed = true;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment recorded. Receipt ${receipt.join(' and ')}.')));
    await _load();
    if (!mounted || error.isNotEmpty) return;
    for (final number in receipt) {
      final payment = payments.where((p) => p.receiptNo == number).firstOrNull;
      if (payment != null && mounted) await _receipt(payment);
    }
  }

  Future<void> _receipt(Payment p) async {
    final s = widget.student, app = widget.app;
    final cancelled = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReceiptScreen(
          school: app.school.raw,
          studentName: s.name,
          admissionNo: s.admissionNo,
          classText: app.classText(s.klass, s.section),
          payment: p,
          dues: dues ?? const [],
          canCancel: app.collectsFees,
        ),
      ),
    );
    if (cancelled == true && mounted) {
      changed = true;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final app = widget.app;
    final today = localDay();
    final sid = app.session?.id ?? '';
    final list = dues ?? const <Due>[];
    final earlier = list.where((d) => d.isEarlier(sid) && d.open).toList();
    final year = list.where((d) => !d.isEarlier(sid)).toList();
    final dueNow = year.where((d) => d.open && d.isNow(today)).fold<num>(0, (t, d) => t + d.balance) + earlier.fold<num>(0, (t, d) => t + d.balance);
    final billed = year.fold<num>(0, (t, d) => t + d.amount - d.concession);
    final paid = year.fold<num>(0, (t, d) => t + d.paid);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && changed) app.load();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(s.name)),
        body: dues == null || error.isNotEmpty
            ? (error.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: ErrorNote(error, onRetry: _load),
                    )
                  : const Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    IndigoCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BigStat(label: 'Due now', value: dueNow, format: rupees, sub: dueNow > 0 ? '' : 'All clear'),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: MiniStat(label: 'Paid', value: paid, format: rupees),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: MiniStat(label: 'This session', value: billed, format: rupees),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: MiniStat(label: 'Still to pay', value: billed - paid, format: rupees),
                              ),
                            ],
                          ),
                          if (billed > 0) ...[
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: (paid / billed).clamp(0, 1).toDouble(),
                                minHeight: 6,
                                backgroundColor: const Color(0x33FFFFFF),
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${(paid * 100 / billed).round()}% of this session paid',
                              style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (earlier.isNotEmpty) ...[const SectionLabel('From earlier'), _DueList(dues: earlier, today: today)],
                    if (year.isNotEmpty) ...[SectionLabel('This session (${app.session?.name ?? ''})'), _DueList(dues: year, today: today)],
                    if (payments.isNotEmpty) ...[
                      const SectionLabel('Payments'),
                      Tile(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Column(
                          children: [
                            for (var i = 0; i < payments.length; i++) ...[if (i > 0) const Divider(), _PaymentRow(p: payments[i], onTap: () => _receipt(payments[i]))],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
        bottomNavigationBar: app.collectsFees && dues != null && app.session != null
            ? SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: refreshing || error.isNotEmpty ? null : _collect,
                  icon: const Icon(Icons.currency_rupee_rounded, size: 20),
                  label: const Text('Collect fee'),
                ),
              )
            : null,
      ),
    );
  }
}

class _DueList extends StatelessWidget {
  const _DueList({required this.dues, required this.today});
  final List<Due> dues;
  final String today;

  @override
  Widget build(BuildContext context) {
    final named = {for (final d in dues) d.headName}.length > 1;
    return Tile(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < dues.length; i++) ...[if (i > 0) const Divider(), _dueRow(dues[i], named)],
        ],
      ),
    );
  }

  Widget _dueRow(Due d, bool named) {
    final (text, color, soft) = !d.open
        ? ('Paid', C.success, C.successSoft)
        : d.isNow(today)
        ? (d.paid > 0 ? 'Part paid' : 'Due', C.warning, C.warningSoft)
        : ('Later', C.text3, C.surface2);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(named ? '${shortHead(d.headName)} · ${d.label}' : d.label, style: const TextStyle(fontWeight: FontWeight.w500)),
                if (d.dueDate != null && d.open) Text('Due ${longDate(d.dueDate)}', style: const TextStyle(color: C.text3, fontSize: 12)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 78,
            child: Text(
              rupees(d.open ? d.balance : d.amount - d.concession),
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.p, this.onTap});
  final Payment p;
  final VoidCallback? onTap; // opens the receipt

  @override
  Widget build(BuildContext context) {
    final cancelled = p.status == 'cancelled';
    final sub = [longDate(p.paidOn), methodLabel[p.method] ?? p.method, if (p.collectedBy != null) p.collectedBy!].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (cancelled && p.raw['cancel_reason'] != null)
                    Text('${p.raw['cancel_reason']} · ${p.raw['cancelled_by'] ?? ''}', style: const TextStyle(color: C.danger, fontSize: 12)),
                  Text(p.receiptNo, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(sub, style: const TextStyle(color: C.text3, fontSize: 12)),
                ],
              ),
            ),
            if (cancelled)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Cancelled',
                  style: TextStyle(color: C.danger, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            Text(
              rupees(p.amount),
              style: TextStyle(fontWeight: FontWeight.w700, color: cancelled ? C.text3 : C.text, decoration: cancelled ? TextDecoration.lineThrough : null),
            ),
            const Icon(Icons.chevron_right_rounded, color: C.text3, size: 20),
          ],
        ),
      ),
    );
  }
}
