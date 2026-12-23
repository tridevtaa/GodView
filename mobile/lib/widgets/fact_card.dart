import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/empty_pics.dart';
import '../data/home_facts.dart';
import '../theme.dart';
import 'common.dart';
import 'home_art.dart';

// A card on Home: just what it holds. The whole card opens its page.
class HomeTile extends StatelessWidget {
  const HomeTile({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: SizedBox(
      width: double.infinity,
      child: Tile(onTap: onTap, padding: const EdgeInsets.fromLTRB(18, 16, 18, 16), child: child),
    ),
  );
}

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
    final pic = fact != null && f.value == null && child == null ? RingedPic(emptyPic(f.text), size: small ? 46 : 58, done: f.art is DoneArt) : null;
    final art = pic == null ? f.art : null;
    VoidCallback? open(FactRow r) {
      if (r.phone case final phone?) return () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}'));
      if (r.student case final id? when onStudent != null) return () => onStudent!(id);
      return null;
    }

    return HomeTile(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (pic != null && small) ...[Align(alignment: Alignment.centerLeft, child: pic), const SizedBox(height: 14)],
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (f.value case final value?) ...[
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.15, color: C.text)),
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
