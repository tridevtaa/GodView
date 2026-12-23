import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/empty_pics.dart';
import '../data/home_facts.dart';
import '../theme.dart';
import 'common.dart';
import 'home_art.dart';

// A card on Home: just what it holds. The whole card opens its page.
class HomeTile extends StatelessWidget {
  const HomeTile({super.key, required this.child, this.onTap, this.behind});
  final Widget child;
  final VoidCallback? onTap;
  final Widget? behind; // drawn under it, out to the card's edges

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: SizedBox(
      width: double.infinity,
      child: switch (behind) {
        null => Tile(onTap: onTap, padding: _inset, child: child),
        final art => Tile(
          onTap: onTap,
          padding: EdgeInsets.zero,
          child: Stack(children: [
            Positioned.fill(child: art),
            Padding(padding: _inset, child: child),
          ]),
        ),
      },
    ),
  );
}

const _inset = EdgeInsets.fromLTRB(18, 16, 18, 16);

// A quiet line: what a figure is, or that there's nothing to show.
class FactText extends StatelessWidget {
  const FactText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 14, height: 1.35, color: C.text3));
}

// A label with its value at the far end.
class FactLine extends StatelessWidget {
  const FactLine(this.row, {super.key, this.onTap});
  final FactRow row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(children: [
        Row(children: [
          if (row.tone case final tone? when row.share == null) ...[
            Container(width: 8, height: 8, decoration: BoxDecoration(color: toneColor(tone), shape: BoxShape.circle)),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(row.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, color: C.text2))),
          if (row.value.isNotEmpty) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(row.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: row.phone == null ? C.text : C.brand)),
            ),
          ],
        ]),
        if (row.share case final share?) ...[const SizedBox(height: 6), ShareBar(share, tone: row.tone ?? Tone.brand)],
      ]),
    ),
  );
}

// Half as wide on Home (Customise Home): the figure and its chart, no lines.
class SmallCard extends InheritedWidget {
  const SmallCard({super.key, required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SmallCard>() != null;

  @override
  bool updateShouldNotify(SmallCard old) => false;
}

// One figure, what it is, and up to a few lines (see data/home_facts.dart).
// fact: null while loading. failed: what couldn't load. A line with a number to call
// rings it, and one about a student opens them.
class FactCard extends StatelessWidget {
  const FactCard(this.fact, {super.key, this.failed, this.onTap, this.onStudent, this.child});
  final Fact? fact;
  final String? failed;
  final VoidCallback? onTap;
  final void Function(String id)? onStudent;
  final Widget? child; // a larger chart, in place of the fact's own

  @override
  Widget build(BuildContext context) {
    final f = fact ?? Fact.none(failed == null ? 'Loading' : 'Couldn’t load $failed', const [], failed == null ? const SplitArt([]) : const RingArt(0));
    final small = SmallCard.of(context);
    // Nothing to show: a picture of what the card is about, not an empty chart.
    final look = fact != null && f.value == null && child == null ? emptyLook(f.text) : null;
    final pic = look == null ? null : DonePic(look.$2, size: small ? 50 : 62, done: f.art is DoneArt);
    final art = pic == null ? f.art : null;
    VoidCallback? open(FactRow r) {
      if (r.phone case final phone?) return () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}'));
      if (r.student case final id? when onStudent != null) return () => onStudent!(id);
      return null;
    }

    return HomeTile(
      onTap: onTap,
      behind: look == null ? null : _CardScene(look, small: small, plain: f.rows.isNotEmpty && !small),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (pic != null && small) ...[Align(alignment: Alignment.centerRight, child: pic), const SizedBox(height: 14)],
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (f.value case final value?) ...[
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.15, color: C.text)),
                const SizedBox(height: 2),
              ],
              if (pic == null) FactText(f.text) else Text(f.text, style: const TextStyle(fontSize: 15.5, height: 1.35, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: C.text)),
            ]),
          ),
          if (pic != null && !small) ...[const SizedBox(width: 18), pic, const SizedBox(width: 6)],
          if (HomeArt.beside(art)) ...[const SizedBox(width: 14), HomeArt(art!)],
        ]),
        if (child case final chart?) ...[const SizedBox(height: 14), chart] else if (art != null && !HomeArt.beside(art)) ...[const SizedBox(height: 14), HomeArt(art)],
        if (f.rows.isNotEmpty && !small) ...[
          const SizedBox(height: 8),
          for (final r in f.rows) FactLine(r, onTap: open(r)),
        ],
      ]),
    );
  }
}

// A card's tint and scene, centred on its picture: at the right, or at the top
// right of a small card. plain: only the tint, under a card's lines.
class _CardScene extends StatelessWidget {
  const _CardScene(this.look, {required this.small, required this.plain});
  final EmptyLook look;
  final bool small, plain;

  @override
  Widget build(BuildContext context) {
    final right = (small ? 18 + 25 : 18 + 6 + 31) - SceneArt.size.width / 2;
    Widget art = Stack(clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: const Alignment(-0.2, -0.1), end: Alignment.centerRight, colors: [look.$4.withValues(alpha: 0), look.$4.withValues(alpha: .54)]),
          ),
        ),
      ),
      if (!plain)
        Positioned(
          right: right,
          top: small ? 16 + 25 - SceneArt.size.height / 2 : 0,
          bottom: small ? null : 0,
          child: small
              ? SceneArt(look)
              : SizedBox(width: SceneArt.size.width, child: OverflowBox(maxHeight: SceneArt.size.height, child: SceneArt(look))),
        ),
    ]);
    // Clear of the words under a small card's picture
    if (small) {
      art = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (box) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Color(0x14FFFFFF)], stops: [0, 0.42, 0.62]).createShader(box),
        child: art,
      );
    }
    return art;
  }
}

// The school's number, and a button to ring it.
class CallCard extends StatelessWidget {
  const CallCard(this.phone, {super.key});
  final String phone;

  @override
  Widget build(BuildContext context) => HomeTile(
    onTap: () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}')),
    child: Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(phone, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: C.text)),
          const FactText('Call the school'),
        ]),
      ),
      CircleAvatar(radius: 24, backgroundColor: C.brand, child: const Icon(Icons.call_rounded, color: Colors.white, size: 21)),
    ]),
  );
}
