import 'package:intl/intl.dart';

// A day as "YYYY-MM-DD" in the phone's own time zone (like data/dates.js).
String localDay([DateTime? d]) => DateFormat('yyyy-MM-dd').format(d ?? DateTime.now());

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
String rupees(num n) => _inr.format(n);

final _count = NumberFormat.decimalPattern('en_IN');
String count(num n) => _count.format(n);

// "12 Mar 2014" from "2014-03-12"; empty when missing.
String longDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso.length >= 10 ? iso.substring(0, 10) : iso);
  return d == null ? iso : DateFormat('d MMM yyyy', 'en_IN').format(d);
}

String plural(int n, String one, [String? many]) => '${count(n)} ${n == 1 ? one : (many ?? '${one}s')}';

const roleLabel = {
  'owner': 'Owner',
  'admin': 'Admin',
  'principal': 'Principal',
  'accountant': 'Accountant',
  'academic_head': 'Academic head',
  'teacher': 'Teacher',
};

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
}
