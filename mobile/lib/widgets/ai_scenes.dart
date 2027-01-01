import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../data/ai_story.dart';
import '../data/models.dart';

// The drawings the AI staff tell their day with (data/ai_story.dart says
// which), each of something from their own work, 320 by 190. The same ones as
// the web's frontend/src/components/AiScenes.jsx.
const _blue = Color(0xFF3D7FD6), _light = Color(0xFF6EA3E6), _pale = Color(0xFFE6EDF7), _ink = Color(0xFF1E293B), _soft = Color(0xFF8A93A3), _amber = Color(0xFFF0A02B), _red = Color(0xFFD4513B);

// live: its pieces spring up one after another
class AiScene extends StatefulWidget {
  const AiScene(this.slide, {super.key, this.live = false});
  final AiSlide slide;
  final bool live;

  @override
  State<AiScene> createState() => _AiSceneState();
}

class _AiSceneState extends State<AiScene> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800), value: widget.live ? 0 : 1);

  @override
  void initState() {
    super.initState();
    if (widget.live) c.forward();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(aspectRatio: 320 / 190, child: RepaintBoundary(child: CustomPaint(painter: _ScenePainter(widget.slide, c)))),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.slide, this.time) : super(repaint: time);
  final AiSlide slide;
  final Animation<double> time;
  late Canvas g;

  @override
  bool shouldRepaint(_ScenePainter old) => old.slide != slide;

  @override
  void paint(Canvas canvas, Size size) {
    g = canvas;
    g.save();
    g.scale(size.width / 320);
    switch (slide.scene) {
      case 'chats':
        _chats(slide.data as num);
      case 'desks':
        _desks((slide.data as num).toInt());
      case 'coins':
        _coins(slide.data as List<DbRow>);
      case 'windows':
        _windows(slide.data as num);
      case 'arrivals':
        final (:came, :late) = slide.data as ({List<int> came, int late});
        _arrivals(came, late);
      case 'shelf':
        _shelf(slide.data as num);
      case 'door':
        _door((slide.data as num).toInt());
      case 'seats':
        _seats(slide.data as List<DbRow>);
      case 'falls':
        _falls(slide.data as List<DbRow>);
      case 'register':
        _register(slide.data as List<DbRow>);
      case 'road':
        _road(slide.data as List<({String on, String name, String? what})>);
      case 'bus':
        _bus(slide.data as num);
      case 'funnel':
        _funnel(slide.data as List<(String, num)>);
    }
    g.restore();
  }

  // Draws one piece in its turn, growing from the middle of its foot
  void _piece(num turn, double x, double y, VoidCallback draw) {
    final ms = time.value * 2800 - 250 - turn * 38;
    if (time.value >= 1) return draw();
    if (ms <= 0) return;
    final t = Curves.easeOutBack.transform(math.min(1, ms / 420));
    g.save();
    g.translate(x, y);
    g.scale(t);
    g.translate(-x, -y);
    draw();
    g.restore();
  }

  Paint _fill(Color c) => Paint()..color = c;
  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  void _box(double x, double y, double w, double h, double r, Paint p) => g.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
  void _dot(double x, double y, double r, Paint p) => g.drawCircle(Offset(x, y), r, p);

  void _dashed(Path path, Paint p, double on, double off) {
    for (final m in path.computeMetrics()) {
      for (var at = 0.0; at < m.length; at += on + off) {
        g.drawPath(m.extractPath(at, math.min(m.length, at + on)), p);
      }
    }
  }

  // y: the line the letters stand on. side: -1 to the left of x, 0 around it,
  // 1 to the right
  void _word(String s, double x, double y, {double size = 11.5, Color color = _soft, FontWeight weight = FontWeight.w500, int side = 0, String bold = '', Color? halo}) {
    TextPainter make(Paint? outline) => TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        style: TextStyle(fontFamily: 'Montserrat', fontSize: size, fontWeight: weight, color: outline == null ? color : null, foreground: outline),
        children: [if (bold.isNotEmpty) TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: s)],
      ),
    )..layout();
    final p = make(null), at = Offset(side == 0 ? x - p.width / 2 : side < 0 ? x - p.width : x, y - p.computeDistanceToActualBaseline(TextBaseline.alphabetic));
    if (halo != null) make(_line(halo, 4)).paint(g, at);
    p.paint(g, at);
  }

  String _letter(Object? day) => DateFormat('EEEEE', 'en_IN').format(DateTime.parse('$day'));

  // Messages on a wall: answered ones ticked, the others still open
  void _chats(num open) {
    final done = 20 - math.min(20, open.ceil());
    for (var i = 0; i < 20; i++) {
      final x = 25.0 + i % 5 * 56, y = 12.0 + i ~/ 5 * 44, ok = i < done;
      _piece(i, x + 23, y + 35, () {
        final bubble = Path.combine(
          PathOperation.union,
          Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 46, 28), const Radius.circular(8))),
          Path()..addPolygon([Offset(x + 9, y + 27), Offset(x + 18, y + 27), Offset(x + 9, y + 35)], true),
        );
        g.drawPath(bubble, _fill(ok ? _blue : const Color(0xFFFFF6E6)));
        if (ok) {
          g.drawPath(Path()..addPolygon([Offset(x + 16, y + 14), Offset(x + 21, y + 19), Offset(x + 30, y + 9)], false), _line(Colors.white, 2.6));
        } else {
          g.drawPath(bubble, _line(_amber, 1.6));
          for (final dx in const [14, 23, 32]) {
            _dot(x + dx, y + 14, 2.3, _fill(_amber));
          }
        }
      });
    }
  }

  // A classroom from the front: the empty places are those who are away
  void _desks(int away) {
    final gone = const [11, 3, 17, 8, 20, 5, 14, 1, 22, 9, 18, 6].take(math.min(12, away)).toSet();
    for (var i = 0; i < 24; i++) {
      final x = 20.0 + i % 8 * 36, y = 14.0 + i ~/ 8 * 60, out = gone.contains(i);
      _piece(i, x + 14, y + 38, () {
        if (out) {
          _dashed(Path()..addOval(Rect.fromCircle(center: Offset(x + 14, y + 11), radius: 9)), _line(_amber, 1.8)..strokeCap = StrokeCap.butt, 3.5, 3.5);
        } else {
          _dot(x + 14, y + 10, 9, _fill(_blue));
          g.drawPath(
            Path()
              ..moveTo(x + 2, y + 34)
              ..cubicTo(x + 2, y + 25, x + 7, y + 21, x + 14, y + 21)
              ..cubicTo(x + 21, y + 21, x + 26, y + 25, x + 26, y + 34)
              ..close(),
            _fill(_blue),
          );
        }
        _box(x - 1, y + 30, 30, 8, 3, _fill(out ? const Color(0xFFFBE3BB) : const Color(0xFFC9D6EA)));
      });
    }
  }

  // A week of coins, a pile for each day
  void _coins(List<DbRow> week) {
    final top = week.fold<num>(1, (a, d) => math.max(a, d['n'] as num));
    for (final (i, d) in week.indexed) {
      final x = 34.0 + i * 42, n = d['n'] as num, high = n > 0 ? math.max(1, (12 * n / top).round()) : 0;
      g.drawOval(Rect.fromCenter(center: Offset(x, 161), width: 34, height: 10), _fill(_pale));
      for (var k = 0; k < high; k++) {
        final y = 150.0 - k * 11;
        _piece(i * 2 + k, x, y + 13, () {
          g.drawPath(
            Path()
              ..moveTo(x - 16, y)
              ..lineTo(x - 16, y + 7)
              ..arcToPoint(Offset(x + 16, y + 7), radius: const Radius.elliptical(16, 5.5), clockwise: false)
              ..lineTo(x + 16, y)
              ..close(),
            _fill(const Color(0xFFDD962A)),
          );
          g.drawOval(Rect.fromCenter(center: Offset(x, y), width: 32, height: 11), _fill(const Color(0xFFF8C64E)));
          g.drawOval(Rect.fromCenter(center: Offset(x, y), width: 21, height: 6.6), _line(const Color(0xFFE2A233), 1.2));
        });
      }
      _word(_letter(d['day']), x, 184, color: i == 5 ? _ink : _soft, weight: i == 5 ? FontWeight.w700 : FontWeight.w500);
    }
  }

  // Homes at night: a window is lit for the families with nothing overdue
  void _windows(num lit) {
    final on = lit < 1 ? math.min(61, (62 * lit).round()) : 62;
    // Dark ones spread about rather than in a block
    final order = [for (var i = 0; i < 62; i++) i]..sort((a, b) => (a * 37 + 11) % 67 - (b * 37 + 11) % 67);
    final bright = order.take(on).toSet();
    _box(8, 4, 304, 176, 18, _fill(const Color(0xFF18233B)));
    _dot(284, 30, 11, _fill(const Color(0xFFF4E3B0)));
    _dot(279, 27, 10, _fill(const Color(0xFF18233B)));
    for (final (x, y, w, c) in const [(26.0, 62.0, 4, Color(0xFF2C3A5A)), (104.0, 34.0, 6, Color(0xFF33446B)), (216.0, 52.0, 4, Color(0xFF2C3A5A))]) {
      _box(x, y, w * 17 + 8, 180 - y, 5, _fill(c));
    }
    for (var i = 0; i < 62; i++) {
      final (x, y, w, from) = i < 16 ? (32.0, 70.0, 4, 0) : i < 46 ? (110.0, 43.0, 6, 16) : (222.0, 60.0, 4, 46);
      final k = i - from, px = x + k % w * 17, py = y + k ~/ w * 26;
      _box(px, py, 11, 15, 2, _fill(const Color(0xFF1C2741)));
      if (bright.contains(i)) _piece(4 + i % 16, px + 5.5, py + 15, () => _box(px, py, 11, 15, 2, _fill(const Color(0xFFFFD56B))));
    }
  }

  // Everyone along the time they came, and the line they should have come by
  void _arrivals(List<int> came, int late) {
    final first = came.fold(late - 15, math.min), last = came.fold(late + 15, math.max);
    double x(int m) => 18 + 284 * (m - first) / (last - first);
    String hour(int m) => '${m ~/ 60 % 12 == 0 ? 12 : m ~/ 60 % 12}:${'${m % 60}'.padLeft(2, '0')}';
    final line = x(late), r = came.length > 40 ? 5.0 : 7.0, step = 2 * r + 2, piles = <double, int>{};
    _box(line, 6, 320 - line, 150, 10, _fill(const Color(0xFFFDF3E0)));
    _box(0, 156, 320, 6, 3, _fill(_pale));
    for (final (i, m) in ([...came]..sort()).take(80).indexed) {
      final on = m <= late;
      // The pile never stands across the line
      final pile = ((x(m) - line - r) / step).round() * step;
      final px = (line + (on ? math.min(pile, -step) + r : math.max(pile, 0.0) + r + 2)).clamp(r, 320 - r);
      final up = piles[px] = (piles[px] ?? -1) + 1, y = 156 - r - 1 - up * (2 * r + 1.5);
      _piece(i, px, y + r, () => _dot(px, y, r, _fill(on ? _blue : _amber)));
    }
    g.drawLine(Offset(line, 6), Offset(line, 162), _line(_ink, 2.5));
    _word(hour(late), line, 181, color: _ink, weight: FontWeight.w700);
    if (line > 60) _word(hour(first), 2, 181, side: 1);
    if (line < 260) _word(hour(last), 318, 181, side: -1);
  }

  // Files on two shelves: outlines are the ones still missing
  void _shelf(num lit) {
    final on = math.min(lit < 1 ? 27 : 28, (28 * lit).round());
    for (final y in const [88.0, 180.0]) {
      _box(14, y, 292, 7, 3.5, _fill(const Color(0xFFCFD8E6)));
    }
    for (var i = 0; i < 28; i++) {
      final high = 54.0 + i * 7 % 5 * 5, base = i < 14 ? 87.0 : 179.0, x = 22.5 + i % 14 * 20;
      _piece(i * 0.7, x + 7.5, base, () {
        if (i < on) {
          _box(x, base - high, 15, high, 3.5, _fill(const [_blue, _light, Color(0xFF2B61AD), Color(0xFF9CC0EF)][i * 3 % 4]));
          _box(x + 3.5, base - high + 10, 8, 12, 1.5, _fill(const Color(0xD9FFFFFF)));
        } else {
          _dashed(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, base - high, 15, high), const Radius.circular(3.5))), _line(const Color(0xFFC2CBD8), 1.4)..strokeCap = StrokeCap.butt, 3.5, 3);
        }
      });
    }
  }

  // Families on their way to the school's gate
  void _door(int n) {
    _box(0, 158, 320, 6, 3, _fill(_pale));
    g.drawPath(Path()..addPolygon(const [Offset(214, 158), Offset(214, 74), Offset(260, 40), Offset(306, 74), Offset(306, 158)], true), _fill(const Color(0xFFCFDCF0)));
    g.drawPath(Path()..addPolygon(const [Offset(206, 78), Offset(260, 36), Offset(314, 78)], false), _line(_blue, 8));
    Path arch(double x, double y, double w, double rx, double ry) => Path()
      ..moveTo(x, 158)
      ..lineTo(x, y)
      ..arcToPoint(Offset(x + w, y), radius: Radius.elliptical(rx, ry))
      ..lineTo(x + w, 158)
      ..close();
    g.drawPath(arch(244, 118, 32, 16, 16), _fill(_ink));
    _dot(260, 78, 10, _fill(Colors.white));
    g.drawPath(Path()..addPolygon(const [Offset(260, 72), Offset(260, 78), Offset(264, 81)], false), _line(_ink, 2));
    for (var i = 0; i < math.min(6, n); i++) {
      final x = 188.0 - i * 34, c = _fill(i.isOdd ? _light : _blue);
      _piece(3 + i * 2, x - 5, 158, () {
        _dot(x, 108, 8, c);
        g.drawPath(arch(x - 9, 131, 18, 9, 11), c);
        _dot(x - 13, 131, 5.5, _fill(_amber));
        g.drawPath(arch(x - 19, 145, 12, 6, 7), _fill(_amber));
      });
    }
  }

  // A row of chairs for each class, the emptiest first
  void _seats(List<DbRow> classes) {
    double full(DbRow c) => (c['n'] as num) / (c['of'] as num);
    final rows = ([...classes]..sort((a, b) => full(a).compareTo(full(b)))).take(5).toList();
    for (final (k, c) in rows.indexed) {
      final y = 5 + (k + 0.5) * 180 / rows.length, name = '${c['name']}', on = full(c) >= 1 ? 11 : math.min(10, (11 * full(c)).round());
      _word(name.length > 11 ? '${name.substring(0, 10)}…' : name, 8, y + 4, side: 1, color: _ink);
      for (var i = 0; i < 11; i++) {
        final x = 82 + i * 16.5;
        _piece(k * 3 + i, x + 6.5, y + 12, () {
          final p = _fill(i < on ? _blue : const Color(0xFFD3DEEE));
          g.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(x, y - 10, 13, 11), topLeft: const Radius.circular(2), topRight: const Radius.circular(2)), p);
          g.drawRect(Rect.fromLTWH(x - 1, y + 3, 15, 3.5), p);
          g.drawRect(Rect.fromLTWH(x + 1, y + 6, 2.5, 5.5), p);
          g.drawRect(Rect.fromLTWH(x + 9.5, y + 6, 2.5, 5.5), p);
        });
      }
      _word('${c['n']}/${c['of']}', 314, y + 4, side: -1);
    }
  }

  // From the exam before to the last one, a line for each child
  void _falls(List<DbRow> falls) {
    final ends = [...falls]..sort((a, b) => (b['now'] as num).compareTo(a['now'] as num));
    if (ends.isEmpty) return;
    final top = ends.map((f) => f['was'] as num).reduce(math.max), low = ends.last['now'] as num;
    double y(Object? v) => 18 + 150 * (top - (v as num)) / math.max(1, top - low);
    // Names keep clear of each other
    final names = <double>[];
    for (final f in ends) {
      names.add(names.isEmpty ? y(f['now']) : math.max(y(f['now']), names.last + 17));
    }
    final over = math.max(0.0, names.last - 178);
    for (final (i, f) in ends.indexed) {
      final a = y(f['was']), b = y(f['now']), c = i.isOdd ? _light : _blue, name = '${f['name']}';
      _piece(i * 3, 46, a, () {
        g.drawPath(
          Path()
            ..moveTo(46, a)
            ..cubicTo(110, a, 120, b, 178, b),
          _line(c, 3.5),
        );
        _dot(46, a, 5, _fill(Colors.white));
        _dot(46, a, 5, _line(c, 3));
        _dot(178, b, 6, _fill(_amber));
        if (ends.indexWhere((e) => (y(e['was']) - a).abs() < 13) == i) _word('${f['was']}', 34, a + 4, side: -1);
        _word(' ${name.length > 15 ? '${name.substring(0, 14)}…' : name}', 194, names[i] - over * i / math.max(1, ends.length - 1) + 4, side: 1, color: _ink, bold: '${f['now']}%');
      });
    }
  }

  // The class register: a column for each day, filled as far as the class was
  void _register(List<DbRow> days) {
    final w = 300 / days.length;
    for (final (k, d) in days.indexed) {
      final on = (10 * (d['n'] as num) / math.max(1, d['of'] as num)).round(), last = k == days.length - 1, x = 10 + k * w + (w - 34) / 2;
      for (var i = 0; i < 10; i++) {
        final y = 148 - i * 15.5;
        _piece(k * 2 + i, x + 17, y + 12, () => _box(x, y, 34, 12, 4, _fill(i < on ? (last ? _blue : const Color(0xFFA9C5EC)) : const Color(0xFFEEF1F5))));
      }
      _word(_letter(d['day']), x + 17, 180, color: last ? _ink : _soft, weight: last ? FontWeight.w700 : FontWeight.w500);
    }
  }

  // A road with a sign for each paper, in the order they run out
  void _road(List<({String on, String name, String? what})> ends) {
    List<String> lines(String name) {
      final out = [''];
      for (final word in name.split(' ')) {
        if (out.last.isNotEmpty && out.last.length + word.length + 1 > 12) {
          out.add(word);
        } else {
          out.last = '${out.last} $word'.trim();
        }
      }
      return out.take(2).toList();
    }

    final w = 320 / ends.length, now = DateTime.now();
    _box(0, 146, 320, 34, 10, _fill(const Color(0xFF38445A)));
    _dashed(
      Path()
        ..moveTo(10, 163)
        ..lineTo(310, 163),
      _line(Colors.white, 3),
      16,
      13,
    );
    for (final (i, e) in ends.indexed) {
      final x = w * (i + 0.5), until = DateTime.parse(e.on), left = DateTime.utc(until.year, until.month, until.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
      final words = lines(e.what ?? e.name), wide = math.min(76.0, w - 6);
      const white = Colors.white, bold = FontWeight.w600;
      _piece(2 + i * 4, x, 150, () {
        _box(x - 2.5, 86, 5, 64, 2.5, _fill(const Color(0xFF9AA5B6)));
        _box(x - wide / 2, 14, wide, 76, 12, _fill(left < 0 ? _red : left <= 30 ? _amber : _blue));
        _word(left < 0 ? 'Ended' : '$left', x, 42, size: 19, color: white, weight: FontWeight.w700);
        if (left >= 0) _word(left == 1 ? 'day' : 'days', x, 54, size: 9.5, color: white, weight: bold);
        for (final (k, t) in words.indexed) {
          _word(t, x, (words.length > 1 ? 68 : 74) + k * 12, size: 9.5, color: white, weight: bold);
        }
        if (e.what != null) _word(e.name, x, 106, color: _ink, halo: white);
      });
    }
  }

  // The buses as one, from above, its seats filling up
  void _bus(num lit) {
    final on = math.min(48, (48 * lit).round());
    for (final x in const [46.0, 230.0]) {
      for (final y in const [24.0, 160.0]) {
        _box(x, y, 32, 10, 5, _fill(_ink));
      }
    }
    _box(4, 29, 312, 136, 26, _fill(const Color(0xFFF7C443)));
    _box(13, 38, 294, 118, 18, _fill(const Color(0xFFFFFAF0)));
    g.drawPath(
      Path()
        ..moveTo(288, 46)
        ..quadraticBezierTo(299, 54, 299, 72)
        ..lineTo(299, 122)
        ..quadraticBezierTo(299, 140, 288, 148)
        ..close(),
      _fill(const Color(0xFFBCD7F2)),
    );
    _dot(273, 68, 8, _line(_ink, 3));
    for (var i = 0; i < 48; i++) {
      final col = i ~/ 4, row = i % 4, x = 22 + col * 19.5, y = 46.0 + row * 23 + (row > 1 ? 12 : 0);
      _piece(col * 1.6 + row * 0.4, x + 7.5, y + 18, () => _box(x, y, 15, 18, 5, _fill(i < on ? _blue : const Color(0xFFDFE6F0))));
    }
    if (lit > 1) {
      for (var i = 0; i < math.min(12, (48 * (lit - 1)).ceil()); i++) {
        _piece(20 + i, 30 + i * 19.5, 101, () => _dot(30 + i * 19.5, 97, 4.5, _fill(_amber)));
      }
    }
  }

  // The funnel, a step for each stage a family reaches
  void _funnel(List<(String, num)> steps) {
    final top = math.max(1, steps.first.$2), wide = [for (final (_, n) in steps) 44 + 146 * math.sqrt(n / top)];
    for (final (i, (name, n)) in steps.indexed) {
      final a = wide[i] / 2, b = (i + 1 < wide.length ? wide[i + 1] : wide[i] * 0.86) / 2, y = 4.0 + i * 46;
      _piece(i * 4, 104, y + 42, () {
        g.drawPath(
          Path()
            ..moveTo(104 - a, y + 6)
            ..quadraticBezierTo(104 - a, y, 110 - a, y)
            ..lineTo(98 + a, y)
            ..quadraticBezierTo(104 + a, y, 104 + a, y + 6)
            ..lineTo(104 + b, y + 36)
            ..quadraticBezierTo(103 + b, y + 42, 97 + b, y + 42)
            ..lineTo(111 - b, y + 42)
            ..quadraticBezierTo(105 - b, y + 42, 104 - b, y + 36)
            ..close(),
          _fill(const [Color(0xFFA9C8F0), _light, _blue, Color(0xFF2A5CA6)][i % 4]),
        );
        _word(NumberFormat.decimalPattern('en_IN').format(n), 104, y + 27, size: 15, color: i > 0 ? Colors.white : _ink, weight: FontWeight.w700);
        _word(name, 222, y + 26, size: 13.5, color: _ink, side: 1);
      });
    }
  }
}
