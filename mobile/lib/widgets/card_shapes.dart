import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/home_facts.dart';
import '../theme.dart';

// A card's colours: the wash behind it, ink on it, and the colour of what's
// drawn (data/card_looks.dart names them).
typedef Hue = ({Color wash, Color deep, Color main});
const hues = <String, Hue>{
  'sea': (wash: Color(0xFFD9F1E8), deep: Color(0xFF1F6A58), main: Color(0xFF41A690)),
  'sky': (wash: Color(0xFFDEEDFF), deep: Color(0xFF2F5F93), main: Color(0xFF69A4E0)),
  'clay': (wash: Color(0xFFFBE4D6), deep: Color(0xFF9A4B28), main: Color(0xFFEF7F5A)),
  'rose': (wash: Color(0xFFFFE2E4), deep: Color(0xFFA23D55), main: Color(0xFFEE8096)),
  'sun': (wash: Color(0xFFFFF0C9), deep: Color(0xFF855610), main: Color(0xFFF5B53F)),
  'iris': (wash: Color(0xFFEAE4FE), deep: Color(0xFF5C4C92), main: Color(0xFF9A8BE8)),
  'leaf': (wash: Color(0xFFE5EFD6), deep: Color(0xFF45652F), main: Color(0xFF86AD5C)),
  'ash': (wash: Color(0xFFE6EBF2), deep: Color(0xFF435873), main: Color(0xFF7D90A8)),
};

const _empty = Color(0xFFE6E9EA);
const _coin = Color(0xFFFFC14A), _coinEdge = Color(0xFFD98D22), _coral = Color(0xFFEF7F5A);
const _small = TextStyle(fontSize: 12.5, height: 1.3, color: C.text2);
const _bold = TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600, color: C.text);

// A face for a line about someone, and what to say under their name.
typedef Who = ({Widget photo, String sub})? Function(String id);

