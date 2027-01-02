import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../parent/upi_pay.dart' show feeNoteOf, upiLink;
import 'api.dart' show logoUrl;
import 'format.dart';
import 'models.dart';

// What can go with an answer on WhatsApp for a family, as on the web
// (waPapers.js, waDraw.js): a QR to pay with for each child who owes, and the
// receipts of their last payments. Each is drawn here as one picture.

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
String _money(Object? v) {
  final n = (v as num?) ?? num.tryParse('$v') ?? 0;
  return n % 1 == 0 ? rupees(n) : _inr.format(n);
}

num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
String _day(Object? d, [String as = 'd MMM']) => DateFormat(as, 'en_IN').format(DateTime.parse('$d'));
List<DbRow> _list(Object? v) => [for (final x in v as List? ?? const []) DbRow.from(x as Map)];

class WaPaper {
  const WaPaper({required this.kit, required this.child, this.payment, required this.title, required this.sub, required this.name, required this.words});
  final DbRow kit, child;
  final DbRow? payment; // null: a QR to pay with
  final String title, sub, name, words;

  Future<Uint8List> draw() => payment == null ? _qr(kit, child) : _receipt(kit, child, payment!);
}

// kit: null for those who don't see fees
List<WaPaper> papersOf(DbRow? kit) {
  final qr = <WaPaper>[], receipts = <WaPaper>[];
  for (final c in _list(kit?['children'])) {
    final first = '${c['name']}'.split(' ').first, due = _money(c['due']);
    if ((kit!['school'] as Map)['upi_id'] != null && _num(c['due']) >= 1) {
      qr.add(WaPaper(
        kit: kit, child: c, title: 'Payment QR', sub: '$first, $due', name: 'Fees QR ${c['name']}.png',
        words: '$due is due for ${c['name']}${c['by'] == null ? '' : ' by ${_day(c['by'])}'}. Scan this QR, or open it from your gallery in your UPI app. Once it is paid, please send us the UTR number.',
      ));
    }
    for (final p in _list(c['payments'])) {
      final paid = _money(p['amount']), on = _day(p['paid_on']);
      receipts.add(WaPaper(kit: kit, child: c, payment: p, title: 'Receipt', sub: '$first, $paid, $on', name: 'Receipt ${p['receipt_no']}.png', words: 'Here is the receipt for $paid, paid for ${c['name']} on $on.'));
    }
  }
  return [...qr, ...receipts];
}

WaPaper? offeredPaper(List<WaPaper> list, Map? offer) =>
    offer == null ? null : list.where((p) => p.child['id'] == offer['child'] && (offer['what'] == 'qr' ? p.payment == null : p.payment != null && p.payment!['id'] == offer['payment'])).firstOrNull;

const _w = 1080.0, _m = 88.0;
const _ink = Color(0xFF16181D), _quiet = Color(0xFF6A6F78), _line = Color(0xFFE6E7EA);

class _Pen {
  _Pen(this.canvas);
  final Canvas canvas;

  // Gives back where the next line may start
  double put(String text, double x, double y, {double size = 34, FontWeight weight = FontWeight.w500, Color color = _ink, TextAlign align = TextAlign.left, double width = _w - 2 * _m, double gap = 1.32}) {
    final p = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: 'Montserrat', fontSize: size, height: gap, fontWeight: weight, color: color)),
      textAlign: align,
      textDirection: ui.TextDirection.ltr,
    )..layout(minWidth: width, maxWidth: width);
    p.paint(canvas, Offset(switch (align) { TextAlign.center => x - width / 2, TextAlign.right => x - width, _ => x }, y));
    final to = y + p.height;
    p.dispose();
    return to;
  }

  void rule(double y) => canvas.drawRect(Rect.fromLTWH(_m, y, _w - 2 * _m, 2), Paint()..color = _line);
  void logo(ui.Image img, double x, double y, double size) =>
      paintImage(canvas: canvas, rect: Rect.fromLTWH(x, y, size, size), image: img, fit: BoxFit.contain, filterQuality: FilterQuality.high);
}

Future<ui.Image?> _logo(DbRow kit) async {
  try {
    final url = logoUrl((kit['school'] as Map)['logo_path'] as String?);
    if (url == null) return null;
    final file = await DefaultCacheManager().getSingleFile(url).timeout(const Duration(seconds: 4));
    return await decodeImageFromList(await file.readAsBytes());
  } catch (_) {
    return null; // the picture stands without it
  }
}

