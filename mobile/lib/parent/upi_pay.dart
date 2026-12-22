import 'dart:math';

import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'parent_api.dart';
import 'parent_home.dart' show shortDay;

// Paying fees to the school's own UPI ID: the parent's UPI app opens with
// the school, the amount and a note filled in; then they give the 12-digit
// UTR, and the school confirms it against its bank (see
// supabase/migrations/20261227000000_upi_pay.sql). No gateway, no fee.

// This reference identifies an app launch. The bank's UTR is collected separately.
String upiReference() {
  final random = Random.secure();
  return 'GV${List.generate(10, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
}

// Whether to offer app buttons and our QR code, or just the UPI ID to copy.
// They need the school's merchant code, and Punjab & Sind Bank (@psbpay)
// refused every link we tried, even its own QR's details (Dec 2026).
bool takesLinks(DbRow school) =>
    RegExp(r'^[0-9]{4}$').hasMatch('${school['upi_mcc'] ?? ''}') &&
    school['upi_mcc'] != '0000' &&
    !'${school['upi_id'] ?? ''}'.trim().toLowerCase().endsWith('@psbpay');

String upiLink({required String upiId, required String name, required num amount, String? merchantCode, String? reference}) {
  final payee = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  final code = merchantCode?.trim() ?? '';
  final params = {
    'pa': upiId.trim(),
    'pn': payee.isEmpty ? 'School' : String.fromCharCodes(payee.runes.take(50)),
    if (RegExp(r'^[0-9]{4}$').hasMatch(code) && code != '0000') 'mc': code,
    'tr': reference ?? upiReference(),
    'tn': 'School fees',
    'am': amount.toStringAsFixed(2),
    'cu': 'INR',
  };
  return 'upi://pay?${params.entries.map((p) => '${p.key}=${Uri.encodeComponent(p.value)}').join('&')}';
}

const _upiChannel = MethodChannel('in.godview.app/upi');
const _iosApps = {'Google Pay': 'gpay://upi/pay', 'PhonePe': 'phonepe://pay', 'Paytm': 'paytmmp://upi/pay', 'Navi': 'navi://upi/pay'};

Future<Map<String, String>> _installedApps() async {
  final apps = <String, String>{};
  for (final app in _iosApps.entries) {
    if (await canLaunchUrl(Uri.parse(app.value)).catchError((_) => false)) apps[app.key] = app.value;
  }
  return apps;
}

// Swappable for previews.
Future<List<DbRow>> Function(String studentId) loadUpiClaims = (studentId) async => List<DbRow>.from(
  await db.from('upi_claims').select('id, amount, utr, paid_on, status, reason, created_at').eq('student_id', studentId).order('created_at', ascending: false).limit(10),
);

Future<void> claimUpiPayment(String studentId, num amount, String utr, String paidOn) =>
    db.rpc('claim_upi_payment', params: {'p_student': studentId, 'p_amount': amount, 'p_utr': utr, 'p_paid_on': paidOn});

// On Fees, under the coloured card: payments the school is checking, and
// the Pay by UPI button while something is due.
class UpiPayCard extends StatefulWidget {
  const UpiPayCard({super.key, required this.child, required this.due, this.onSent});
  final Child child;
  final num due;
  final VoidCallback? onSent;

  @override
  State<UpiPayCard> createState() => _UpiPayCardState();
}