// A fact's lines and chart, drawn in the shape that suits what the card is
// about: seats as chairs, payments as receipts, people as faces. Null when
// there is nothing to draw.
Widget? cardShape(String shape, Fact f, Hue hue, {VoidCallback? Function(FactRow r)? open, Who? who}) {
  final rows = f.rows, art = f.art;
  final shares = rows.where((r) => r.share != null).toList();
  VoidCallback? tap(FactRow r) => open?.call(r);
  Widget lines() => _Lines(rows, tap);
  switch (shape) {
    case 'faces' when rows.isNotEmpty:
      return _Even(min: 100, gap: 10, children: [for (final (i, r) in rows.indexed) _Face(r, i, who: who, onTap: tap(r))]);
    case 'slots' when rows.isNotEmpty:
      return _Even(min: 82, gap: 7, children: [for (final r in rows) _Block(_bare(r.label), r.value, color: hue.wash.withValues(alpha: .62), ink: hue.deep)]);
    case 'tiles' when rows.isNotEmpty:
      const heat = {Tone.soft: Color(0xFFFFE9B8), Tone.good: Color(0xFFD5F0E2), Tone.mid: Color(0xFFFFD6A6), Tone.low: Color(0xFFF8B198)};
      return _Even(min: 88, gap: 7, children: [for (final r in rows) _Block(r.value, r.label, color: heat[r.tone] ?? hue.wash)]);
    case 'tags' when rows.isNotEmpty:
      return _Even(min: 88, gap: 7, children: [for (final r in rows) ClipPath(clipper: const _TagClip(), child: _Block(r.value, r.label, color: hue.main.withValues(alpha: .17), left: 20, radius: 0))]);
    case 'slips' || 'void' when rows.isNotEmpty:
      return _Even(min: 96, gap: 8, children: [
        for (final r in rows)
          ClipPath(clipper: const _SlipClip(), child: _Block(r.label.split(': ').last, r.value, flip: true, color: shape == 'void' ? const Color(0xFFFDEBE4) : const Color(0xFFEEF1F5), radius: 5, bottom: 13, strike: shape == 'void')),
      ]);
    case 'notes' when rows.isNotEmpty:
      const paper = [Color(0xFFFFE8A6), Color(0xFFCFE6FF), Color(0xFFFFD3CC)];
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _Even(min: 88, gap: 9, children: [
          for (final (i, r) in rows.indexed) Transform.rotate(angle: i.isOdd ? .017 : -.022, child: _Block(r.label, r.value, color: paper[i % 3], radius: 5, shadow: true)),
        ]),
      );
    case 'leaf' when rows.isNotEmpty:
      return _Even(min: 122, gap: 10, children: [for (final r in rows) _Leaf(r, hue, tap(r))]);
    case 'coins' when art is BarsArt && art.labels != null:
      final top = art.values.fold<num>(1, math.max);
      return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, v) in art.values.indexed)
          Expanded(child: Column(children: [CustomPaint(size: const Size(34, 40), painter: _Coins(v <= 0 ? 0 : math.max(1, (v / top * 5).round()))), const SizedBox(height: 3), _label(art.labels![i], i == art.on)])),
      ]);
    case 'bars' when art is BarsArt && art.labels != null:
      return _bars(art.values, art.labels!, art.on, hue);
    case 'bars' when shares.isNotEmpty:
      return _bars([for (final r in shares) r.share!], [for (final r in shares) '${r.label} ${r.value}'], null, hue);
    case 'podium' when shares.isNotEmpty:
      const medals = [Color(0xFFF5B53F), Color(0xFF9CC0EA), Color(0xFFF4A182)];
      final top = shares.map((r) => r.share!).reduce(math.max);
      return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, r) in shares.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(children: [
              Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small),
              const SizedBox(height: 4),
              Container(
                height: 24 + 20 * (top == 0 ? 0 : (r.share! / top)),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: medals[i % 3], borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(3))),
                child: Text(r.value, style: _bold.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ],
      ]);
    case 'books' when shares.isNotEmpty:
      return _Bars3(shares, [hue.main, const Color(0xFF69A4E0), const Color(0xFF41A690)]);
    case 'compare' when shares.isNotEmpty:
      final now = art is RingArt && shares.length < 2 ? row('Last 30 days', f.value ?? '', share: art.share) : null;
      return _Bars3([?now, ...shares], [hue.main, hue.main.withValues(alpha: .45)]);
    case 'beads' when shares.isNotEmpty:
      return _Beads(shares);
    case 'fill' when shares.isNotEmpty:
      return Column(children: [for (final (i, r) in shares.indexed) ...[if (i > 0) const SizedBox(height: 5), _Fill(r, hue)]]);
    case 'goals' when shares.isNotEmpty:
      return Column(children: [for (final (i, r) in shares.indexed) ...[if (i > 0) const SizedBox(height: 12), _Goal(r, [hue.main, const Color(0xFF9A8BE8), const Color(0xFFF5B53F)][i % 3], tap(r))]]);
    case 'dots' || 'chairs':
      final m = RegExp(r'^(\d+) of (\d+)').firstMatch('${f.value} ${f.text}');
      if (m == null) return null;
      final all = int.parse(m[2]!), most = shape == 'chairs' ? 32 : 30;
      if (all == 0) return null;
      final n = math.min(all, most), on = int.parse(m[1]!);
      // Never none when there are some, nor all when there aren't
      final lit = on <= 0 ? 0 : (on >= all ? n : (on / all * n).round().clamp(1, math.max(1, n - 1)));
      return Wrap(spacing: shape == 'chairs' ? 6 : 5, runSpacing: shape == 'chairs' ? 6 : 5, children: [
        for (var i = 0; i < n; i++) shape == 'chairs' ? CustomPaint(size: const Size(15, 21), painter: _Chair(i < lit ? hue.main : const Color(0xFFDFE3E5))) : _Dot(i < lit ? hue.main : null),
      ]);
    case 'heat' when art is HeatArt:
      final top = art.values.fold<num>(1, math.max);
      return LayoutBuilder(builder: (_, box) {
        const gap = 4.0, across = 16;
        final w = (box.maxWidth - gap * (across - 1)) / across;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final v in art.values) Container(width: w, height: 18, decoration: BoxDecoration(color: v <= 0 ? const Color(0xFFECEEED) : hue.main.withValues(alpha: .25 + .75 * (v / top)), borderRadius: BorderRadius.circular(5))),
        ]);
      });
    case 'swing' when rows.length > 1:
      return _Swing(rows[0], rows[1]);
    case 'funnel' when rows.isNotEmpty:
      return Row(children: [
        for (final (i, r) in rows.indexed)
          Expanded(
            child: ClipPath(
              clipper: _StepClip(first: i == 0),
              child: _Block(r.value, r.label, color: Color.lerp(hue.wash, hue.main, i / rows.length)!, left: i == 0 ? 11 : 17, radius: 0, ink: C.text),
            ),
          ),
      ]);
    case 'buses' when art is BusesArt && art.total > 0:
      final n = math.min(6, art.total), ok = math.min(n, (art.ok / art.total * n).ceil());
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (var i = 0; i < n; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ColorFiltered(
                colorFilter: i < ok ? const ColorFilter.mode(Colors.transparent, BlendMode.dst) : const ColorFilter.matrix([.21, .72, .07, 0, 60, .21, .72, .07, 0, 60, .21, .72, .07, 0, 60, 0, 0, 0, .5, 0]),
                child: Image.asset('assets/icons/school-bus.webp', width: 34, height: 34),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        _Key(rows, hue),
      ]);
    case 'key' when rows.isNotEmpty:
      return _Key(rows, hue);
    case 'route' when art is StepsArt && art.total > 1:
      return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: CustomPaint(size: const Size(double.infinity, 14), painter: _Route(art.on, art.total, hue.deep)));
    case 'split' when art is SplitArt && art.parts.any((p) => p.$1 > 0):
      final parts = art.parts.where((p) => p.$1 > 0).toList(), sum = parts.fold<num>(0, (t, p) => t + p.$1);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (final (i, p) in parts.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(flex: math.max(20, (p.$1 / sum * 1000).round()), child: Container(height: 12, decoration: BoxDecoration(color: partColor(p.$2, hue), borderRadius: BorderRadius.circular(4)))),
          ],
        ]),
        if (rows.isNotEmpty) ...[const SizedBox(height: 9), _Key(rows, hue)],
      ]);
  }
  return rows.isEmpty ? null : lines();
}

