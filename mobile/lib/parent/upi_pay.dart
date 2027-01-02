import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/card_shapes.dart' show cardHue;
import '../widgets/common.dart';
import '../widgets/school_pass.dart';
import '../widgets/fact_card.dart';
import 'parent_api.dart';
import 'parent_home.dart' show shortDay;

final _paise = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
String _money(num value) => value % 1 == 0 ? rupees(value) : _paise.format(value);

// The QR transaction reference is separate from the bank's UTR.
String upiReference() {
  final random = Random.secure();
  return 'GV${List.generate(10, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
}

String feeNote(Child child) => feeNoteOf(child.student.raw['admission_no'], child.id);
String feeNoteOf(Object? number, String student) {
  String clean(Object? value) => (value ?? '').toString().replaceAll(RegExp('[^a-zA-Z0-9]'), '').toUpperCase();
  final admission = clean(number);
  final id = clean(student);
  if (admission.isEmpty) return 'GVFID${id.substring(0, id.length > 10 ? 10 : id.length)}';
  return 'GVF${admission.length > 16 ? admission.substring(admission.length - 16) : admission}';
}

String upiLink({String note = 'School fees', required String upiId, required String name, required num amount, String? merchantCode, String? reference}) {
  final payee = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  final code = merchantCode?.trim() ?? '';
  final params = {
    'pa': upiId.trim(),
    'pn': payee.isEmpty ? 'School' : String.fromCharCodes(payee.runes.take(50)),
    if (RegExp(r'^[0-9]{4}$').hasMatch(code) && code != '0000') 'mc': code,
    'tr': reference ?? upiReference(),
    'tn': note,
    'am': amount.toStringAsFixed(2),
    'cu': 'INR',
  };
  return 'upi://pay?${params.entries.map((p) => '${p.key}=${Uri.encodeComponent(p.value)}').join('&')}';
}

// Swappable for previews.
Future<List<DbRow>> Function(String studentId) loadUpiClaims = (studentId) async => List<DbRow>.from(
  await db
      .from('upi_claims')
      .select('id, amount, utr, paid_on, status, reason, decided_at, created_at')
      .eq('student_id', studentId)
      .or('status.eq.pending,created_at.gte.${DateTime.now().toUtc().subtract(const Duration(days: 14)).toIso8601String()}')
      .order('created_at', ascending: false),
);

Future<void> Function(String studentId, num amount, String utr, String paidOn) claimUpiPayment = (studentId, amount, utr, paidOn) =>
    db.rpc('claim_upi_payment', params: {'p_student': studentId, 'p_amount': amount, 'p_utr': utr, 'p_paid_on': paidOn});

num _amount(DbRow c) => num.tryParse('${c['amount']}') ?? 0;

// What to tell the parent about payments they've sent in, newest first: those
// the school is checking, those it couldn't find in the last two weeks (unless
// sent again since), and the last one it confirmed, for three days. The website
// has the same (data/upiNews.js).
({List<DbRow> checking, List<DbRow> notFound, DbRow? received}) upiNews(List<DbRow> claims, DateTime now) {
  bool within(Object? time, int days) {
    final at = DateTime.tryParse('$time');
    return at != null && now.difference(at).inDays < days;
  }

  final notFound = <DbRow>[];
  for (final (i, c) in claims.indexed) {
    final again = claims.take(i).any((n) => n['status'] != 'rejected' && _amount(n) == _amount(c));
    if (c['status'] == 'rejected' && !again && within(c['created_at'], 14)) notFound.add(c);
  }
  return (
    checking: [for (final c in claims) if (c['status'] == 'pending') c],
    notFound: notFound,
    received: claims.where((c) => c['status'] == 'confirmed' && within(c['decided_at'] ?? c['created_at'], 3)).firstOrNull,
  );
}

// The top of Fees: the coloured card with Pay by UPI on it while something is
// due, and a card under it for each payment the school is checking, couldn't
// find or has just received. While one is being checked, it looks for the
// school's answer by itself.
class UpiPayCard extends StatefulWidget {
  const UpiPayCard({super.key, required this.child, required this.due, required this.hero, this.revision = 0, this.onSent});
  final Child child;
  final num due;
  final Widget Function(Widget? action) hero; // the coloured card, with the buttons on it
  final int revision; // changes when the fees load again
  final VoidCallback? onSent;