class _UpiPayCardState extends State<UpiPayCard> {
  List<DbRow> claims = const [];
  bool checking = true, failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await loadUpiClaims(widget.child.id);
      if (mounted) {
        setState(() {
          claims = got;
          failed = false;
          checking = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          failed = true;
          checking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (checking) return const LinearProgressIndicator();
    if (failed) return ErrorNote('Couldn’t check pending UPI payments.', onRetry: _load);
    final pending = claims.where((c) => c['status'] == 'pending').fold<num>(0, (n, c) => n + (num.tryParse('${c['amount']}') ?? 0));
    final remaining = widget.due - pending;
    final recent = claims.where((c) {
      final made = DateTime.tryParse('${c['created_at']}');
      return c['status'] == 'pending' || (made != null && DateTime.now().difference(made).inDays < 14);
    }).toList();
    if (widget.due <= 0 && recent.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final c in recent) _status(c),
            if (recent.isNotEmpty && widget.due > 0) const SizedBox(height: 10),
            if (pending > 0) ...[
              Text('${rupees(pending)} awaiting school verification', style: const TextStyle(fontWeight: FontWeight.bold)),
              const Text('Do not pay this amount again. The receipt appears after confirmation.'),
              TextButton.icon(onPressed: widget.onSent ?? _load, icon: const Icon(Icons.refresh), label: const Text('Refresh payment status')),
            ],
            if (remaining > 0)
              FilledButton.icon(
                onPressed: () async {
                  final sent = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    useRootNavigator: true,
                    builder: (_) => _PaySheet(child: widget.child, due: remaining),
                  );
                  if (sent == true) {
                    if (!mounted) return;
                    setState(() => checking = true);
                    _load();
                    widget.onSent?.call();
                  }
                },
                icon: const Icon(Icons.qr_code_rounded, size: 19),
                label: Text('Pay ${rupees(remaining)} by UPI'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _status(DbRow c) {
    final status = c['status'] as String? ?? 'pending';
    final (icon, color, text) = switch (status) {
      'confirmed' => (Icons.check_circle_rounded, C.success, 'received, receipt below'),
      'rejected' => (Icons.cancel_rounded, C.danger, 'not confirmed. ${c['reason'] ?? ''}'),
      _ => (Icons.schedule_rounded, C.warning, 'the school is checking it'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: rupees((c['amount'] as num?) ?? 0),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: ' by UPI, ${shortDay('${c['paid_on']}')}: $text'),
                ],
              ),
              style: const TextStyle(fontSize: 13.5, color: C.text2),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.child, required this.due});
  final Child child;
  final num due;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final amount = TextEditingController(text: widget.due.toStringAsFixed(widget.due % 1 == 0 ? 0 : 2));
  final utr = TextEditingController();
  bool paid = false;
  bool opening = false;
  bool opened = false;
  bool get android => defaultTargetPlatform == TargetPlatform.android;
  late final apps = _installedApps();

  @override
  void dispose() {
    amount.dispose();
    utr.dispose();
    super.dispose();
  }

  bool busy = false;
  String? error;
  late String paidOn = localDay();

  num get n => num.tryParse(amount.text) ?? 0;
  DbRow get school => widget.child.school;

  String qrReference = upiReference();
  bool noApp = false;
  bool qrVisible = false;
  bool copied = false;
  String get address => '${school['upi_id'] ?? ''}'.trim();
  String paymentLink([String? reference]) =>
      upiLink(upiId: address, name: '${school['upi_name'] ?? school['name'] ?? 'School'}', merchantCode: school['upi_mcc'] as String?, amount: n, reference: reference);

  Future<void> _open([String? target]) async {
    if (opening || n <= 0) return;
    FocusScope.of(context).unfocus();
    setState(() {
      opening = true;
      error = null;
    });
    final link = paymentLink();
    var missing = false;
    bool ok;
    try {
      if (android) {
        ok = await _upiChannel.invokeMethod<bool>('choose', link) ?? false;
      } else {
        final url = target == null ? link : link.replaceFirst('upi://pay', target);
        ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } on PlatformException catch (e) {
      missing = e.code == 'no_app';
      ok = false;
    } on MissingPluginException {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      opening = false;
      opened = ok;
      noApp = missing;
      qrVisible = !ok;
      if (!ok && !missing) error = 'Couldn’t open a UPI app. Copy the ID or scan the QR code below.';
    });
  }

  Future<void> _send() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await claimUpiPayment(widget.child.id, n, utr.text.trim(), paidOn);
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      setState(() {
        busy = false;
        error = switch (e.message) {
          'utr' => 'The UTR is the 12-digit number on the payment in your UPI app.',
          'utr-used' => 'That UTR has already been sent to the school.',
          'too-many' => 'The school hasn’t checked your last few payments yet. Try again once they have.',
          'date' => 'Pick the day you paid, in the last 30 days.',
          _ => 'Couldn’t send it. Check your internet and try again.',
        };
      });
    } catch (_) {
      setState(() {
        busy = false;
        error = 'Couldn’t send it. Check your internet and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: paid ? _utrStep() : _payStep()),
    );
  }

  // The school's UPI ID to copy into any UPI app.
  List<Widget> _payById() => [
    Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(address, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        Text('${school['upi_name'] ?? school['name']}', style: const TextStyle(color: C.text3, fontSize: 13)),
      ]),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: address));
        if (mounted) setState(() => copied = true);
      },
      icon: Icon(copied ? Icons.check_rounded : Icons.copy_rounded, size: 18),
      label: Text(copied ? 'Copied' : 'Copy UPI ID'),
    ),
    const SizedBox(height: 10),
    Text('In your UPI app, choose to pay a UPI ID, paste it and pay ${n > 0 ? rupees(n) : 'the amount'}.', style: const TextStyle(color: C.text2, fontSize: 13.5)),
    const SizedBox(height: 10),
    OutlinedButton(
      onPressed: n > 0
          ? () => setState(() {
              paid = true;
              error = null;
            })
          : null,
      child: const Text('I’ve paid · Enter UTR'),
    ),
  ];

  bool get links => takesLinks(school);

  List<Widget> _payStep() => [
    const Text('Pay by UPI', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
    const SizedBox(height: 4),
    if (links) SelectableText('To ${school['upi_name'] ?? school['name']} · ${school['upi_id']}', style: const TextStyle(color: C.text3, fontSize: 13)),
    const SizedBox(height: 18),
    TextField(
      controller: amount,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [TextInputFormatter.withFunction((old, next) => RegExp(r'^\d{0,9}(?:\.\d{0,2})?$').hasMatch(next.text) ? next : old)],
      enabled: !opening,
      onChanged: (_) => setState(() {
        opened = false;
        qrReference = upiReference();
        error = null;
      }),
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
      decoration: const InputDecoration(prefixText: '₹ ', labelText: 'Amount'),
    ),
    if (error != null)
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(error!, style: const TextStyle(color: C.danger, fontSize: 13)),
      ),
    const SizedBox(height: 18),
    if (!links) ..._payById() else ..._payByApp(),
  ];

  List<Widget> _payByApp() => [
    if (noApp) const Text('No UPI app was found on this device. Use another phone to scan the code or copy the school’s UPI ID.'),
    if (android)
      FilledButton.icon(
        onPressed: n > 0 && !opening ? () => _open() : null,
        icon: const Icon(Icons.apps_rounded),
        label: Text(noApp ? 'Check for apps again' : 'Choose a UPI app'),
      )
    else ...[
      const Text('Choose a UPI app', style: TextStyle(fontWeight: FontWeight.w700)),
      FutureBuilder<Map<String, String>>(
        future: apps,
        builder: (context, snapshot) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshot.connectionState == ConnectionState.waiting) const LinearProgressIndicator(),
            for (final app in snapshot.data?.entries ?? const <MapEntry<String, String>>[])
              OutlinedButton(onPressed: n > 0 && !opening ? () => _open(app.value) : null, child: Text(app.key)),
            OutlinedButton(onPressed: n > 0 && !opening ? () => _open() : null, child: Text(snapshot.data?.isNotEmpty == true ? 'Other UPI app' : 'Open UPI app')),
          ],
        ),
      ),
    ],
    const SizedBox(height: 6),
    Wrap(
      alignment: WrapAlignment.spaceEvenly,
      children: [
        TextButton.icon(
          icon: const Icon(Icons.copy_rounded, size: 17),
          label: const Text('Copy UPI ID'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: address));
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPI ID copied')));
          },
        ),
        if (n > 0)
          TextButton.icon(
            icon: const Icon(Icons.qr_code_rounded, size: 18),
            label: Text(qrVisible ? 'Hide QR' : 'Show QR'),
            onPressed: () => setState(() => qrVisible = !qrVisible),
          ),
      ],
    ),
    if (qrVisible && n > 0)
      Center(
        child: QrImageView(data: paymentLink(qrReference), backgroundColor: Colors.white, size: 210, padding: const EdgeInsets.all(16)),
      ),
    const Text(
      'If an app declines, check your bank first. If no money was debited, you can pay the school’s UPI ID manually. Verify the recipient before paying.',
      style: TextStyle(fontSize: 12, color: C.text3),
    ),
    if (opened) const Text('Check the payment in your UPI app. If it succeeded, enter the 12-digit UTR below.'),
    TextButton(
      onPressed: n > 0 && !opening
          ? () => setState(() {
              paid = true;
              error = null;
            })
          : null,
      child: Text(opened ? 'I’ve paid · Enter UTR' : 'I’ve already paid'),
    ),
  ];

  List<Widget> _utrStep() => [
    Text('What’s the UTR for your ${rupees(n)} payment?', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    const SizedBox(height: 4),
    const Text('It’s the 12-digit number on the payment in your UPI app (also called UPI reference or transaction ID).', style: TextStyle(color: C.text3, fontSize: 13)),
    const SizedBox(height: 16),
    TextField(
      controller: utr,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
      onChanged: (_) => setState(() {}),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 22, letterSpacing: 3, fontWeight: FontWeight.w600),
      decoration: const InputDecoration(hintText: '12 digits'),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        const Text('Paid on', style: TextStyle(color: C.text3, fontSize: 13)),
        const SizedBox(width: 6),
        TextButton(
          onPressed: () async {
            final now = DateTime.now();
            final got = await showDatePicker(context: context, firstDate: now.subtract(const Duration(days: 30)), lastDate: now, initialDate: DateTime.parse(paidOn));
            if (got != null) setState(() => paidOn = localDay(got));
          },
          child: Text(longDate(paidOn)),
        ),
      ],
    ),
    if (error != null)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(error!, style: const TextStyle(color: C.danger, fontSize: 13)),
      ),
    const SizedBox(height: 14),
    FilledButton(onPressed: busy || utr.text.length != 12 ? null : _send, child: Text(busy ? 'Sending…' : 'Send to school')),
    TextButton(onPressed: () => setState(() => paid = false), child: const Text('Back')),
  ];
}
