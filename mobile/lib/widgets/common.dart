import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/empty_pics.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import 'school_pass.dart';

export 'loader.dart';

// A person's photo, or their initials on a soft tint when there isn't one.
class Photo extends StatelessWidget {
  const Photo({super.key, required this.student, this.size = 44});
  final Student student;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Initials(student.name, size: size);
    final src = student.photo;
    if (src == null) return fallback;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: src,
        // Signed links change; the stored path names the picture.
        cacheKey: student.photoPath ?? src,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

// No photo: initials on a soft tint picked by the name, so a list of
// people isn't a column of identical circles.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 44});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = _tints[name.codeUnits.fold<int>(0, (h, c) => (h * 31 + c) & 0xFFFFFF) % _tints.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tint.$1, tint.$2]),
      ),
      child: Text(initials(name), style: TextStyle(color: tint.$3, fontWeight: FontWeight.w700, fontSize: size * 0.34)),
    );
  }
}

// Light top, a touch deeper bottom, and the ink for the initials.
final _tints = [
  (Color(0xFFEEF0FC), Color(0xFFDDE1F8), Color(0xFF4A57B5)), // indigo
  (Color(0xFFE8F6F3), Color(0xFFD3EDE7), Color(0xFF1F7A68)), // teal
  (Color(0xFFFDF3E3), Color(0xFFF8E5C4), Color(0xFF9A5F0B)), // amber
  (Color(0xFFFCEDEF), Color(0xFFF7D9DE), Color(0xFFB03A52)), // rose
  (Color(0xFFF3EDFB), Color(0xFFE5DAF6), Color(0xFF6D45B0)), // violet
  (Color(0xFFE8F3FC), Color(0xFFD3E7F8), Color(0xFF22679E)), // sky
  (Color(0xFFEFF6E4), Color(0xFFDEEDC9), Color(0xFF4E7215)), // green
];

// The white rounded card the web app calls a tile.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    // Lifted a little off the page by a soft, wide shadow.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radiusTile),
        boxShadow: const [BoxShadow(color: Color(0x11020617), blurRadius: 22, offset: Offset(0, 9), spreadRadius: -10)],
      ),
      child: Material(
        color: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusTile), side: const BorderSide(color: Color(0xFFE8E8EB))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

// One of Godview's own 3D icons (the web app's set, in assets/icons).
class Pic extends StatelessWidget {
  const Pic(this.name, {super.key, this.size = 42});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset('assets/icons/$name.webp', width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
}

// A small rounded square with an icon on a soft tint, leading a card.
class IconChip extends StatelessWidget {
  const IconChip(this.icon, {super.key, this.color, this.soft, this.size = 38});
  final IconData icon;
  final Color? color, soft; // the school's colour when not given
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: soft ?? C.brandSoft, borderRadius: BorderRadius.circular(size * 0.34)),
    child: Icon(icon, color: color ?? C.brand, size: size * 0.55),
  );
}

// Fades and slides up into place once, [delay] after it first shows.
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  late final a = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () => mounted ? c.forward() : null);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: a,
    child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: widget.child),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: C.text)),
      );
}

// The coloured dot for a student's fees.
Color? feeColor(Fees? f) => switch (f?.status) {
      'paid' => C.feePaid,
      'due' => C.feeDue,
      'overdue' => C.feeOverdue,
      _ => null,
    };

class ErrorNote extends StatelessWidget {
  const ErrorNote(this.text, {super.key, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.dangerSoft, borderRadius: BorderRadius.circular(radiusField)),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(color: C.danger))),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Retry')),
        ]),
      );
}

// A choice in a row of choices (a class, an exam, a filter).
class PickChip extends StatelessWidget {
  const PickChip({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: on,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      selectedColor: C.action,
      labelStyle: TextStyle(fontFamily: 'Montserrat', fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? Colors.white : C.text2, fontSize: 13),
      side: BorderSide(color: on ? C.action : C.border),
      visualDensity: VisualDensity.compact,
    ),
  );
}

