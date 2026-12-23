import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/card_looks.dart';
import '../data/home_facts.dart';
import '../theme.dart';
import 'common.dart';
import 'card_shapes.dart';

// A card on Home: just what it holds. The whole card opens its page.
class HomeTile extends StatelessWidget {
  const HomeTile({super.key, required this.child, this.onTap, this.behind, this.inset = _inset});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets inset;
  final Widget? behind; // drawn under it, out to the card's edges

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: SizedBox(
      width: double.infinity,
      child: switch (behind) {
        null => Tile(onTap: onTap, padding: inset, child: child),
        final art => Tile(
          onTap: onTap,
          padding: EdgeInsets.zero,
          child: Stack(children: [
            Positioned.fill(child: art),
            Padding(padding: inset, child: child),
          ]),
        ),
      },
    ),
  );
}

const _inset = EdgeInsets.fromLTRB(18, 16, 18, 16);

// Half as wide on Home (Customise Home): the figure and its chart, no lines.
class SmallCard extends InheritedWidget {
  const SmallCard({super.key, required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SmallCard>() != null;

  @override
  bool updateShouldNotify(SmallCard old) => false;
}

// Which of Home's cards this is, for its name, picture and colours.
class CardName extends InheritedWidget {
  const CardName(this.id, this.label, {super.key, required super.child});
  final String id, label;
  static CardName? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CardName>();

  @override
  bool updateShouldNotify(CardName old) => old.id != id || old.label != label;
}

// The frame every card on Home shares: its name, one figure (or a few words
// when there is nothing to show), its picture, and what's drawn under them.
class CardFrame extends StatelessWidget {
  const CardFrame({super.key, this.value, required this.text, this.note, this.child, this.onTap});
  final String? value;
  final String text;
  final String? note; // a quiet line under the words
  final Widget? child;
  final VoidCallback? onTap;

  static Hue hueOf(BuildContext context) => hues[(cardLooks[CardName.of(context)?.id] ?? plainLook).$2]!;

  @override
  Widget build(BuildContext context) {
    final name = CardName.of(context), small = SmallCard.of(context);
    final (scene, hueName, _) = cardLooks[name?.id] ?? plainLook;
    final hue = hues[hueName]!;
    final bare = child == null; // nothing under the words: a larger picture
    final eyebrow = name == null ? null : Text(name.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.25, fontWeight: FontWeight.w600, color: hue.deep));
    final head = value == null
        ? Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: small ? 15 : 17, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text))
        : Text.rich(
            TextSpan(children: [
              TextSpan(text: value, style: TextStyle(fontSize: small ? 23 : 27, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.text)),
              TextSpan(text: '${small ? '\n' : '  '}$text'),
            ]),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5, height: 1.25, color: C.text2),
          );
    final quiet = [
      if (note case final note?) ...[const SizedBox(height: 4), Text(note, style: const TextStyle(fontSize: 13, height: 1.3, color: C.text2))],
    ];
    Widget picture(double width) => ExcludeSemantics(child: Image.asset('assets/cards/$scene.webp', width: width, height: width * 404 / 528));

    return HomeTile(
      onTap: onTap,
      inset: EdgeInsets.zero,
      behind: DecoratedBox(
        decoration: BoxDecoration(
          gradient: bare && !small
              ? LinearGradient(begin: const Alignment(-.5, -.2), end: Alignment.centerRight, colors: [Colors.white, Color.lerp(Colors.white, hue.wash, .25)!, hue.wash], stops: const [0, .45, 1])
              : LinearGradient(begin: Alignment.topRight, end: const Alignment(-.1, 1), colors: [hue.wash, Color.lerp(Colors.white, hue.wash, .24)!, Colors.white], stops: const [0, .38, .7]),
        ),
      ),
      child: small
          ? Padding(
              padding: const EdgeInsets.fromLTRB(15, 10, 10, 15),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(alignment: Alignment.centerRight, child: picture(84)),
                const SizedBox(height: 6),
                if (eyebrow != null) ...[eyebrow, const SizedBox(height: 3)],
                head,
                ...quiet,
                if (child case final drawn?) ...[const SizedBox(height: 10), drawn],
              ]),
            )
          : Stack(alignment: Alignment.centerLeft, children: [
              Positioned(right: bare ? 2 : 8, top: bare ? 0 : 4, bottom: bare ? 0 : null, child: Center(child: picture(bare ? 150 : 104))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 17),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bare ? 82 : 0),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: EdgeInsets.only(right: bare ? 128 : 92),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: bare ? 0 : 58),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (eyebrow != null) ...[eyebrow, const SizedBox(height: 3)], head, ...quiet]),
                      ),
                    ),
                    if (child case final drawn?) ...[const SizedBox(height: 10), drawn],
                  ]),
                ),
              ),
            ]),
    );
  }
}

// One figure, what it is, and up to a few lines (see data/home_facts.dart),
// drawn in the shape that suits the card. fact: null while loading. failed:
// what couldn't load. A line with a number to call rings it, and one about a
// student opens them.
class FactCard extends StatelessWidget {
  const FactCard(this.fact, {super.key, this.failed, this.onTap, this.onStudent, this.who, this.shape, this.child});
  final Fact? fact;
  final String? failed;
  final VoidCallback? onTap;
  final void Function(String id)? onStudent;
  final Who? who;
  final String? shape; // in place of the card's usual one
  final Widget? child; // a larger chart, in place of the fact's own

  @override
  Widget build(BuildContext context) {
    final f = fact;
    if (f == null) return CardFrame(text: failed == null ? 'Loading' : 'Couldn’t load $failed', onTap: onTap);
    VoidCallback? open(FactRow r) {
      if (r.phone case final phone?) return () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}'));
      if (r.student case final id? when onStudent != null) return () => onStudent!(id);
      return null;
    }

    final (_, hue, usual) = cardLooks[CardName.of(context)?.id] ?? plainLook;
    final small = SmallCard.of(context);
    // Nothing to show: no empty chart, only its lines if it has any
    final drawn = small || (f.value == null && f.rows.isEmpty) ? null : child ?? cardShape(shape ?? usual, f, hues[hue]!, open: open, who: who);
    return CardFrame(value: f.value, text: f.text, onTap: onTap, child: drawn);
  }
}

// The school's number, and a button to ring it.
class CallCard extends StatelessWidget {
  const CallCard(this.phone, {super.key});
  final String phone;

  @override
  Widget build(BuildContext context) => CardFrame(
    value: phone,
    text: '',
    onTap: () => launchUrl(Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}')),
  );
}
