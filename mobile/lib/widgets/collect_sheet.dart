import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import '../data/fee_dues.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';

// Collect a payment, as on the web (CollectForm.jsx): what it's for (fee,
// then due now, the whole year or chosen months), how it was paid, and who
// took it. The amount follows the choice and can be changed: less pays
// part, oldest first; more goes to other dues, then stays as credit.
// Returns the receipt number once saved.
Future<List<String>?> showCollectSheet(BuildContext context, {required Student student, required List<Due> dues, required String sessionId}) {
  return showModalBottomSheet<List<String>>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: C.appBg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusTile))),
    builder: (_) => _CollectSheet(student: student, dues: dues, sessionId: sessionId),
  );
}

const _collectorsKey = 'godview.collectors';

class _CollectSheet extends StatefulWidget {
  const _CollectSheet({required this.student, required this.dues, required this.sessionId});
  final Student student;
  final List<Due> dues;
  final String sessionId;

  @override
  State<_CollectSheet> createState() => _CollectSheetState();
}

class _CollectSheetState extends State<_CollectSheet> {
  final today = localDay();
  late final List<Due> open = widget.dues.where((d) => d.open).toList()
    ..sort((a, b) {
      final r = a.period.compareTo(b.period);
      return r != 0 ? r : Due.payOrder(a, b);
    });
  late final earlier = open.where((d) => d.isEarlier(widget.sessionId)).toList();
  late final year = open.where((d) => !d.isEarlier(widget.sessionId)).toList();
  // Fee types with something to pay this year, school fees before transport.
  late final List<String> types = {for (final d in year) d.headName}.toList()..sort((a, b) => (isTransport(a) ? 1 : 0).compareTo(isTransport(b) ? 1 : 0));

