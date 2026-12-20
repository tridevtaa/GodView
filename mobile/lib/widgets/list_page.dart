import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../theme.dart';
import 'common.dart';

// Pieces shared by the list pages (Students, Fees): a big title, filter
// pills pinned on frosted glass, class tiles, tags and an empty note.

// The page's own title, large, top left.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
    child: Text(text, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.1)),
  );
}

// Filter pills, pinned under the status bar on frosted glass.
class PinnedChips extends SliverPersistentHeaderDelegate {
  PinnedChips({required this.chips});
  final List<Widget> chips;
  static final height = 62.0;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: C.appBg.withValues(alpha: overlapsContent ? 0.82 : 1),
            border: Border(bottom: BorderSide(color: overlapsContent ? const Color(0xFFE9E9EE) : const Color(0x00E9E9EE))),
          ),
          child: Column(
            children: [
              const SizedBox(height: 14),
              SizedBox(
                height: 46,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 2, 16, 8), children: chips),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(PinnedChips old) => true;
}

class FilterPill extends StatelessWidget {
  const FilterPill({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? C.vivid : C.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: on ? C.vivid : const Color(0xFFE6E6EB)),
          boxShadow: on ? [BoxShadow(color: C.vivid.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4), spreadRadius: -4)] : const [],
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? Colors.white : C.text2),
        ),
      ),
    ),
  );
}

// A small coloured word: Due, Overdue, Inactive, 3 due.
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, this.color, this.soft, {super.key});
  final String text;
  final Color color, soft;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
    ),
  );
}

// A list with nothing in it: an icon and a line.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
    child: Column(
      children: [
        const IconChip(Icons.search_off_rounded, size: 56),
        const SizedBox(height: 14),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: C.text3, fontSize: 14),
        ),
      ],
    ),
  );
}

// A class as a tile: its name, a line under it, a few faces, and a tag.
class ClassTile extends StatelessWidget {
  const ClassTile({super.key, required this.title, required this.sub, required this.faces, this.tag, required this.onTap});
  final String title, sub;
  final List<Student> faces; // the first three show
  final Widget? tag;
  final VoidCallback onTap;

  static const height = 116.0; // for the grid's row height

  @override
  Widget build(BuildContext context) {
    final shown = faces.take(3).toList();
    return Tile(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: C.text3, fontSize: 12.5),
          ),
          const Spacer(),
          Row(
            children: [
              if (shown.isNotEmpty)
                SizedBox(
                  width: 30 + 23.0 * (shown.length - 1),
                  height: 30,
                  child: Stack(
                    children: [
                      for (final (i, s) in shown.indexed)
                        Positioned(
                          left: 23.0 * i,
                          child: Container(
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                            padding: const EdgeInsets.all(1.5),
                            child: Photo(student: s, size: 27),
                          ),
                        ),
                    ],
                  ),
                ),
              // Takes the room beside the faces, shrinking to fit on narrow phones.
              Expanded(
                child: tag == null ? const SizedBox() : FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: tag),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Classes in a grid of two.
SliverGridDelegate classGrid() => const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: ClassTile.height);
