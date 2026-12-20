import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../screens/notices.dart' show noticeWhen;
import '../data/models.dart';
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
        child: Stack(
          children: [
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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        width: i == at ? 14 : 5,
                        height: 5,
                        decoration: BoxDecoration(color: i == at ? C.brand : C.text3.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(3)),
                      ),
                  ],
                ),
              ),
          ],
        ),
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
        child: Row(
          children: [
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
                TextSpan(
                  children: [
                    TextSpan(
                      text: item.bold,
                      style: TextStyle(fontWeight: FontWeight.w700, color: item.urgent ? C.danger : C.text),
                    ),
                    TextSpan(
                      text: item.rest,
                      style: const TextStyle(color: C.text2),
                    ),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, height: 1.3),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: C.brand, size: 22),
          ],
        ),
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
            ? const SizedBox(
                height: 132,
                child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))),
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final r in list.take(3)) Expanded(child: _RingCell(r))],
              ),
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
        child: Column(
          children: [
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
            Text(
              r.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text),
            ),
            const SizedBox(height: 2),
            Text(
              r.sub,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, height: 1.25, color: C.text3),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.main, this.light, {this.stroke = 8});
  final double v, stroke;
  final Color main, light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final box = rect.deflate(stroke / 2);
    canvas.drawArc(
      box,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = main.withValues(alpha: 0.1),
    );
    if (v <= 0) return;
    final sweep = math.pi * 2 * v;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(startAngle: 0, endAngle: math.pi * 2, colors: [light, main, main], stops: const [0, 0.6, 1], transform: const GradientRotation(-math.pi / 2)).createShader(rect);
    canvas.drawArc(box, -math.pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v || old.main != main;
}

// ------------------------------------------------------------ home cards ---

// A Home card: the picture in a tinted badge, a title, where it leads on the
// right (with a "new" count when there is one), then what it holds.
class HomeCard extends StatelessWidget {
  const HomeCard({super.key, this.pic = '', this.icon, required this.title, required this.child, this.action, this.onTap, this.badge = 0});
  final String pic, title;
  final IconData? icon; // instead of a picture
  final String? action;
  final VoidCallback? onTap;
  final int badge;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Tile(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PicBadge(pic, icon: icon),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
              ),
              if (badge > 0) ...[Pill('$badge new', color: C.danger, soft: C.dangerSoft), const SizedBox(width: 8)],
              if (action != null)
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
                  decoration: BoxDecoration(color: C.brandSoft, borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        action!,
                        style: TextStyle(color: C.brand, fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                      Icon(Icons.chevron_right_rounded, color: C.brand, size: 18),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );
}

// The picture on a soft tile in the school's colour.
class PicBadge extends StatelessWidget {
  const PicBadge(this.pic, {super.key, this.size = 42, this.icon});
  final String pic;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.32),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(C.brand, Colors.white, 0.86)!, Color.lerp(C.brand, Colors.white, 0.95)!]),
      border: Border.all(color: Color.lerp(C.brand, Colors.white, 0.8)!),
    ),
    child: icon != null ? Icon(icon, color: C.brand, size: size * 0.5) : Pic(pic, size: size * 0.66),
  );
}

const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

// A day as a little desk calendar: the month on a coloured strip, the date under it.
class DateBlock extends StatelessWidget {
  const DateBlock(this.iso, {super.key, this.color});
  final String iso;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(iso);
    final c = color ?? C.brand;
    return Container(
      width: 46,
      height: 50,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.border),
        boxShadow: const [BoxShadow(color: Color(0x0F0F172A), blurRadius: 8, offset: Offset(0, 3), spreadRadius: -2)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 16,
            color: c,
            alignment: Alignment.center,
            child: Text(
              d == null ? '' : _months[d.month - 1],
              style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.8),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(d == null ? '' : '${d.day}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1)),
            ),
          ),
        ],
      ),
    );
  }
}

