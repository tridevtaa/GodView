import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'access_panel.dart';
import 'logo_splash.dart';

class SchoolWelcome extends StatefulWidget {
  const SchoolWelcome({super.key, required this.school, required this.name, required this.poster, required this.onContinue});
  final String school, name;
  final String? poster;
  final VoidCallback onContinue;

  @override
  State<SchoolWelcome> createState() => _SchoolWelcomeState();
}

class _SchoolWelcomeState extends State<SchoolWelcome> {
  Timer? timer;
  bool done = false;
  @override
  void initState() {
    super.initState();
    timer = Timer(const Duration(seconds: 4), finish);
  }

  void finish() {
    if (done) return;
    done = true;
    timer?.cancel();
    widget.onContinue();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.name.trim().split(RegExp(r'\s+')).first;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AccessPanel(
      compact: true,
      title: first.isEmpty ? 'Welcome!' : 'Welcome, $first!',
      detail: widget.school,
      children: [
        const SizedBox(height: 26),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: reduce ? 1.0 : 0.0, end: 1.0),
          curve: Curves.easeOutCubic,
          duration: const Duration(milliseconds: 700),
          builder: (context, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(offset: Offset(0, 22 * (1 - v)), child: child),
          ),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: widget.poster == null
                  ? Image.asset('assets/hero_building.png', fit: BoxFit.contain)
                  : Image.network(
                      widget.poster!,
                      fit: BoxFit.cover,
                      // Never flash the bundled school while another school's image loads.
                      frameBuilder: (_, child, frame, _) => frame == null ? const Center(child: GodviewMark()) : child,
                      errorBuilder: (_, _, _) => const Center(child: Icon(Icons.school_outlined, size: 62, color: C.text2)),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 30),
        TextButton.icon(
          onPressed: finish,
          iconAlignment: IconAlignment.end,
          label: const Text('Continue to profile'),
          icon: const Icon(Icons.arrow_forward_rounded, size: 19),
        ),
      ],
    );
  }
}