  @override
  State<UpiPayCard> createState() => _UpiPayCardState();
}

class _UpiPayCardState extends State<UpiPayCard> {
  List<DbRow> claims = const [];
  bool checking = true, failed = false;
  Timer? timer;
  late final AppLifecycleListener opened;

  @override
  void initState() {
    super.initState();
    opened = AppLifecycleListener(onResume: _look);
    _load();
  }

  @override
  void didUpdateWidget(UpiPayCard old) {
    super.didUpdateWidget(old);
    if (old.revision == widget.revision) return;
    checking = true;
    _load();
  }

  @override
  void dispose() {
    opened.dispose();
    timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final got = await loadUpiClaims(widget.child.id);
      if (!mounted) return;
      setState(() {
        claims = got;
        failed = checking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        failed = true;
        checking = false;
      });
    }
    timer?.cancel();
    if (claims.any((c) => c['status'] == 'pending')) timer = Timer.periodic(const Duration(seconds: 20), (_) => _look());
  }

  // Has the school answered? Then the balance and receipts have changed too.
  Future<void> _look() async {
    final waiting = {for (final c in claims) if (c['status'] == 'pending') c['id']};
    final state = WidgetsBinding.instance.lifecycleState;
    if (waiting.isEmpty || checking || (state != null && state != AppLifecycleState.resumed)) return;
    try {
      final got = await loadUpiClaims(widget.child.id);
      if (!mounted || checking) return;
      final still = {for (final c in got) if (c['status'] == 'pending') c['id']};
      if (!waiting.any((id) => !still.contains(id))) return;
      if (widget.onSent case final reload?) return reload();
      setState(() => claims = got);
    } catch (_) {
      // No internet for a moment: the next look will do.
    }
  }

  @override
  Widget build(BuildContext context) {
    final news = upiNews(claims, DateTime.now());
    final pending = news.checking.fold<num>(0, (n, c) => n + _amount(c));
    final remaining = ((widget.due - pending) * 100).round() / 100;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      widget.hero(remaining <= 0 || failed ? null : _pay(remaining)),
      if (failed)
        Padding(padding: const EdgeInsets.only(top: 12), child: ErrorNote('Couldn’t check your UPI payments.', onRetry: _load))
      else ...[
        if (news.checking.isNotEmpty)
          CardName(
            'upi-checking',
            'With the school',
            child: CardFrame(
              value: _money(pending),
              text: news.checking.length == 1 ? _paidOn(news.checking.first) : 'in ${news.checking.length} payments',
              note: 'Don’t pay this again.',
              child: const _Steps(),
            ),
          ),
        for (final c in news.notFound)
          CardName(
            'upi-notfound',
            'Not confirmed',
            child: CardFrame(
              value: _money(_amount(c)),
              text: _paidOn(c),
              note: switch ('${c['reason'] ?? ''}'.trim()) { '' => 'The school couldn’t find it.', final why => why },
              child: remaining <= 0
                  ? null
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: cardHue.deep, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 18)),
                        onPressed: checking ? null : () => _openPayment(remaining, enterUtr: true),
                        child: const Text('Enter the UTR again'),
                      ),
                    ),
            ),
          ),
        if (news.received case final c?)
          CardName('upi-received', 'Payment received', child: CardFrame(value: _money(_amount(c)), text: _paidOn(c), note: 'Your receipt is below.')),
      ],
    ]);
  }

  String _paidOn(DbRow c) => 'paid ${shortDay('${c['paid_on']}')}';

  Widget _pay(num remaining) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const SizedBox(height: 18),
    FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.brand, disabledBackgroundColor: const Color(0x99FFFFFF), disabledForegroundColor: C.brand),
      onPressed: checking ? null : () => _openPayment(remaining),
      icon: const Icon(Icons.qr_code_rounded, size: 19),
      label: Text(checking ? 'Checking payments…' : 'Pay ${_money(remaining)} by UPI'),
    ),
    const SizedBox(height: 2),
    TextButton(
      style: TextButton.styleFrom(foregroundColor: Colors.white, disabledForegroundColor: const Color(0x99FFFFFF), minimumSize: const Size(0, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      onPressed: checking ? null : () => _openPayment(remaining, enterUtr: true),
      child: const Text('I’ve already paid'),
    ),
  ]);

  Future<void> _openPayment(num due, {bool enterUtr = false}) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      backgroundColor: C.surface,
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (_) => _PaySheet(child: widget.child, due: due, enterUtr: enterUtr),
    );
    if (sent == true && mounted) {
      setState(() => checking = true);
      _load();
      widget.onSent?.call();
    }
  }
}