// "Today", "Tomorrow", "In 3 days", then the weekday and date.
String daysAway(String iso, String today) {
  final n = DateTime.parse(iso).difference(DateTime.parse(today)).inDays;
  if (n <= 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  if (n < 7) return 'In $n days';
  final d = DateTime.parse(iso);
  return '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]}, ${d.day} ${_months[d.month - 1][0]}${_months[d.month - 1].substring(1).toLowerCase()}';
}

// Something on the way: an exam, a holiday, a meeting.
class AgendaItem {
  const AgendaItem({required this.date, required this.title, required this.kind, required this.color, this.onTap});
  final String date, title, kind;
  final Color color;
  final VoidCallback? onTap;
}

// The next seven days, today first, with a dot for each thing on a day.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.items, this.onTap});
  final List<AgendaItem> items;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    const letters = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(children: [
        for (var i = 0; i < 7; i++)
          Builder(builder: (context) {
            final d = DateTime(now.year, now.month, now.day + i);
            final on = items.where((it) => it.date == iso(d)).map((it) => it.color).toList();
            final today = i == 0;
            return Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: today ? C.brand : (d.weekday == DateTime.sunday ? C.surface2 : Colors.transparent),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(children: [
                  Text(letters[d.weekday - 1], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: today ? const Color(0xD9FFFFFF) : C.text3)),
                  const SizedBox(height: 3),
                  Text('${d.day}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: today ? Colors.white : C.text)),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 6,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (final c in on.take(3))
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(color: today ? Colors.white : c, shape: BoxShape.circle),
                        ),
                    ]),
                  ),
                ]),
              ),
            );
          }),
      ]),
    );
  }
}

// What's coming up next, in date order. Null while loading; nothing coming
// up shows nothing at all.
class AgendaCard extends StatelessWidget {
  const AgendaCard({super.key, required this.items, this.onMore, this.badge = 0});
  final List<AgendaItem>? items;
  final VoidCallback? onMore;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final list = items;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    final today = DateTime.now();
    final iso = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return HomeCard(
      pic: 'calendar',
      title: 'Coming up',
      action: 'Planner',
      badge: badge,
      onTap: onMore,
      child: Column(
        children: [
          _WeekStrip(items: list, onTap: onMore),
          const SizedBox(height: 14),
          for (final (i, it) in list.take(3).indexed) ...[
            if (i > 0) const Divider(height: 18),
            InkWell(
              onTap: it.onTap ?? onMore,
              borderRadius: BorderRadius.circular(12),
              child: Row(
                children: [
                  DateBlock(it.date, color: it.color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          it.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(color: it.color, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${it.kind} · ${daysAway(it.date, iso)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, color: C.text3),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// The newest notices (pinned first): a line each, with the day as a chip.
class NoticesList extends StatelessWidget {
  const NoticesList({super.key, required this.notices, required this.onTap, this.loading = false, this.action = 'See all', this.badge = 0});
  final List<Notice> notices;
  final VoidCallback onTap;
  final bool loading;
  final String action;
  final int badge;

  @override
  Widget build(BuildContext context) => HomeCard(
    pic: 'loudspeaker',
    title: 'Notices',
    action: action,
    badge: badge,
    onTap: onTap,
    child: loading
        ? const Padding(padding: EdgeInsets.only(bottom: 4), child: Text('…', style: TextStyle(color: C.text3)))
        : notices.isEmpty
        ? const Text('Nothing posted yet.', style: TextStyle(color: C.text3))
        : Column(children: [
            for (final (i, n) in notices.indexed) ...[
              if (i > 0) const Divider(height: 18),
              Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: n.pinned ? C.brandSoft : C.surface2, borderRadius: BorderRadius.circular(9)),
                  child: Icon(n.pinned ? Icons.push_pin_rounded : Icons.campaign_outlined, size: 15, color: n.pinned ? C.brand : C.text3),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, height: 1.3))),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
                  child: Text(noticeWhen(n.createdAt), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text2)),
                ),
              ]),
            ],
          ]),
  );
}

// A small ring with the percent inside, for a class tile or a row.
class MiniRing extends StatelessWidget {
  const MiniRing(this.share, {super.key, this.size = 40, this.color});
  final double share;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.brand;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: share.clamp(0, 1)),
      duration: _still ? Duration.zero : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(v, c, Color.lerp(c, Colors.white, 0.3)!, stroke: size * 0.12),
          child: Center(child: Text('${(v * 100).round()}%', style: TextStyle(fontSize: size * 0.27, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: C.text))),
        ),
      ),
    );
  }
}

// Tiles two to a row, each [height] tall, inside a scrolling list.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.height = 116});
  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (var i = 0; i < children.length; i += 2)
      Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
        child: SizedBox(
          height: height,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: children[i]),
            const SizedBox(width: 12),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
          ]),
        ),
      ),
  ]);
}