  String fee = 'all'; // all | a fee's name | earlier
  late String range = open.any((d) => d.isNow(today)) ? 'now' : 'year'; // now | year | pick
  final chosen = <String>{};
  final amountCtl = TextEditingController();
  bool typed = false;
  String method = 'cash';
  String? secondMethod;
  final secondAmount = TextEditingController();
  final secondRef = TextEditingController();
  num get part => num.tryParse(secondAmount.text.trim()) ?? 0;
  bool validAmount(num value) => value.isFinite && value > 0 && (value * 100 - (value * 100).round()).abs() < 0.000001;
  bool get validSplit =>
      secondMethod == null || (secondMethod != method && validAmount(part) && part < amount && (secondMethod == 'cash' || secondRef.text.trim().isNotEmpty));
  final referenceCtl = TextEditingController();
  final collectorCtl = TextEditingController();
  List<String> recent = [];
  bool more = false;
  late String paidOn = today;
  final noteCtl = TextEditingController();
  final requestId = newPaymentRequestId();
  bool unconfirmed = false;
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    _resetAmount();
    SharedPreferences.getInstance().then((p) {
      final list = p.getStringList(_collectorsKey) ?? [];
      if (!mounted) return;
      setState(() {
        recent = list.take(4).toList();
        if (collectorCtl.text.isEmpty && recent.isNotEmpty) collectorCtl.text = recent.first;
      });
    });
  }

  @override
  void dispose() {
    amountCtl.dispose();
    referenceCtl.dispose();
    secondAmount.dispose();
    secondRef.dispose();
    collectorCtl.dispose();
    noteCtl.dispose();
    super.dispose();
  }

  num _sum(Iterable<Due> list) => list.fold<num>(0, (t, d) => t + d.balance);

  List<Due> get pool => fee == 'earlier' ? earlier : (fee == 'all' ? open : year.where((d) => d.headName == fee).toList());
  num get nowTotal => _sum(pool.where((d) => d.isNow(today)));
  num get yearTotal => _sum(pool);
  // A choice that adds nothing for this fee falls to the one that does.
  String get eff => range == 'now' && nowTotal == 0
      ? 'year'
      : range == 'year' && yearTotal <= nowTotal && nowTotal > 0
      ? 'now'
      : range;
  List<Due> get scope => fee == 'earlier'
      ? earlier
      : eff == 'pick'
      ? pool.where((d) => chosen.contains(d.id)).toList()
      : eff == 'now'
      ? pool.where((d) => d.isNow(today)).toList()
      : pool;
  num get suggested => _sum(scope);
  num get amount => typed ? (num.tryParse(amountCtl.text.trim()) ?? 0) : suggested;

  // A new choice: the amount follows it again.
  void _pick(VoidCallback change) => setState(() {
    change();
    _resetAmount();
  });

  void _resetAmount() {
    typed = false;
    amountCtl.text = suggested > 0 ? _plain(suggested) : '';
  }

  String _plain(num n) => n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(2);

  bool get needsRef => method != 'cash';
  bool get ready =>
      !unconfirmed &&
      validAmount(amount) &&
      validSplit &&
      collectorCtl.text.trim().isNotEmpty &&
      (!needsRef || referenceCtl.text.trim().isNotEmpty) &&
      (eff != 'pick' || fee == 'earlier' || scope.isNotEmpty || typed);

  Future<void> _submit() async {
    if (busy || !ready) return;
    setState(() {
      busy = true;
      error = '';
    });
    final who = collectorCtl.text.trim();
    try {
      final receipt = await recordPayment(
        widget.student.id,
        amount: amount,
        method: method,
        reference: needsRef ? referenceCtl.text : null,
        paidOn: paidOn,
        note: noteCtl.text,
        collectedBy: who,
        requestId: requestId,
        second: secondMethod == null ? null : (method: secondMethod!, amount: part, reference: secondMethod == 'cash' ? null : secondRef.text.trim()),
        dues: scope.map((d) => d.id).toList(),
      );
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(_collectorsKey, [who, ...recent.where((x) => x.toLowerCase() != who.toLowerCase())].take(4).toList());
      } catch (_) {
        // A saved payment is independent of local collector suggestions.
      }
      if (mounted) Navigator.of(context).pop(receipt);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if ('$e'.contains('PGRST202') && secondMethod != null) {
          busy = false;
          error = 'Split payments are not enabled on this server. Nothing was recorded.';
          return;
        }
        unconfirmed = true;
        busy = false;
        error = '$e'.contains('not allowed')
            ? 'You can’t collect fees. The owner can change this in App access.'
            : 'Payment not confirmed. Check payment history before collecting again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final covers = coversText(amount, open, scope, suggested);

    return PopScope(
      canPop: !busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: DraggableScrollableSheet(
          expand: false,
          shouldCloseOnMinExtent: !busy,
          initialChildSize: 0.92,
          maxChildSize: 0.95,
          builder: (context, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Text('Collect fee', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              Text(widget.student.name, style: const TextStyle(color: C.text3)),
              if (open.isNotEmpty) ...[
                const _Step('Paying for'),
                if (types.length > 1 || earlier.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(fee == 'all', 'All fees', null, () => _pick(() => fee = 'all')),
                      for (final t in types) _chip(fee == t, shortHead(t), null, () => _pick(() => fee = t)),
                      if (earlier.isNotEmpty) _chip(fee == 'earlier', 'Last year', rupees(_sum(earlier)), () => _pick(() => fee = 'earlier')),
                    ],
                  ),
                if (fee != 'earlier') ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (nowTotal > 0) _chip(eff == 'now', 'Due now', rupees(nowTotal), () => _pick(() => range = 'now')),
                      if (yearTotal > nowTotal) _chip(eff == 'year', fee == 'all' ? 'Everything' : 'Whole year', rupees(yearTotal), () => _pick(() => range = 'year')),
                      if (pool.length > 1 || eff == 'pick')
                        _chip(eff == 'pick', 'Choose months', eff == 'pick' && chosen.isNotEmpty ? '${chosen.length} picked' : null, () => _pick(() => range = 'pick')),
                    ],
                  ),
                ],
                if (fee != 'earlier' && eff == 'pick') ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in pool)
                        FilterChip(
                          selected: chosen.contains(d.id),
                          onSelected: (_) => _pick(() => chosen.contains(d.id) ? chosen.remove(d.id) : chosen.add(d.id)),
                          selectedColor: C.brandSoft,
                          checkmarkColor: C.brand,
                          side: BorderSide(color: chosen.contains(d.id) ? C.brand : (d.isNow(today) ? C.feeDue : C.border)),
                          label: Text(
                            '${fee == 'all' && types.length > 1 ? '${shortHead(d.headName)} ' : ''}${d.label}  ${rupees(d.balance)}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
              const _Step('Amount'),
              TextField(
                controller: amountCtl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                onChanged: (_) => setState(() => typed = true),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                decoration: InputDecoration(
                  prefixText: '₹ ',
                  prefixStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: C.text),
                  hintText: '0',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radiusField),
                    borderSide: const BorderSide(color: C.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radiusField),
                    borderSide: const BorderSide(color: C.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radiusField),
                    borderSide: BorderSide(color: C.brand, width: 1.5),
                  ),
                  suffix: typed && suggested > 0 && amount != suggested
                      ? GestureDetector(
                          onTap: () => setState(_resetAmount),
                          child: Text(
                            'Use ${rupees(suggested)}',
                            style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        )
                      : null,
                ),
              ),
              if (suggested > 0)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final pct in [25, 50, 100])
                      ActionChip(
                        label: Text('$pct%'),
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                typed = true;
                                amountCtl.text = _plain((suggested * pct).round() / 100);
                              }),
                      ),
                  ],
                ),
              if (covers.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(covers, style: const TextStyle(color: C.text2, fontSize: 13, height: 1.35)),
                ),
              const _Step('Paid by'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in payMethods.entries)
                    _chip(
                      method == m.key,
                      m.value,
                      null,
                      () => setState(() {
                        method = m.key;
                        referenceCtl.clear();
                        if (secondMethod == method) secondMethod = null;
                      }),
                    ),
                ],
              ),
              if (needsRef) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: referenceCtl,
                  maxLength: 80,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(counterText: '', hintText: method == 'cheque' ? 'Cheque no. (required)' : 'Reference or UTR (required)'),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Split across two methods'),
                value: secondMethod != null,
                onChanged: busy
                    ? null
                    : (on) => setState(() {
                        secondMethod = on ? (method == 'cash' ? 'upi' : 'cash') : null;
                        secondAmount.clear();
                        secondRef.clear();
                      }),
              ),
              if (secondMethod != null) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in payMethods.entries)
                      if (m.key != method)
                        _chip(
                          secondMethod == m.key,
                          m.value,
                          null,
                          () => setState(() {
                            secondMethod = m.key;
                            secondRef.clear();
                          }),
                        ),
                  ],
                ),
                TextField(
                  controller: secondAmount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: '${payMethods[secondMethod]} amount', prefixText: '₹ '),
                ),
                if (secondMethod != 'cash')
                  TextField(
                    controller: secondRef,
                    maxLength: 80,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: '${payMethods[secondMethod]} reference', counterText: ''),
                  ),
                Text(
                  part > 0 && part < amount
                      ? 'Two receipts · ${payMethods[method]} ₹${_plain(amount - part)} + ${payMethods[secondMethod]} ₹${_plain(part)}'
                      : 'Enter a second amount below the total.',
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: collectorCtl,
                enabled: !busy,
                maxLength: 80,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(counterText: '', hintText: 'Collected by (required), e.g. Ramesh'),
              ),
              if (recent.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [for (final name in recent) _chip(collectorCtl.text.trim() == name, name, null, () => setState(() => collectorCtl.text = name), small: true)],
                  ),
                ),
              const SizedBox(height: 6),
              if (!more)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => setState(() => more = true), child: const Text('Paid today · change date or add a note')),
                )
              else ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: DateTime.parse(paidOn),
                      firstDate: DateTime(DateTime.now().year - 2),
                      lastDate: DateTime.now(),
                    );
                    if (d != null) setState(() => paidOn = localDay(d));
                  },
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text('Paid on ${DateFormat('d MMM yyyy', 'en_IN').format(DateTime.parse(paidOn))}'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtl,
                  maxLength: 300,
                  decoration: const InputDecoration(counterText: '', hintText: 'Note (optional)'),
                ),
              ],
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error, style: const TextStyle(color: C.danger)),
                ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: busy || !ready ? null : _submit,
                child: Text(
                  busy
                      ? 'Saving…'
                      : amount > 0
                      ? 'Collect ${rupees(amount)}'
                      : 'Collect',
                ),
              ),
              const SizedBox(height: 6),
              TextButton(onPressed: busy ? null : () => Navigator.of(context).pop(), child: Text(unconfirmed ? 'Close' : 'Cancel')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(bool on, String label, String? sub, VoidCallback onTap, {bool small = false}) {
    return ChoiceChip(
      selected: on,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      selectedColor: C.brandSoft,
      side: BorderSide(color: on ? C.brand : C.border),
      visualDensity: small ? VisualDensity.compact : VisualDensity.standard,
      label: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: label),
            if (sub != null)
              TextSpan(
                text: '  $sub',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
          ],
        ),
      ),
      labelStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? C.brand : C.text2),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
  );
}