// Where a sent payment has got to: paid, the school checks it, the receipt.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    const good = Color(0xFF41A690), quiet = Color(0xFFDDE2E6);
    Widget dot(Color color, Widget child, {Color? ring}) => Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: ring == null ? null : Border.all(color: ring, width: 2)),
      child: child,
    );
    Widget line(Color a, Color b) => Expanded(child: Container(height: 3, decoration: BoxDecoration(gradient: LinearGradient(colors: [a, b]))));
    Widget word(String text, TextAlign align, {bool on = false}) => Expanded(
      child: Text(text, textAlign: align, style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? cardHue.deep : C.text2)),
    );
    return Semantics(
      label: 'Paid. The school is checking it. The receipt comes next.',
      excludeSemantics: true,
      child: Column(children: [
        const SizedBox(height: 4),
        Row(children: [
          dot(good, const Icon(Icons.check_rounded, size: 17, color: Colors.white)),
          line(good, cardHue.main),
          dot(cardHue.main, const Icon(Icons.search_rounded, size: 17, color: Colors.white)),
          line(quiet, quiet),
          dot(Colors.white, const Icon(Icons.receipt_long_rounded, size: 14, color: Color(0xFF8A96A3)), ring: quiet),
        ]),
        const SizedBox(height: 6),
        Row(children: [word('Paid', TextAlign.left), word('School checks', TextAlign.center, on: true), word('Receipt', TextAlign.right)]),
      ]),
    );
  }
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.child, required this.due, required this.enterUtr});
  final bool enterUtr;
  final Child child;
  final num due;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  String? copied, error, saved;
  final utr = TextEditingController();
  // What they really paid, if not all of it: plain while typing, ₹1,500 after
  late final paidText = TextEditingController(text: _money(widget.due));
  final paidFocus = FocusNode();
  num get paid => num.tryParse(paidText.text.replaceAll(RegExp(r'[₹,\s]'), '')) ?? 0;

  @override
  void initState() {
    super.initState();
    paidFocus.addListener(() {
      final v = paid;
      paidText.text = v == 0 ? '' : (paidFocus.hasFocus ? v.toStringAsFixed(v % 1 == 0 ? 0 : 2) : _money(v));
    });
  }

  late bool entering = widget.enterUtr;
  bool busy = false;
  late String paidOn = localDay();

  void _switchStep(bool showUtr) {
    FocusScope.of(context).unfocus();
    setState(() {
      entering = showUtr;
      error = null;
      saved = null;
      visible = false;
    });
  }

  Timer? reset;
  bool saving = false, visible = false;
  final qrKey = GlobalKey();
  DbRow get school => widget.child.school;
  String get address => '${school['upi_id']}'.trim();
  String get name => '${school['upi_name'] ?? school['name'] ?? 'School'}';
  late final link = upiLink(note: feeNote(widget.child), upiId: address, name: name, merchantCode: school['upi_mcc'] as String?, amount: widget.due);
  late final png = _paymentPng(link);

  @override
  void dispose() {
    reset?.cancel();
    utr.dispose();
    paidText.dispose();
    paidFocus.dispose();
    super.dispose();
  }

  Future<void> _copy(String what, String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (!mounted) return;
      reset?.cancel();
      setState(() {
        copied = what;
        error = null;
        saved = null;
      });
      reset = Timer(const Duration(milliseconds: 1800), () => setState(() => copied = null));
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t copy. Press and hold the value to copy it manually.');
    }
  }

  Future<void> _download() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
      saved = null;
    });
    try {
      final bytes = await png;
      if (!mounted) return;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final done = await const MethodChannel('in.godview.app/upi').invokeMethod<bool>('saveQr', bytes);
        if (mounted && done == true) setState(() => saved = 'QR saved');
      } else {
        final anchor = qrKey.currentContext!.findRenderObject()! as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: 'image/png')],
            fileNameOverrides: ['school-fees-qr.png'],
            sharePositionOrigin: anchor.localToGlobal(Offset.zero) & anchor.size,
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t save the QR. Try Show QR instead.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  BoxDecoration _panel(bool amount) => BoxDecoration(
    borderRadius: BorderRadius.circular(21),
    color: amount ? null : C.brandSoft,
    gradient: amount ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.cardStart, accent.value.mid, accent.value.deep]) : null,
  );

  ButtonStyle _actionStyle({bool light = false}) => FilledButton.styleFrom(
    backgroundColor: light ? Colors.white : C.action,
    foregroundColor: light ? accent.value.deep : Colors.white,
    minimumSize: const Size(0, 50),
    textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 16, fontWeight: FontWeight.w600),
  );

  Widget _field(String what, String display, String value, {bool amount = false}) {
    final done = copied == what;
    return Container(
      decoration: _panel(amount),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: amount ? const Engraving() : null,
        child: _fieldBody(what, display, value, amount, done),
      ),
    );
  }

  Widget _fieldBody(String what, String display, String value, bool amount, bool done) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(
            display,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: amount ? 38 : 23, color: amount ? Colors.white : C.text, fontWeight: FontWeight.w700, letterSpacing: -0.7),
          ),
          const SizedBox(height: 15),
          Semantics(
            liveRegion: true,
            child: FilledButton.icon(
              onPressed: () => _copy(what, value),
              style: _actionStyle(light: amount),
              icon: Icon(done ? Icons.check_rounded : Icons.copy_rounded, size: 21),
              label: Text(done ? (amount ? 'Amount copied' : 'UPI ID copied') : 'Copy $what'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canGoBack = entering && !widget.enterUtr;
    return PopScope<bool>(
      canPop: !busy && !canGoBack,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && canGoBack && !busy) _switchStep(false);
      },
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: ValueKey(entering),
          padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (canGoBack) IconButton(tooltip: 'Back', onPressed: busy ? null : () => _switchStep(false), icon: const Icon(Icons.arrow_back_rounded, size: 21)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(entering ? 'Payment details' : name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  ),
                  IconButton.filledTonal(tooltip: 'Close', onPressed: busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, size: 20)),
                ],
              ),
              const SizedBox(height: 12),
              if (entering) ..._referenceDetails() else ..._paymentDetails(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _paymentDetails() {
    final small = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
      minimumSize: const Size(0, 44),
      textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 13),
    );
    return [
      _field('amount', _money(widget.due), widget.due.toStringAsFixed(widget.due % 1 == 0 ? 0 : 2), amount: true),
      const SizedBox(height: 12),
      _field('UPI ID', address, address),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: qrKey,
              style: small,
              onPressed: saving ? null : _download,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(saving ? 'Saving…' : 'Download QR'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: small,
              onPressed: () => setState(() {
                visible = !visible;
                error = null;
                saved = null;
              }),
              icon: const Icon(Icons.qr_code_rounded, size: 18),
              label: Text(visible ? 'Hide QR' : 'Show QR'),
            ),
          ),
        ],
      ),
      if (visible)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FutureBuilder<Uint8List>(
            future: png,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('Couldn’t create the QR. Copy the amount and UPI ID above.', style: TextStyle(color: C.danger));
              if (!snapshot.hasData) return const LinearProgressIndicator();
              return Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(snapshot.data!, width: 260, semanticLabel: 'UPI QR for $name · ${_money(widget.due)}'),
                ),
              );
            },
          ),
        ),
      if (error != null || saved != null)
        Semantics(
          liveRegion: true,
          child: Text(
            error ?? saved!,
            textAlign: TextAlign.center,
            style: TextStyle(color: error != null ? C.danger : C.success),
          ),
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: _actionStyle().copyWith(backgroundColor: const WidgetStatePropertyAll(Color(0xFF0B7D55))), // green for paid
        onPressed: saving ? null : () => _switchStep(true),
        icon: const Icon(Icons.check_circle_outline_rounded, size: 21),
        label: const Text('I’ve paid'),
      ),
    ];
  }

  Future<void> _send() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await claimUpiPayment(widget.child.id, paid, utr.text.trim(), paidOn);
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = switch (e.message) {
          'utr' => 'The UTR is the 12-digit number on the payment in your UPI app.',
          'amount' => 'Check the amount you paid.',
          'utr-used' => 'That UTR has already been sent to the school.',
          'too-many' => 'The school hasn’t checked your last few payments yet. Try again once they have.',
          'date' => 'Pick the day you paid, in the last 30 days.',
          _ => 'Couldn’t send it. Check your internet and try again.',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Couldn’t send it. Check your internet and try again.';
      });
    }
  }

  Future<void> _chooseDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, firstDate: DateTime(now.year, now.month, now.day - 30), lastDate: now, initialDate: DateTime.parse(paidOn));
    if (mounted && picked != null) {
      setState(() {
        paidOn = localDay(picked);
        error = null;
      });
    }
  }

  List<Widget> _referenceDetails() => [
    Container(
      decoration: _panel(true),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Column(
        children: [
          Semantics(
            label: 'Amount you paid, in rupees',
            child: TextField(
              controller: paidText,
              focusNode: paidFocus,
              enabled: !busy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                TextInputFormatter.withFunction((old, now) => RegExp(r'^\d{0,7}(\.\d{0,2})?$').hasMatch(now.text) ? now : old),
              ],
              onChanged: (_) => setState(() => error = null),
              textAlign: TextAlign.center,
              cursorColor: Colors.white,
              style: const TextStyle(fontSize: 32, height: 1.15, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: -0.7),
              decoration: InputDecoration(
                hintText: '₹0',
                hintStyle: const TextStyle(color: Colors.white60, fontSize: 32, fontWeight: FontWeight.bold),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.13),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                prefixIcon: const SizedBox(width: 48), // keeps the amount centred
                suffixIcon: const Icon(Icons.edit_rounded, size: 20, color: Colors.white),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Colors.white30),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Colors.white, width: 2),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            widget.child.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          if (paid > 0 && paid != widget.due)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                paid < widget.due ? '${_money(widget.due - paid)} will still be due' : '${_money(paid - widget.due)} more than what’s due',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    Container(
      decoration: _panel(false),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Text('UPI reference (UTR)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          const Text(
            'Find the 12-digit number on your UPI receipt.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: C.text2),
          ),
          const SizedBox(height: 12),
          Semantics(
            label: '12-digit UTR',
            child: TextField(
              controller: utr,
              enabled: !busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
              onChanged: (_) => setState(() => error = null),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 21, letterSpacing: 1.6, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                hintText: '0000 0000 0000',
                hintStyle: const TextStyle(color: C.text3, fontSize: 19, letterSpacing: 1.2),
                filled: true,
                fillColor: C.surface,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: C.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: C.brand, width: 2),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    OutlinedButton(
      onPressed: busy ? null : _chooseDate,
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
      child: Row(
        children: [
          Icon(Icons.calendar_today_rounded, size: 18, color: C.brand),
          const SizedBox(width: 8),
          const Text('Paid on'),
          const SizedBox(width: 6),
          Expanded(child: Text(paidOn == localDay() ? 'Today' : longDate(paidOn), textAlign: TextAlign.end)),
          const SizedBox(width: 5),
          const Icon(Icons.expand_more_rounded, size: 19),
        ],
      ),
    ),
    if (error != null)
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Semantics(
          liveRegion: true,
          child: Text(
            error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.danger, fontSize: 13),
          ),
        ),
      ),
    const SizedBox(height: 12),
    FilledButton.icon(
      style: _actionStyle(),
      onPressed: busy || utr.text.length != 12 || paid <= 0 || paid > 1000000 ? null : _send,
      icon: const Icon(Icons.send_rounded, size: 20),
      label: Text(busy ? 'Sending…' : 'Send to school'),
    ),
  ];
}

// Draw whole modules and a four-module white margin, also when saving before showing.
Future<Uint8List> _paymentPng(String data) async {
  final code = QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M);
  final scale = (900 / (code.moduleCount + 8)).ceil();
  final size = (code.moduleCount + 8) * scale;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
  canvas.translate(scale * 4.0, scale * 4.0);
  QrPainter.withQr(qr: code, gapless: true).paint(canvas, Size.square((code.moduleCount * scale).toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('QR encoding failed');
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
  }
}