// A part's colour on a card: its own hue for the main one.
Color partColor(Tone t, Hue hue) => switch (t) {
  Tone.brand => hue.main,
  Tone.soft => const Color(0xFFB4C2D4),
  Tone.good => const Color(0xFF41A690),
  Tone.mid => hue.main == const Color(0xFFF5B53F) ? const Color(0xFF69A4E0) : const Color(0xFFF5B53F),
  Tone.low => const Color(0xFFE8735C),
};

// "2. Maths" is Maths in a row that's already in order
String _bare(String label) => label.replaceFirst(RegExp(r'^\d+\. '), '');

Widget _label(String text, bool on) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.3, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? C.text : C.text2));

Widget _bars(List<num> values, List<String> labels, int? on, Hue hue) {
  final top = values.fold<num>(values.every((v) => v <= 1) ? 0.01 : 1, math.max);
  return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
    for (final (i, v) in values.indexed) ...[
      if (i > 0) const SizedBox(width: 7),
      Expanded(
        child: Column(children: [
          Container(height: 4 + 34 * (v / top), decoration: BoxDecoration(color: v <= 0 ? _empty : (on == null || i == on ? hue.main : hue.main.withValues(alpha: .34)), borderRadius: BorderRadius.circular(6))),
          const SizedBox(height: 4),
          _label(labels[i], i == on),
        ]),
      ),
    ],
  ]);
}

// As many as fit side by side, all the same width and height.
class _Even extends StatelessWidget {
  const _Even({required this.min, required this.gap, required this.children});
  final double min, gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final wide = min * MediaQuery.textScalerOf(context).scale(10) / 10;
    final n = ((box.maxWidth + gap) / (wide + gap)).floor().clamp(1, children.length);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < n; i++) ...[if (i > 0) SizedBox(width: gap), Expanded(child: children[i])],
    ]);
  });
}

class _Lines extends StatelessWidget {
  const _Lines(this.rows, this.tap);
  final List<FactRow> rows;
  final VoidCallback? Function(FactRow) tap;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final r in rows)
      InkWell(
        onTap: tap(r),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x0F172233)))),
          child: Row(children: [
            Expanded(child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _bold)),
            const SizedBox(width: 12),
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: Text(r.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small)),
          ]),
        ),
      ),
  ]);
}

