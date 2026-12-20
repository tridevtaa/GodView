import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

// Home's extras for everyone: a strip of what needs them now, above the main
// card, and rings for how far along the day (or year) is, under it.

const _still = bool.fromEnvironment('PREVIEW');

// ---------------------------------------------------------------- alerts ---

// Something waiting on this person: a picture, the words (the first part in
// bold), and where a tap goes.
class AlertItem {
  const AlertItem({required this.pic, required this.bold, this.rest = '', this.urgent = false, required this.onTap});
  final String pic, bold, rest;
  final bool urgent;
  final VoidCallback onTap;
}

// One long card. More than one: they take turns, and a swipe moves along.
class AlertStrip extends StatefulWidget {
  const AlertStrip({super.key, required this.items});
  final List<AlertItem> items;
  static const height = 62.0;

  @override
  State<AlertStrip> createState() => _AlertStripState();
}

class _AlertStripState extends State<AlertStrip> {
  final pages = PageController();
  int at = 0;
  Timer? turn;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(AlertStrip old) {
    super.didUpdateWidget(old);
    if (old.items.length != widget.items.length) {
      if (at >= widget.items.length) at = 0;
      _start();
    }
  }

  void _start() {
    turn?.cancel();
    if (_still || widget.items.length < 2) return;
    turn = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!pages.hasClients) return;
      final next = (at + 1) % widget.items.length;
      pages.animateToPage(next, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    turn?.cancel();
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Container(
      height: AlertStrip.height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white),
        boxShadow: const [BoxShadow(color: Color(0x1F0F172A), blurRadius: 18, offset: Offset(0, 6), spreadRadius: -6)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(children: [
          PageView.builder(
            controller: pages,
            itemCount: items.length,
            onPageChanged: (i) {
              setState(() => at = i);
              _start(); // a swipe restarts the wait
            },
            itemBuilder: (context, i) => _AlertRow(item: items[i], count: items.length > 1 ? '${i + 1}/${items.length}' : null),
          ),
          if (items.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < items.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: i == at ? 14 : 5,
                    height: 5,
                    decoration: BoxDecoration(color: i == at ? C.brand : C.text3.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(3)),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.item, this.count});
  final AlertItem item;
  final String? count;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${item.bold}${item.rest}',
    child: InkWell(
      onTap: item.onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 10, 4),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: item.urgent ? C.dangerSoft : C.brandSoft, borderRadius: BorderRadius.circular(13)),
            alignment: Alignment.center,
            child: Pic(item.pic, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: item.bold, style: TextStyle(fontWeight: FontWeight.w700, color: item.urgent ? C.danger : C.text)),
                TextSpan(text: item.rest, style: const TextStyle(color: C.text2)),
              ]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, height: 1.3),
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: C.brand, size: 22),
        ]),
      ),
    ),
  );
}

// ----------------------------------------------------------------- rings ---

// One ring: how much of something is done ([done] of [total]).
class RingData {
  const RingData({required this.label, required this.done, required this.total, required this.sub, this.onTap, this.center});
  final String label, sub;
  final num done, total;
  final String? center; // in the middle instead of the percent
  final VoidCallback? onTap;
  double get share => total <= 0 ? 0 : (done / total).clamp(0, 1).toDouble();
}

// Up to three rings side by side, filling up as they come in. Null while
// loading; empty shows nothing.
class RingsCard extends StatelessWidget {
  const RingsCard({super.key, required this.rings});
  final List<RingData>? rings;

  @override
  Widget build(BuildContext context) {
    final list = rings;
    if (list != null && list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Tile(
        padding: const EdgeInsets.fromLTRB(8, 18, 8, 16),
        child: list == null
            ? const SizedBox(height: 132, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))))
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final r in list.take(3)) Expanded(child: _RingCell(r))]),
      ),
    );
  }
}

class _RingCell extends StatelessWidget {
  const _RingCell(this.r);
  final RingData r;

  @override
  Widget build(BuildContext context) => Semantics(
    button: r.onTap != null,
    label: '${r.label}: ${r.sub}',
    excludeSemantics: true,
    child: InkWell(
      onTap: r.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: r.share),
            duration: _still ? Duration.zero : const Duration(milliseconds: 1100),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => SizedBox(
              width: 76,
              height: 76,
              child: CustomPaint(
                painter: _RingPainter(v, C.brand, accent.value.light),
                child: Center(
                  child: Text(
                    r.center ?? '${(v * 100).round()}%',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: C.text),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text)),
          const SizedBox(height: 2),
          Text(r.sub, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, height: 1.25, color: C.text3)),
        ]),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.main, this.light);
  final double v;
  final Color main, light;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final rect = Offset.zero & size;
    final box = rect.deflate(stroke / 2);
    canvas.drawArc(box, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = main.withValues(alpha: 0.1));
    if (v <= 0) return;
    final sweep = math.pi * 2 * v;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [light, main, main],
        stops: const [0, 0.6, 1],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(box, -math.pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v || old.main != main;
}