// A short coloured label (a status, a tag).
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, required this.soft});
  final String text;
  final Color color;
  final Color soft;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
    child: Text(
      text,
      style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
    ),
  );
}

// An empty or not-yet-set-up screen: a picture of what will be here, the
// first sentence large, and the rest below it.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final cut = text.indexOf(RegExp(r'[.;] '));
    final title = cut < 0 ? text.replaceFirst(RegExp(r'\.$'), '') : text.substring(0, cut);
    var more = cut < 0 ? '' : text.substring(cut + 2);
    if (more.isNotEmpty) more = more[0].toUpperCase() + more.substring(1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 36),
      child: Column(children: [
        ScenePic(emptyLook(title), size: 116),
        const SizedBox(height: 28),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 23, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.7, color: C.text)),
        if (more.isNotEmpty) ...[
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(more, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5, height: 1.45, color: C.text3)),
          ),
        ],
      ]),
    );
  }
}

// What a step of a form is about, at its top: large words, and a picture.
class FormLead extends StatelessWidget {
  const FormLead(this.title, this.pic, {super.key});
  final String title, pic;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 26, right: 14),
    child: Row(children: [
      Expanded(
        child: Semantics(header: true, child: Text(title, style: const TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.9, color: C.text))),
      ),
      const SizedBox(width: 20),
      ScenePic(lookOf(pic), size: 64),
    ]),
  );
}

// The scene behind a picture (EmptyLook), as large as it was drawn: its middle
// is the picture's middle, and its left side fades out for words.
class SceneArt extends StatelessWidget {
  const SceneArt(this.look, {super.key, this.scale = 1});
  final EmptyLook look;
  final double scale;
  static const size = Size(320, 260);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Opacity(opacity: .55, child: Image.asset('assets/scenes/${look.$3}.webp', width: size.width * scale, height: size.height * scale, fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
  );
}

// A 3D icon. done: nothing left to do, so it wears a green tick.
class DonePic extends StatelessWidget {
  const DonePic(this.name, {super.key, this.size = 62, this.done = false});
  final String name;
  final double size;
  final bool done;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(clipBehavior: Clip.none, children: [
      Pic(name, size: size),
      if (done)
        Positioned(
          right: -5,
          bottom: -4,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Pic('check-mark', size: size * 0.36),
          ),
        ),
    ]),
  );
}

// Full-page illustrations use the ID holder. Compact form leads use the scene alone.
class ScenePic extends StatelessWidget {
  const ScenePic(this.look, {super.key, required this.size});
  final EmptyLook look;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (size >= 100) {
      // A small illustrated school pass. The topic's icon is kept at its
      // original aspect ratio and overlaps the right edge.
      return ExcludeSemantics(child: SizedBox(
        width: size * 1.55,
        height: size,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          Positioned(left: 4, top: 11, width: size * 1.22, height: size * .8,
            child: Transform.rotate(angle: -.11, child: StaffBadge(child: Stack(children: [
              Align(alignment: const Alignment(0, -.8), child: Container(width: 26, height: 5, decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(4)))),
              Positioned(left: 17, top: 37, child: Container(width: 44, height: 6, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)))),
              Positioned(left: 17, top: 51, child: Container(width: 30, height: 5, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(4)))),
            ]))),
          ),
          Positioned(right: -5, bottom: -3, child: Pic(look.$2, size: size * .83)),
        ]),
      ));
    }
    final pool = size * 1.55;
    return SizedBox.square(
      dimension: size,
      child: OverflowBox(
        maxWidth: pool,
        maxHeight: pool,
        child: SizedBox.square(
          dimension: pool,
          child: Stack(alignment: Alignment.center, children: [
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (box) => const RadialGradient(colors: [Colors.white, Colors.white, Color(0x00FFFFFF)], stops: [0, 0.55, 1]).createShader(box),
              child: ClipOval(
                child: ColoredBox(
                  color: look.$4,
                  child: OverflowBox(maxWidth: double.infinity, maxHeight: double.infinity, child: SceneArt(look, scale: size / 74)),
                ),
              ),
            ),
            Pic(look.$2, size: size),
          ]),
        ),
      ),
    );
  }
}
