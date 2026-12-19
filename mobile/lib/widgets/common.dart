import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';

// A person's photo, or their initials on a soft tint when there isn't one.
class Photo extends StatelessWidget {
  const Photo({super.key, required this.student, this.size = 44});
  final Student student;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: C.brandSoft, shape: BoxShape.circle),
      child: Text(initials(student.name), style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: size * 0.36)),
    );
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

// The white rounded card the web app calls a tile.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusTile), side: const BorderSide(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: C.text3)),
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
      selectedColor: C.brandSoft,
      labelStyle: TextStyle(fontFamily: 'Montserrat', fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? C.brand : C.text2, fontSize: 13),
      side: BorderSide(color: on ? C.brand : C.border),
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

// Gentle text for an empty or not-yet-set-up screen.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, style: const TextStyle(color: C.text3, height: 1.4)),
  );
}