Future<Uint8List> _page(double Function(_Pen p) draw) async {
  final page = ui.PictureRecorder(), height = draw(_Pen(Canvas(page))).ceil(), ink = page.endRecording();
  final all = ui.PictureRecorder();
  Canvas(all)
    ..drawColor(Colors.white, BlendMode.src)
    ..drawPicture(ink);
  final whole = all.endRecording(), image = await whole.toImage(_w.toInt(), height);
  ink.dispose();
  whole.dispose();
  try {
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

Future<Uint8List> _qr(DbRow kit, DbRow c) async {
  final school = kit['school'] as Map, logo = await _logo(kit);
  final link = upiLink(upiId: '${school['upi_id']}', name: '${school['upi_name'] ?? school['name']}', amount: _num(c['due']), note: feeNoteOf(c['admission_no'], '${c['id']}'), merchantCode: school['upi_mcc'] as String?);
  final code = QrCode.fromData(data: link, errorCorrectLevel: QrErrorCorrectLevel.M), image = QrImage(code), cell = (720 / image.moduleCount).floorToDouble(), side = cell * image.moduleCount;
  return _page((p) {
    const mid = TextAlign.center;
    var y = 72.0;
    if (logo != null) {
      p.logo(logo, _w / 2 - 60, y, 120);
      y += 144;
    }
    y = p.put('${school['name']}', _w / 2, y, align: mid, size: 40, weight: FontWeight.w600) + 34;
    y = p.put(_money(c['due']), _w / 2, y, align: mid, size: 116, weight: FontWeight.w700, gap: 1.14) + 6;
    y = p.put('${c['name']}, ${c['class']}', _w / 2, y, align: mid, size: 36, color: _quiet) + 46;
    final black = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var r = 0; r < image.moduleCount; r++) {
      for (var k = 0; k < image.moduleCount; k++) {
        if (image.isDark(r, k)) p.canvas.drawRect(Rect.fromLTWH((_w - side) / 2 + k * cell, y.roundToDouble() + r * cell, cell, cell), black);
      }
    }
    y = p.put('Scan to pay by UPI', _w / 2, y + side + 46, align: mid, color: _quiet) + 4;
    return p.put('${school['upi_id']}', _w / 2, y, align: mid, size: 38, weight: FontWeight.w600) + 64;
  });
}

Future<Uint8List> _receipt(DbRow kit, DbRow c, DbRow pay) async {
  final school = kit['school'] as Map, logo = await _logo(kit), left = _num(pay['left']), lines = _list(pay['lines']);
  final spare = _num(pay['amount']) - lines.fold<num>(0, (t, l) => t + _num(l['amount']));
  return _page((p) {
    const right = _w - _m;
    var y = 76.0;
    final x = logo == null ? _m : _m + 148;
    if (logo != null) p.logo(logo, _m, y, 116);
    var to = p.put('${school['name']}', x, y + 6, size: 42, weight: FontWeight.w700, width: right - x, gap: 1.22) + 6;
    for (final t in [school['address'], school['phone']]) {
      if ('${t ?? ''}'.isNotEmpty) to = p.put('$t', x, to, size: 28, color: _quiet, width: right - x);
    }
    y = (logo != null && y + 116 > to ? y + 116 : to) + 44;
    p.rule(y);
    y += 46;
    p.put('Fee receipt', _m, y, size: 32, color: _quiet);
    p.put(_day(pay['paid_on'], 'd MMMM y'), right, y, size: 32, color: _quiet, align: TextAlign.right);
    y = p.put(_money(pay['amount']), _m, y + 50, size: 104, weight: FontWeight.w700, gap: 1.16);
    y = p.put(amountInWords(_num(pay['amount'])), _m, y + 2, size: 29, color: _quiet) + 44;
    void row(String label, String value, {bool strong = false}) {
      final long = value.length > 14;
      final a = p.put(label, _m, y, size: 33, color: strong ? _ink : _quiet, weight: strong ? FontWeight.w700 : FontWeight.w500, width: long ? 300 : 600);
      final b = p.put(value, right, y, size: 33, weight: strong ? FontWeight.w700 : FontWeight.w600, align: TextAlign.right, width: long ? 580 : 300);
      y = (a > b ? a : b) + 17;
    }

    row('Student', '${c['name']}');
    row('Class', '${c['class']}');
    if ('${c['admission_no'] ?? ''}'.isNotEmpty) row('Admission no.', '${c['admission_no']}');
    row('Receipt no.', '${pay['receipt_no']}');
    row('Paid by', [payMethods[pay['method']] ?? '${pay['method']}', if ('${pay['reference'] ?? ''}'.isNotEmpty) '(${pay['reference']})'].join(' '));
    y += 20;
    p.rule(y);
    y += 40;
    for (final l in lines) {
      row('${l['label']}', _money(l['amount']));
    }
    if (spare > 0.009) row('Advance', _money(spare));
    row('Total', _money(pay['amount']), strong: true);
    if (left > 0.009) row('Still due on these fees', _money(left));
    return p.put('Generated by Godview', _w / 2, y + 42, align: TextAlign.center, size: 26, color: const Color(0xFF8B9099)) + 52;
  });
}