class _Key extends StatelessWidget {
  const _Key(this.rows, this.hue);
  final List<FactRow> rows;
  final Hue hue;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, runSpacing: 4, children: [
    for (final r in rows)
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: partColor(r.tone ?? Tone.brand, hue), borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Flexible(child: Text.rich(TextSpan(text: '${r.label} ', children: [TextSpan(text: r.value, style: const TextStyle(fontWeight: FontWeight.w600, color: C.text))]), maxLines: 1, overflow: TextOverflow.ellipsis, style: _small)),
      ]),
  ]);
}

// Two short lines on a coloured block.
class _Block extends StatelessWidget {
  const _Block(this.top, this.under, {required this.color, this.ink, this.left = 10, this.bottom = 8, this.radius = 11, this.flip = false, this.strike = false, this.shadow = false});
  final String top, under;
  final Color color;
  final Color? ink;
  final double left, bottom, radius;
  final bool flip, strike, shadow; // flip: the quiet line first

  @override
  Widget build(BuildContext context) {
    final a = Text(top, maxLines: 1, overflow: TextOverflow.ellipsis, style: flip ? _small : _bold.copyWith(color: ink));
    final b = Text(under, maxLines: 1, overflow: TextOverflow.ellipsis, style: flip ? _bold.copyWith(decoration: strike ? TextDecoration.lineThrough : null, decorationColor: const Color(0xFFE4573D), decorationThickness: 2) : _small.copyWith(color: ink?.withValues(alpha: .86)));
    return Container(
      padding: EdgeInsets.fromLTRB(left, 8, 6, bottom),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), boxShadow: shadow ? const [BoxShadow(color: Color(0x33172333), blurRadius: 4, offset: Offset(0, 3), spreadRadius: -2)] : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, if (under.isNotEmpty) b]),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face(this.r, this.i, {this.who, this.onTap});
  final FactRow r;
  final int i;
  final Who? who;
  final VoidCallback? onTap;
  static const _tints = [(Color(0xFFCFEADF), Color(0xFF1F6A58)), (Color(0xFFD6E7FB), Color(0xFF2F5F93)), (Color(0xFFFFE1CF), Color(0xFFA2502F))];

  @override
  Widget build(BuildContext context) {
    // "Asha: Relay" is Asha, for the relay
    final parts = r.label.split(': '), name = parts.first.trim();
    final words = name.split(RegExp(r'\s+'));
    final short = words.length > 1 && RegExp(r'^(mr|mrs|ms|miss|dr|er|smt|shri)\.?$', caseSensitive: false).hasMatch(words.first) ? '${words[0]} ${words[1]}' : words.first;
    final known = r.student == null ? null : who?.call(r.student!);
    final sub = parts.length > 1 ? parts.sublist(1).join(': ') : (r.value.isEmpty ? known?.sub ?? '' : r.value);
    final (back, ink) = _tints[i % 3];
    return InkWell(
      onTap: onTap,
      child: Semantics(
        label: '$name, $sub',
        excludeSemantics: true,
        child: Row(children: [
          known?.photo ?? CircleAvatar(radius: 17, backgroundColor: back, child: Text(words.map((w) => w.isEmpty ? '' : w[0]).take(2).join().toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink))),
          const SizedBox(width: 7),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(short, maxLines: 1, overflow: TextOverflow.ellipsis, style: _bold),
              if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small.copyWith(color: r.phone == null ? null : const Color(0xFFA23D55), fontWeight: r.phone == null ? null : FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// A tear-off calendar page for a line with a date, "28 Dec".
class _Leaf extends StatelessWidget {
  const _Leaf(this.r, this.hue, this.onTap);
  final FactRow r;
  final Hue hue;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = r.value.split(' ');
    final what = r.label.split(' · ');
    return InkWell(
      onTap: onTap,
      child: Row(children: [
        DecoratedBox(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), boxShadow: const [BoxShadow(color: Color(0x2B172333), blurRadius: 4, offset: Offset(0, 1))]),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: MediaQuery.withNoTextScaling(
              child: Column(children: [
                Container(width: 36, height: 17, alignment: Alignment.center, color: hue.deep, child: Text(on.last, style: const TextStyle(fontSize: 11.5, height: 1, fontWeight: FontWeight.w600, color: Colors.white))),
                SizedBox(height: 26, child: Center(child: Text(on.first, style: const TextStyle(fontSize: 16, height: 1, fontWeight: FontWeight.w700, color: C.text)))),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(what.first, maxLines: what.length > 1 ? 1 : 2, overflow: TextOverflow.ellipsis, style: _bold),
            if (what.length > 1) Text(what[1], maxLines: 1, overflow: TextOverflow.ellipsis, style: _small),
          ]),
        ),
      ]),
    );
  }
}

// A label, how far along it is, and the figure.
class _Bars3 extends StatelessWidget {
  const _Bars3(this.rows, this.colors);
  final List<FactRow> rows;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final (i, r) in rows.indexed)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(flex: 7, child: Text(r.label.replaceFirst(RegExp(r' · (Grade|Class) '), ' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: _bold)),
          const SizedBox(width: 8),
          Expanded(flex: 6, child: _bar(r.share!, colors[i % colors.length], 10)),
          SizedBox(width: MediaQuery.textScalerOf(context).scale(44), child: Text(r.value, textAlign: TextAlign.right, maxLines: 1, style: _small)),
        ]),
      ),
  ]);
}

