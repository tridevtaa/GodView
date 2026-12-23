import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../data/api.dart' show heroUrl, logoUrl;
import '../data/models.dart';
import '../data/signup_api.dart';
import '../widgets/access_panel.dart' show StaffBadge;
import '../widgets/common.dart' show Pic;
import '../widgets/hero_home.dart' show HeroVideo;

const _every = Duration(seconds: 20);
const _night = [Color(0xFF171A4D), Color(0xFF4A43A0), Color(0xFFB57FD0), Color(0xFFFFB79C), Color(0xFFFFC9B0), Color(0xFFA679C9), Color(0xFF37328A), Color(0xFF14163F)];
const _nightAt = [0.0, 0.24, 0.40, 0.53, 0.62, 0.73, 0.84, 1.0];
const _day = [Color(0xFF8FC6FF), Color(0xFFB4D9FF), Color(0xFFDCEEFF), Color(0xFFFAFCFF), Colors.white, Colors.white, Colors.white, Colors.white];
const _ink = Color(0xFF0F1230);

// All they see once their documents and details are in: their school at dusk,
// their badge hanging in front of it (it swings if they push it). It looks for
// the owner's answer by itself. Approved: day breaks, the badge turns green
// and the app opens.
class WaitingScreen extends StatefulWidget {
  const WaitingScreen({super.key, required this.api, required this.userId, required this.request, required this.name, required this.onOpen, required this.onAnswer, required this.onMenu});
  final SignupApi api;
  final String userId, name;
  final DbRow request;
  final VoidCallback onOpen; // approved: into the school
  final ValueChanged<List<DbRow>> onAnswer; // any other answer
  final VoidCallback onMenu;

  @override
  State<WaitingScreen> createState() => _WaitingScreenState();
}

