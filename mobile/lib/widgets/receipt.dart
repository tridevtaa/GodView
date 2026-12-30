import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/fee_dues.dart';
import '../data/format.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme.dart';

// A fee receipt, as the web prints it: the school, receipt number and
// date, the student, what the money went towards, and the amount in words.
// Share sends it as a picture (WhatsApp, email…).
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({
    super.key,
    required this.school,
    required this.studentName,
    this.admissionNo,
    required this.classText,
    required this.payment,
    required this.dues,
    this.canCancel = false,
  });
  final bool canCancel;
  final DbRow school;
  final String studentName;
  final String? admissionNo;
  final String classText;
  final Payment payment;
  final List<Due> dues;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  final _paper = GlobalKey();
  bool busy = false;

  Future<void> _cancel() async {
    final p = widget.payment;
    String reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text('Cancel receipt ${p.receiptNo}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('This reverses ${rupees(p.amount)} for ${widget.studentName}. For a correction, record the replacement separately.'),
              TextField(
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Reason for cancellation'),
                onChanged: (text) => update(() => reason = text.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep receipt')),
            TextButton(onPressed: reason.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('Cancel receipt')),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => busy = true);
    try {
      await db.rpc('cancel_payment', params: {'payment': p.id, 'p_reason': reason, 'p_device': deviceInfo()});
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cancellation not confirmed. Check the refreshed payment history.')));
      Navigator.pop(context, true);
    }
  }

  Future<void> _share() async {
    setState(() => busy = true);
    try {
      final boundary = _paper.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('${(await getTemporaryDirectory()).path}/receipt-${widget.payment.receiptNo.replaceAll(RegExp(r'[^\w-]'), '')}.png');
      await file.writeAsBytes(png!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          sharePositionOrigin: boundary.localToGlobal(Offset.zero) & boundary.size,
          subject: 'Fee receipt ${widget.payment.receiptNo}',
        ),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t share the receipt.')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    final s = widget.school;
    final byId = {for (final d in widget.dues) d.id: d};
    final lines = [for (final a in (p.raw['allocations'] as List? ?? const [])) a as Map];
    final allocated = lines.fold<num>(0, (t, a) => t + ((a['amount'] as num?) ?? 0));
    final credit = p.amount - allocated;
    // Part paid: say what is left, as of today (shared later, it shows the balance then).
    final left = leftOnReceipt(p, widget.dues);
    String? leftText(Due? d) => left > 0.009 && d != null && d.balance > 0.009 ? 'Fee ${rupees(d.amount - d.concession)} · ${rupees(d.balance)} left' : null;
    final address = [s['address'], s['city'], s['state'], s['pincode']].where((x) => x != null && '$x'.trim().isNotEmpty).join(', ');
    final contact = [s['phone'], s['email']].where((x) => x != null && '$x'.trim().isNotEmpty).join(' · ');
    const label = TextStyle(color: C.text3, fontSize: 12);
    const value = TextStyle(fontWeight: FontWeight.w600, fontSize: 14);
    Widget fact(String l, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l, style: label),
          Text(v.isEmpty ? '–' : v, style: value),
        ],
      ),
    );
    Widget line(String l, num amount, {bool bold = false, String? sub}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
                if (sub != null) Text(sub, style: label),
              ],
            ),
          ),
          Text(rupees(amount), style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w600)),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fee receipt'),
        actions: [
          if (widget.canCancel && p.status == 'success') IconButton(tooltip: 'Cancel receipt', onPressed: busy ? null : _cancel, icon: const Icon(Icons.undo_rounded)),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(onPressed: busy ? null : _share, icon: const Icon(Icons.ios_share_rounded, size: 19), label: const Text('Save or share')),
          ),
        ],
      ),
      body: PopScope(
        canPop: !busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.canCancel && p.status == 'cancelled') Text('Cancelled by ${p.raw['cancelled_by'] ?? 'staff'} · ${p.raw['cancel_reason'] ?? ''}'),
            RepaintBoundary(
              key: _paper,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: C.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${s['name'] ?? ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    if (address.isNotEmpty) Text(address, textAlign: TextAlign.center, style: label),
                    if (contact.isNotEmpty) Text(contact, textAlign: TextAlign.center, style: label),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            left > 0.009 ? 'FEE RECEIPT · PART PAYMENT' : 'FEE RECEIPT',
                            style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.2, fontSize: 13, color: C.brand),
                          ),
                        ),
                        if (p.status == 'cancelled')
                          const Text(
                            'CANCELLED',
                            style: TextStyle(fontWeight: FontWeight.w700, color: C.danger, fontSize: 13),
                          ),
                      ],
                    ),
                    const Divider(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [fact('Receipt no.', p.receiptNo), fact('Student', widget.studentName), fact('Class', widget.classText)],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              fact('Date', longDate(p.paidOn)),
                              fact('Admission no.', widget.admissionNo ?? ''),
                              fact('Paid by', '${methodLabel[p.method] ?? p.method}${p.reference == null ? '' : ' (${p.reference})'}'),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 12),
                    for (final a in lines)
                      line(
                        byId[a['invoice_id']] == null ? 'Fee' : [byId[a['invoice_id']]!.headName, byId[a['invoice_id']]!.label].where((x) => x.isNotEmpty).join(' · '),
                        (a['amount'] as num?) ?? 0,
                        sub: leftText(byId[a['invoice_id']]),
                      ),
                    if (credit > 0.009) line('Advance (kept as credit)', credit),
                    const Divider(height: 12),
                    line('Total received', p.amount, bold: true),
                    if (left > 0.009) line('Still due on ${longDate(localDay())}', left, bold: true),
                    const SizedBox(height: 4),
                    Text(
                      amountInWords(p.amount),
                      style: const TextStyle(fontStyle: FontStyle.italic, color: C.text2, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: Text('Received by ${p.collectedBy ?? 'school office'}', style: label)),
                        const Text('Generated by Godview', style: label),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