Widget _bar(double share, Color color, double height) => ClipRRect(
  borderRadius: BorderRadius.circular(height / 2),
  child: LinearProgressIndicator(value: share.clamp(0, 1), minHeight: height, color: color, backgroundColor: const Color(0xFFECEFF1)),
);

// An abacus: ten beads a subject.
class _Beads extends StatelessWidget {
  const _Beads(this.rows);
  final List<FactRow> rows;
  static const _colors = [Color(0xFFEF7F5A), Color(0xFF69A4E0), Color(0xFFF5B53F)];

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final (i, r) in rows.indexed)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(children: [
          Expanded(flex: 4, child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _bold)),
          const SizedBox(width: 8),
          Expanded(flex: 7, child: CustomPaint(size: const Size(double.infinity, 13), painter: _BeadRow((r.share! * 10).round().clamp(0, 10), _colors[i % 3]))),
          SizedBox(width: MediaQuery.textScalerOf(context).scale(44), child: Text(r.value, textAlign: TextAlign.right, maxLines: 1, style: _small)),
        ]),
      ),
  ]);
}

class _Fill extends StatelessWidget {
  const _Fill(this.r, this.hue);
  final FactRow r;
  final Hue hue;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(9),
    child: Stack(children: [
      Positioned.fill(child: ColoredBox(color: hue.wash.withValues(alpha: .5))),
      Positioned.fill(child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: r.share!.clamp(.02, 1), child: ColoredBox(color: Color.lerp(hue.wash, hue.main, .3)!))),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Row(children: [Expanded(child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _bold)), const SizedBox(width: 8), Text(r.value, style: _bold)]),
      ),
    ]),
  );
}

// One of the year's goals: what, how far, and out of what.
class _Goal extends StatelessWidget {
  const _Goal(this.r, this.color, this.onTap);
  final FactRow r;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Column(children: [
      Row(children: [
        Text(r.label, style: _bold.copyWith(fontSize: 14)),
        const SizedBox(width: 8),
        Expanded(child: Text(r.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small)),
        Text('${(r.share! * 100).round()}%', style: _bold.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 6),
      _bar(r.share!, color, 10),
    ]),
  );
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(color: color ?? _empty, shape: BoxShape.circle),
    child: color == null ? null : const Icon(Icons.check_rounded, size: 12, color: Colors.white),
  );
}

// Who joined against who left, from the middle out.
class _Swing extends StatelessWidget {
  const _Swing(this.joined, this.left);
  final FactRow joined, left;

  @override
  Widget build(BuildContext context) {
    final a = num.tryParse(joined.value) ?? 0, b = num.tryParse(left.value) ?? 0, top = math.max(1, math.max(a, b));
    Widget bar(num n, Color c) => Flexible(child: FractionallySizedBox(widthFactor: math.max(.05, n / top), child: Container(height: 22, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)))));
    Widget side(FactRow r, num n, Color c) => Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [bar(n, c)]),
        const SizedBox(height: 5),
        Text.rich(TextSpan(text: '${r.value} ', style: _bold, children: [TextSpan(text: r.label.split(' ').first.toLowerCase(), style: _small)])),
      ]),
    );
    return Row(children: [side(joined, a, const Color(0xFF41A690)), const SizedBox(width: 8), side(left, b, _coral)]);
  }
}

