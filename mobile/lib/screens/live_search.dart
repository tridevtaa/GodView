import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import 'shell.dart';
import '../widgets/common.dart';
import '../widgets/ph.dart';
import 'more.dart';
import 'student_profile.dart';

// The search bar above the tab bar, searching as it's typed in: students
// (by name, parents' names, admission number or phone) and screens, shown
// in a card rising above the bar. While searching the bar rides above the
// keyboard, the page dims, and a tap outside (or Back) closes it.
class LiveSearch extends StatefulWidget {
  const LiveSearch({super.key, required this.app, required this.lift, required this.keyboard, required this.onSearching});
  final AppState app;
  final double lift; // where the bar rests: just above the tab bar
  final double keyboard; // the keyboard's height, 0 when it's down
  final ValueChanged<bool> onSearching;

  @override
  State<LiveSearch> createState() => LiveSearchState();
}

// What the hint cycles through while the bar waits.
// Previews (tests) can't wait on endless motion: the ring holds still there.
const _still = bool.fromEnvironment('PREVIEW');

const _hints = ['Search students', 'Search by a parent’s name', 'Search by phone or admission no.', 'Jump to any screen'];

class LiveSearchState extends State<LiveSearch> with TickerProviderStateMixin {
  final text = TextEditingController();
  final focus = FocusNode();
  // 0 at rest, 1 searching: the bar widens, the page dims, results rise.
  late final open = AnimationController(vsync: this, duration: const Duration(milliseconds: 460), reverseDuration: const Duration(milliseconds: 280));
  // Turns the ring of colour round the bar while searching.
  late final spin = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  Timer? _cycle;
  int hint = 0;
  bool _mine = false; // this bar has (or just had) the keyboard
  bool get searching => focus.hasFocus;

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (focus.hasFocus) {
        _mine = true;
        open.forward();
        _still ? spin.value = 0.12 : spin.repeat();
      } else {
        open.reverse();
        spin.stop();
      }
      setState(() {});
      widget.onSearching(focus.hasFocus);
    });
    if (!_still) {
      _cycle = Timer.periodic(const Duration(milliseconds: 2800), (_) {
        if (mounted && text.text.isEmpty) setState(() => hint = (hint + 1) % _hints.length);
      });
    }
  }

  @override
  void dispose() {
    _cycle?.cancel();
    open.dispose();
    spin.dispose();
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  void close() {
    text.clear();
    focus.unfocus();
  }

  void _go(VoidCallback open) {
    close();
    open();
  }

  @override
  Widget build(BuildContext context) {
    final kb = widget.keyboard;
    if (kb == 0 && !focus.hasFocus) _mine = false;
    // Another field (a screen's own) has the keyboard: out of the way.
    if (kb > 0 && !_mine) return const SizedBox.shrink();
    // Rides the keyboard up and back down with it.
    final bar = _mine ? math.max(widget.lift, kb + 10) : widget.lift;
    final top = MediaQuery.paddingOf(context).top;
    return AnimatedBuilder(
      animation: open,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(open.value);
        final wide = Curves.easeInOutCubic.transform(open.value);
        return Stack(
          children: [
            if (open.value > 0)
              Positioned.fill(
                child: GestureDetector(
                  onTap: close,
                  child: ColoredBox(color: const Color(0xFF1D2366).withValues(alpha: 0.2 * t)),
                ),
              ),
            if (open.value > 0)
              Positioned(
                left: 16,
                right: 16,
                top: top + 12,
                bottom: bar + 44 + 10,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  // Rises out of the bar.
                  child: Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, 24 * (1 - t)),
                      child: Transform.scale(
                        scale: 0.94 + 0.06 * t,
                        alignment: Alignment.bottomCenter,
                        child: _Results(app: widget.app, query: text.text, onOpen: _go),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(left: 16, right: 16 + (44 + 8) * (1 - wide), bottom: bar, height: 44, child: _bar(t)),
          ],
        );
      },
    );
  }

  Widget _bar(double t) => AnimatedBuilder(
    animation: spin,
    builder: (context, child) => CustomPaint(
      // The ring sits on top of the bar's own border, fading in with [t].
      foregroundPainter: _Ring(turn: spin.value, strength: t),
      child: child,
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: C.border),
        boxShadow: [
          const BoxShadow(color: Color(0x261D2366), blurRadius: 22, offset: Offset(0, 8), spreadRadius: -6),
          BoxShadow(color: C.vivid.withValues(alpha: 0.28 * t), blurRadius: 24, spreadRadius: -2),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          Transform.rotate(
            angle: -0.35 * t,
            child: Transform.scale(
              scale: 1 + 0.12 * t,
              child: Icon(Ph.magnifyingGlass, size: 18, color: Color.lerp(const Color(0xFF2F3445), C.vivid, t)),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            // Clipped, so the hint slides in and out within the bar.
            child: ClipRect(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // The hint, sliding up to the next one now and then.
                  if (text.text.isEmpty)
                    IgnorePointer(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 450),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(a),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                        child: Text(
                          _hints[hint],
                          key: ValueKey(hint),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, color: C.text3),
                        ),
                      ),
                    ),
                  TextField(
                    key: const ValueKey('search-bar'),
                    controller: text,
                    focusNode: focus,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 14, color: C.text),
                    cursorColor: C.vivid,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // The close button pops in while searching.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            transitionBuilder: (child, a) => ScaleTransition(
              scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
              child: FadeTransition(opacity: a, child: child),
            ),
            child: focus.hasFocus
                ? IconButton(
                    key: const ValueKey('close'),
                    tooltip: 'Close search',
                    onPressed: close,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18, color: C.text3),
                  )
                : const SizedBox(key: ValueKey('none'), width: 16),
          ),
        ],
      ),
    ),
  );
}

