import 'format.dart';
import 'models.dart';

// The web app's data/feeDues.js helpers, for the collect sheet.

// "Monthly fee" -> "Monthly", for lists of several fees.
String shortHead(String h) {
  final s = h.replaceAll(RegExp(r'\s*fees?$', caseSensitive: false), '');
  return s.isEmpty ? h : s;
}

bool isTransport(String name) => RegExp(r'transport|\bbus\b|\bvan\b|conveyance', caseSensitive: false).hasMatch(name);
bool _isMonth(String p) => RegExp(r'^\d{4}-\d{2}$').hasMatch(p);
String _nextMonth(String p) {
  final y = int.parse(p.substring(0, 4)), m = int.parse(p.substring(5, 7));
  return m == 12 ? '${y + 1}-01' : '$y-${(m + 1).toString().padLeft(2, '0')}';
}

class Cover {
  Cover(this.due, {this.part = false, this.rest = false});
  final Due due;
  final bool part, rest;
}

// What a payment would clear, the way record_payment() does it: the chosen
// dues first, then the rest, each oldest first.
(List<Cover>, num) coverage(num amount, List<Due> open, Set<String> first) {
  var left = amount;
  final items = <Cover>[];
  final sorted = [...open]..sort((a, b) {
      final r = (first.contains(a.id) ? 0 : 1).compareTo(first.contains(b.id) ? 0 : 1);
      return r != 0 ? r : Due.payOrder(a, b);
    });
  for (final d in sorted) {
    if (left <= 0) break;
    final take = left < d.balance ? left : d.balance;
    items.add(Cover(d, part: take < d.balance, rest: take >= d.balance && d.paid > 0));
    left -= take;
  }
  return (items, left > 0 ? left : 0);
}

// Dues as words, months run together: "Apr – Jul 2026, Aug 2026 (part)".
String describeDues(List<Cover> items, {bool named = false}) {
  final byHead = <String, List<Cover>>{};
  for (final it in items) {
    byHead.putIfAbsent(it.due.headName, () => []).add(it);
  }
  final parts = byHead.entries.map((e) {
    final list = e.value..sort((a, b) => a.due.period.compareTo(b.due.period));
    final runs = <List<Cover>>[];
    for (final it in list) {
      final last = runs.isEmpty ? null : runs.last.last;
      if (last != null && !last.part && !it.part && !last.rest && !it.rest && _isMonth(last.due.period) && it.due.period == _nextMonth(last.due.period)) {
        runs.last.add(it);
      } else {
        runs.add([it]);
      }
    }
    final text = runs
        .map((r) => r.length == 1
            ? '${r.first.due.label}${r.first.part ? ' (part)' : r.first.rest ? ' (rest)' : ''}'
            : '${r.first.due.label.split(' ').first} – ${r.last.due.label}')
        .join(', ');
    return byHead.length > 1 || named ? '${shortHead(e.key)} $text' : text;
  });
  return parts.join(' · ');
}

String coversText(num amount, List<Due> open, List<Due> scope, num suggested) {
  if (amount <= 0) return '';
  if (open.isEmpty) return 'Nothing is due, so this stays as credit.';
  final (items, credit) = coverage(amount, open, {for (final d in scope) d.id});
  final part = amount < suggested && suggested > 0;
  return '${part ? 'Part payment. ' : ''}Covers ${describeDues(items, named: true)}${credit > 0 ? ', and ${rupees(credit)} stays as credit' : ''}';
}

// What is still owed today on the dues a payment went towards, for its
// receipt: 0 once they're cleared, or if the payment was cancelled.
num leftOnReceipt(Payment payment, List<Due> dues) {
  if (payment.status == 'cancelled') return 0;
  final ids = {for (final a in (payment.raw['allocations'] as List? ?? const [])) (a as Map)['invoice_id']};
  return dues.where((d) => ids.contains(d.id) && d.balance > 0).fold<num>(0, (t, d) => t + d.balance);
}