class _WaitingScreenState extends State<WaitingScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final drift = AnimationController(vsync: this, duration: const Duration(seconds: 36)); // the school, side to side
  late final swing = AnimationController.unbounded(vsync: this); // the badge's angle
  late final dawn = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  Timer? looks, opens;
  String? photo;
  bool looking = false, approved = false, still = false, started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.api.photo(widget.userId).then((url) => mounted ? setState(() => photo = url) : null);
    looks = Timer.periodic(_every, (_) => _look());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    if (started || still) return;
    started = true;
    drift.repeat(reverse: true);
    swing.value = 0.16;
    _settle(0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _look();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    looks?.cancel();
    opens?.cancel();
    drift.dispose();
    swing.dispose();
    dawn.dispose();
    super.dispose();
  }

  // Lets the badge swing to rest from wherever it was pushed.
  void _settle(double speed) => swing.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 14, damping: 1.1), swing.value, 0, speed));

  Future<void> _look() async {
    if (looking || approved) return;
    looking = true;
    try {
      final rows = await widget.api.requests();
      if (!mounted || !widget.api.isCurrent(widget.userId)) return;
      final mine = rows.where((r) => r['id'] == widget.request['id']).firstOrNull;
      if (mine?['status'] == 'approved') {
        looks?.cancel();
        setState(() => approved = true);
        HapticFeedback.mediumImpact();
        if (still) {
          dawn.value = 1;
        } else {
          dawn.forward();
          _settle(1.4);
        }
        opens = Timer(const Duration(milliseconds: 3200), widget.onOpen);
      } else if (mine?['status'] != 'pending') {
        widget.onAnswer(rows);
      }
    } catch (_) {
      // No internet for a moment: the next look will do.
    } finally {
      looking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), safe = MediaQuery.paddingOf(context);
    final r = widget.request;
    final poster = heroUrl(r['hero_poster_path'] as String?), video = heroUrl(r['hero_video_path'] as String?);
    final film = poster != null || video != null;
    final first = widget.name.trim().split(RegExp(r'\s+')).first;
    final width = math.min(size.width * 1.58, size.height * 1.1), height = width * 9 / 16;

    // The film is a model on white, so tinting it with the sky hides its edges.
    final school = film
        ? ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (box) => const LinearGradient(colors: [Color(0x00FFFFFF), Colors.white, Colors.white, Color(0x00FFFFFF)], stops: [0, 0.12, 0.88, 1]).createShader(box),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (box) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00FFFFFF), Colors.white, Colors.white, Color(0x00FFFFFF)], stops: [0, 0.14, 0.86, 1]).createShader(box),
              child: video == null || still ? CachedNetworkImage(imageUrl: poster ?? '', fit: BoxFit.cover, errorWidget: (_, _, _) => const SizedBox()) : HeroVideo(video: video, poster: poster),
            ),
          )
        : const Center(child: Pic('school', size: 220));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: approved ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Material(
        color: Colors.white,
        child: Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
          ExcludeSemantics(
            child: AnimatedBuilder(
              animation: dawn,
              builder: (context, child) => ShaderMask(
                blendMode: BlendMode.multiply,
                shaderCallback: (box) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [for (var i = 0; i < _night.length; i++) Color.lerp(_night[i], _day[i], dawn.value)!],
                  stops: _nightAt,
                ).createShader(box),
                child: child,
              ),
              child: ColoredBox(
                color: Colors.white,
                child: Stack(clipBehavior: Clip.hardEdge, children: [
                  AnimatedBuilder(
                    animation: drift,
                    builder: (context, child) => Positioned(
                      top: size.height * 0.57 - height / 2,
                      left: (size.width - width) / 2 + (film ? width * 0.15 * (1 - 2 * Curves.easeInOut.transform(still ? 0.5 : drift.value)) : 0),
                      width: width,
                      height: height,
                      child: child!,
                    ),
                    child: RepaintBoundary(child: school),
                  ),
                ]),
              ),
            ),
          ),
          FadeTransition(opacity: ReverseAnimation(dawn), child: const CustomPaint(painter: _Stars())),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onHorizontalDragStart: (_) => swing.stop(),
                onHorizontalDragUpdate: (d) => swing.value = (swing.value - d.delta.dx / 420).clamp(-0.5, 0.5),
                onHorizontalDragEnd: (d) => _settle(-(d.primaryVelocity ?? 0) / 700),
                child: AnimatedBuilder(
                  animation: swing,
                  builder: (context, child) => Transform.rotate(angle: swing.value, alignment: Alignment.topCenter, origin: const Offset(0, -120), child: child),
                  child: _Badge(request: r, name: widget.name, photo: photo, approved: approved, strap: safe.top + size.height * 0.055),
                ),
              ),
            ),
          ),
          if (!approved)
            Positioned(
              top: safe.top + 8,
              right: 16,
              child: IconButton(
                tooltip: 'Account',
                onPressed: widget.onMenu,
                style: IconButton.styleFrom(backgroundColor: Colors.white24, foregroundColor: Colors.white, fixedSize: const Size.square(42), side: const BorderSide(color: Colors.white30)),
                icon: Text(first.isEmpty ? '?' : first[0].toUpperCase(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          Positioned(
            left: 28,
            right: 28,
            bottom: safe.bottom + 34,
            child: Semantics(
              liveRegion: true,
              child: AnimatedBuilder(
                animation: dawn,
                builder: (context, _) {
                  final ink = Color.lerp(Colors.white, _ink, dawn.value)!;
                  final you = first.isEmpty ? '' : ', $first';
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(approved ? 'You’re in$you!' : 'Almost in$you', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -1.4, color: ink)),
                    const SizedBox(height: 10),
                    Text(
                      approved ? 'Opening your school…' : 'The school is looking at your request. This opens by itself once you’re approved.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, height: 1.5, color: ink.withValues(alpha: 0.86)),
                    ),
                  ]);
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// Their staff badge on its strap, from the top edge of the screen.
class _Badge extends StatelessWidget {
  const _Badge({required this.request, required this.name, required this.photo, required this.approved, required this.strap});
  final DbRow request;
  final String name;
  final String? photo;
  final bool approved;
  final double strap;

  @override
  Widget build(BuildContext context) {
    final logo = logoUrl(request['logo_path'] as String?);
    final face = Text(name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white));
    return SizedBox(
      width: 272,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Runs on past the top edge, so there's strap to see as it swings
        SizedBox(
          height: strap,
          width: 20,
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            maxHeight: strap + 160,
            child: Container(
              height: strap + 160,
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2B2E50), Color(0xFF0F1230), Color(0xFF0F1230), Color(0xFF070919)], stops: [0, 0.3, 0.72, 1])),
            ),
          ),
        ),
        StaffBadge(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: Container(width: 38, height: 6, decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(4)))),
              const SizedBox(height: 14),
              Row(children: [
                if (logo != null) ...[
                  Container(
                    width: 28,
                    height: 28,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                    child: CachedNetworkImage(imageUrl: logo, fit: BoxFit.contain, errorWidget: (_, _, _) => const SizedBox()),
                  ),
                  const SizedBox(width: 9),
                ],
                Expanded(child: Text('${request['school_name'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600, color: Colors.white))),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                  child: photo == null ? face : CachedNetworkImage(imageUrl: photo!, width: 64, height: 64, fit: BoxFit.cover, errorWidget: (_, _, _) => Center(child: face)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text('${request['designation'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Colors.white70)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                padding: const EdgeInsets.fromLTRB(11, 6, 13, 6),
                decoration: BoxDecoration(color: approved ? const Color(0xFF15936A) : Colors.white12, borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (approved) const Icon(Icons.check_rounded, size: 15, color: Colors.white) else Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFFFC857), shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Flexible(child: Text(approved ? 'Approved' : 'Waiting for approval', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white))),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Stars extends CustomPainter {
  const _Stars();
  static const _at = [(0.08, 0.12, 1.1), (0.21, 0.05, 0.8), (0.34, 0.17, 0.8), (0.47, 0.07, 1.0), (0.58, 0.21, 0.8), (0.68, 0.09, 1.0), (0.77, 0.25, 0.8), (0.94, 0.31, 0.9), (0.14, 0.29, 0.8), (0.41, 0.28, 0.8), (0.9, 0.2, 1.2), (0.05, 0.36, 0.9)];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, y, r) in _at) {
      canvas.drawCircle(Offset(size.width * x, size.height * y), r, Paint()..color = Colors.white.withValues(alpha: 0.85));
    }
  }

  @override
  bool shouldRepaint(_Stars old) => false;
}
