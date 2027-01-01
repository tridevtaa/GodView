import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import 'common.dart';
import '../parent/parent_home.dart' show shortDay;

// UPI payments parents say they made to the school's UPI ID
// (supabase/migrations/20261227000000_upi_pay.sql): find the UTR in the
// bank, then Confirm (records the payment and its receipt) or Not received.
// Top of Fees, for those who can collect fees.

// Swappable for previews.
Future<List<DbRow>> Function(String schoolId) loadPendingUpi = (schoolId) async => List<DbRow>.from(
  await db.from('upi_claims').select('id, student_id, amount, utr, paid_on, created_at, student:students(name, admission_no)').eq('school_id', schoolId).eq('status', 'pending').order('created_at'),
);

Future<void> Function(String id, String by) confirmUpi = (id, first) async {
  final by = 'UPI, confirmed by ${first.isEmpty ? 'the office' : first}';
  await db.rpc('confirm_upi_claim', params: {'p_claim': id, 'p_collected_by': by.length > 80 ? by.substring(0, 80) : by, 'p_device': deviceInfo()});
};
Future<void> Function(String id, String reason) rejectUpi = (id, reason) async => await db.rpc('reject_upi_claim', params: {'p_claim': id, 'p_reason': reason});

class UpiClaims extends StatefulWidget {
  const UpiClaims({super.key, required this.app, this.onChanged});
  final AppState app;
  final VoidCallback? onChanged;

  @override
  State<UpiClaims> createState() => _UpiClaimsState();
}

class _UpiClaimsState extends State<UpiClaims> {
  List<DbRow> claims = const [];
  String? busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await loadPendingUpi(widget.app.school.id);
      if (mounted) setState(() => claims = got);
    } catch (_) {}
  }

  Future<void> _act(DbRow c, Future<void> Function() fn) async {
    setState(() => busy = '${c['id']}');
    try {
      await fn();
      widget.onChanged?.call();
    } catch (e) {
      final m = e is PostgrestException ? e.message : '';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m == 'already-decided'
              ? 'Someone else already dealt with this one.'
              : m == 'not allowed'
                  ? 'You can’t collect fees. The owner can change this in App access.'
                  : 'Couldn’t save that. Check your internet and try again.'),
        ));
      }
    }
    await _load();
    if (mounted) setState(() => busy = null);
  }

  Future<void> _confirm(DbRow c) => _act(c, () => confirmUpi('${c['id']}', widget.app.displayName.split(' ').first));

  Future<void> _reject(DbRow c) async {
    final why = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: const Text('Not received'),
        content: TextField(controller: why, autofocus: true, maxLength: 200, decoration: const InputDecoration(hintText: 'Why, e.g. Not in the bank')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(ctx, why.text.trim()), child: const Text('Turn down')),
        ],
      ),
    );
    if (reason == null || reason.isEmpty) return;
    await _act(c, () => rejectUpi('${c['id']}', reason));
  }

  @override
  Widget build(BuildContext context) {
    if (claims.isEmpty) return const SizedBox.shrink();
    final byId = {for (final s in widget.app.students ?? const <Student>[]) s.id: s};
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Text('UPI payments to confirm', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(99)),
                child: Text('${claims.length}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 2),
            const Text('Find each UTR in the school’s bank account first.', style: TextStyle(color: C.text3, fontSize: 13)),
            for (final c in claims) ...[
              const Divider(height: 22),
              _row(c, byId['${c['student_id']}']),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(DbRow c, Student? s) {
    final student = c['student'] as Map?;
    final mine = busy == '${c['id']}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${student?['name'] ?? s?.name ?? 'A student'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                Text(
                  [if (s != null) widget.app.classText(s.klass, s.section), 'UTR ${c['utr']}', 'paid ${shortDay('${c['paid_on']}')}'].join(' · '),
                  style: const TextStyle(color: C.text3, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Text(rupees((c['amount'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: mine ? null : () => _reject(c), child: const Text('Not received'))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(onPressed: mine ? null : () => _confirm(c), child: Text(mine ? 'Saving…' : 'Confirm'))),
        ]),
      ],
    );
  }
}