class _TagClip extends CustomClipper<Path> {
  const _TagClip();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(10, 0)
    ..lineTo(s.width - 9, 0)
    ..quadraticBezierTo(s.width, 0, s.width, 9)
    ..lineTo(s.width, s.height - 9)
    ..quadraticBezierTo(s.width, s.height, s.width - 9, s.height)
    ..lineTo(10, s.height)
    ..lineTo(0, s.height / 2)
    ..close();
  @override
  bool shouldReclip(_TagClip old) => false;
}

// A receipt, torn along its foot.
class _SlipClip extends CustomClipper<Path> {
  const _SlipClip();
  @override
  Path getClip(Size s) {
    final n = math.max(1, (s.width / 9).round()), w = s.width / n;
    final p = Path()..lineTo(s.width, 0)..lineTo(s.width, s.height);
    for (var i = n; i > 0; i--) {
      p..lineTo(w * (i - .5), s.height - 5)..lineTo(w * (i - 1), s.height);
    }
    return p..close();
  }
  @override
  bool shouldReclip(_SlipClip old) => false;
}

class _StepClip extends CustomClipper<Path> {
  const _StepClip({required this.first});
  final bool first;
  @override
  Path getClip(Size s) {
    final p = Path()..lineTo(s.width - 12, 0)..lineTo(s.width - 3, s.height / 2)..lineTo(s.width - 12, s.height)..lineTo(0, s.height);
    if (!first) p.lineTo(9, s.height / 2);
    return p..close();
  }
  @override
  bool shouldReclip(_StepClip old) => old.first != first;
}

class _Coins extends CustomPainter {
  const _Coins(this.n);
  final int n;
  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    if (n == 0) return canvas.drawLine(Offset(x - 9, size.height - 4), Offset(x + 9, size.height - 4), Paint()..color = const Color(0xFFD5D8DA)..strokeWidth = 2..strokeCap = StrokeCap.round);
    for (var i = 0; i < n; i++) {
      final y = size.height - 6 - i * 6.0;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y + 2), width: 28, height: 9), Paint()..color = _coinEdge);
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 28, height: 9), Paint()..color = i.isOdd ? const Color(0xFFFFD46F) : _coin);
    }
  }
  @override
  bool shouldRepaint(_Coins old) => old.n != n;
}

class _Chair extends CustomPainter {
  const _Chair(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final fill = Paint()..color = color;
    canvas.drawRRect(RRect.fromLTRBR(1, 0, s.width - 1, 9, const Radius.circular(2.6)), fill);
    canvas.drawRRect(RRect.fromLTRBR(0, 11, s.width, 15, const Radius.circular(1.6)), fill);
    final leg = Paint()..color = color..strokeWidth = 2;
    canvas.drawLine(const Offset(3, 15), Offset(3, s.height), leg);
    canvas.drawLine(Offset(s.width - 3, 15), Offset(s.width - 3, s.height), leg);
  }
  @override
  bool shouldRepaint(_Chair old) => old.color != color;
}

class _BeadRow extends CustomPainter {
  const _BeadRow(this.on, this.color);
  final int on;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawLine(Offset(0, s.height / 2), Offset(s.width, s.height / 2), Paint()..color = const Color(0xFFCDBCA6)..strokeWidth = 2);
    final w = math.min(17.0, (s.width - 14) / 10 - 1);
    for (var i = 0; i < 10; i++) {
      final x = i < on ? i * (w + 1) : s.width - (10 - i) * (w + 1) + 1;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, w, s.height), const Radius.circular(6)), Paint()..color = i < on ? color : _empty);
    }
  }
  @override
  bool shouldRepaint(_BeadRow old) => old.on != on || old.color != color;
}

class _Route extends CustomPainter {
  const _Route(this.on, this.total, this.color);
  final int on, total;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    double x(int i) => 7 + (s.width - 14) * i / (total - 1);
    final y = s.height / 2, line = Paint()..strokeWidth = 4..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x(0), y), Offset(x(total - 1), y), line..color = const Color(0xFFE4E8EA));
    if (on > 1) canvas.drawLine(Offset(x(0), y), Offset(x(on - 1), y), line..color = color);
    for (var i = 0; i < total; i++) {
      canvas.drawCircle(Offset(x(i), y), 7, Paint()..color = i < on ? color : const Color(0xFFCFD6DA));
      canvas.drawCircle(Offset(x(i), y), 4, Paint()..color = Colors.white);
    }
  }
  @override
  bool shouldRepaint(_Route old) => old.on != on || old.total != total || old.color != color;
}
