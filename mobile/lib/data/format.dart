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
  'receptionist': 'Receptionist',
  'teacher': 'Teacher',
};

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
}

// "Two Thousand Four Hundred Rupees Only", Indian style (lakh, crore), as
// on the web's receipts (data/money.js).
String amountInWords(num amount) {
  const ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
  const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
  String below100(int n) => n < 20 ? ones[n] : [tens[n ~/ 10], ones[n % 10]].where((x) => x.isNotEmpty).join(' ');
  String below1000(int n) => [if (n >= 100) '${ones[n ~/ 100]} Hundred', if (n % 100 > 0) below100(n % 100)].join(' ');
  final value = (amount * 100).round();
  var r = value ~/ 100;
  final paise = value % 100;
  if (r == 0 && paise == 0) return 'Zero Rupees Only';
  final crore = r ~/ 10000000;
  r %= 10000000;
  final lakh = r ~/ 100000;
  r %= 100000;
  final thousand = r ~/ 1000;
  r %= 1000;
  final parts = [
    if (crore > 0) '${below1000(crore)} Crore',
    if (lakh > 0) '${below100(lakh)} Lakh',
    if (thousand > 0) '${below100(thousand)} Thousand',
    if (r > 0) below1000(r),
  ];
  final rupeePart = parts.isEmpty ? '' : '${parts.join(' ')} ${value ~/ 100 == 1 ? 'Rupee' : 'Rupees'}';
  final paisePart = paise > 0 ? '${below100(paise)} Paise' : '';
  return '${[rupeePart, paisePart].where((x) => x.isNotEmpty).join(' and ')} Only';
}