// A ring of colour round the bar, turning slowly: indigo, violet, cyan.
class _Ring extends CustomPainter {
  _Ring({required this.turn, required this.strength});
  final double turn, strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.75), Radius.circular(size.height / 2));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = SweepGradient(
        transform: GradientRotation(turn * 2 * math.pi),
        colors: [
          C.vivid.withValues(alpha: strength),
          const Color(0xFF8B5CF6).withValues(alpha: strength),
          const Color(0xFF22D3EE).withValues(alpha: strength),
          C.vivid.withValues(alpha: strength),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(r, paint);
  }

  @override
  bool shouldRepaint(_Ring old) => old.turn != turn || old.strength != strength;
}

// A row coming into the results: fades up into place, a moment after the
// one above it. Rows already shown stay put as the search narrows.
class _In extends StatefulWidget {
  const _In({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<_In> createState() => _InState();
}

class _InState extends State<_In> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 22 * math.min(widget.index, 10)), () {
      if (mounted) a.forward();
    });
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: a,
    builder: (context, child) {
      final t = Curves.easeOutCubic.transform(a.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: child),
      );
    },
    child: widget.child,
  );
}

// Students first (up to 30, active before the rest), then matching screens.
// With nothing typed yet: every screen, to jump to.
class _Results extends StatelessWidget {
  const _Results({required this.app, required this.query, required this.onOpen});
  final AppState app;
  final String query;
  final void Function(VoidCallback open) onOpen;

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'\D'), '');
    final places = placesFor(app).where((p) => q.isEmpty || '${p.label} ${p.section} ${p.words}'.toLowerCase().contains(q)).toList();
    final students = q.isEmpty
        ? const <Student>[]
        : ((app.students ?? const <Student>[])
              .where(
                (s) =>
                    s.status != 'left' &&
                    ('${s.name} ${s.fatherName ?? ''} ${s.motherName ?? ''} ${s.admissionNo ?? ''}'.toLowerCase().contains(q) ||
                        (digits.length >= 4 && (s.parentPhone ?? '').replaceAll(RegExp(r'\D'), '').contains(digits))),
              )
              .take(30)
              .toList()
            ..sort((a, b) => a.active == b.active ? 0 : (a.active ? -1 : 1)));

    Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
      child: Text(
        t,
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: C.text3, letterSpacing: 0.2),
      ),
    );

    return Material(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: C.border),
      ),
      clipBehavior: Clip.antiAlias,
      shadowColor: Colors.transparent,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
        children: [
          if (students.isNotEmpty) ...[
            head('Students'),
            for (final (i, s) in students.indexed)
              _In(
                key: ValueKey('s-${s.id}'),
                index: i,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onOpen(
                    () => Shell.nav(context).push(
                      MaterialPageRoute(
                        builder: (_) => StudentProfile(student: s, app: app),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    child: Row(
                      children: [
                        Opacity(
                          opacity: s.active ? 1 : 0.5,
                          child: Photo(student: s, size: 36),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                [app.classText(s.klass, s.section), if ((s.fatherName ?? '').isNotEmpty) s.fatherName!, if (!s.active) s.status[0].toUpperCase() + s.status.substring(1)].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, color: C.text3),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          if (places.isNotEmpty) ...[
            head(q.isEmpty ? 'Go to' : 'Screens'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, p) in places.indexed)
                    _In(
                      key: ValueKey('p-${p.label}'),
                      index: students.length + i,
                      child: ActionChip(
                        avatar: Icon(p.icon, size: 17, color: C.brand),
                        label: Text(p.label),
                        labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: 13.5),
                        backgroundColor: C.surface,
                        side: const BorderSide(color: C.border),
                        shape: const StadiumBorder(),
                        onPressed: () => onOpen(() => p.open(context, app)),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (q.isNotEmpty && students.isEmpty && places.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text('Nothing matches that.', style: TextStyle(color: C.text3)),
              ),
            ),
        ],
      ),
    );
  }
}
