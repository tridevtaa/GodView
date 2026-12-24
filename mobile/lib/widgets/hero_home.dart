import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:video_player/video_player.dart';

import '../data/api.dart';
import '../theme.dart';
import 'common.dart';
import 'school_pass.dart';
import 'home_extras.dart';

// Home for everyone (staff and parents): the school's film at the top, the
// main card sliding up over it, then smaller cards. The film stays put for
// the first [_slide] of a scroll while the card comes up; after that it
// scrolls away with the page.
class HeroHome extends StatefulWidget {
  const HeroHome({super.key, required this.school, required this.account, required this.card, required this.children, required this.onRefresh, this.alerts = const [], this.demi});
  final Map<String, dynamic> school; // name, logo_path, hero_video_path, hero_poster_path
  final Widget account; // the round button at the top right
  final VoidCallback? demi; // opens Demi: a small face beside it
  final Widget card; // the main (indigo) card
  final List<AlertItem> alerts; // what's waiting on them, in a strip above the card
  final List<Widget> children; // the smaller cards
  final Future<void> Function() onRefresh;

  @override
  State<HeroHome> createState() => _HeroHomeState();
}

const _slide = 110.0;
const _fade = 40.0; // where the band above fades into the film

class _HeroHomeState extends State<HeroHome> {
  final scroll = ScrollController();

  void _cleared() => mounted ? setState(() {}) : null;

  @override
  void initState() {
    super.initState();
    ClearedAlerts.load();
    ClearedAlerts.seen.addListener(_cleared);
  }

  @override
  void dispose() {
    ClearedAlerts.seen.removeListener(_cleared);
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final school = widget.school;
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    // Trim the sky and foreground on phones while keeping the school centered.
    final videoTop = top + 22;
    final videoHeight = width < 600 ? width * 0.50 : width * 9 / 16;
    final heroHeight = videoTop + videoHeight;
    // Where the cards start: over the film's faded bottom edge, or, with a
    // strip of alerts, below the film so the strip doesn't cover the school.
    final alerts = [for (final a in widget.alerts) if (!ClearedAlerts.seen.value.contains(ClearedAlerts.keyOf(a))) a];
    final cardsTop = alerts.isEmpty ? heroHeight - 40 : heroHeight - 12 + AlertStrip.stackHeight(alerts.length) + 10;
    final video = heroUrl(school['hero_video_path'] as String?);
    final poster = heroUrl(school['hero_poster_path'] as String?);

    double lift() => scroll.hasClients ? -(scroll.offset - _slide).clamp(0.0, double.infinity) : 0.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: Stack(children: [
          ListenableBuilder(
            listenable: scroll,
            builder: (context, child) => Positioned(top: lift(), left: 0, right: 0, height: heroHeight, child: child!),
            child: Stack(children: [
              Positioned(top: videoTop, left: 0, right: 0, height: videoHeight, child: RepaintBoundary(child: HeroVideo(key: ValueKey(video), video: video, poster: poster))),
              // Above the film, its top-edge colour, fading into the film over its
              // first 40 so the two meet without a line (a phone's video player
              // shows colours a shade off the still).
              Positioned(top: 0, left: 0, right: 0, height: videoTop + _fade, child: IgnorePointer(child: _EdgeFill(poster: poster, solid: videoTop / (videoTop + _fade)))),
              // Soft white at the top so the name reads over the film.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top + 90,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xCCFAF9F6), Color(0x00FAF9F6)]),
                    ),
                  ),
                ),
              ),
              // And into the page at the bottom.
              Positioned(
                top: heroHeight - 80,
                left: 0,
                right: 0,
                height: 81,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00FAF9F6), C.appBg]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          RefreshIndicator(
            onRefresh: widget.onRefresh,
            edgeOffset: top,
            child: ListView(
              controller: scroll,
              padding: EdgeInsets.only(bottom: 148 + MediaQuery.viewPaddingOf(context).bottom),
              children: [
                // The strip sits just under the film; the cards move down for it.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  height: cardsTop - (alerts.isEmpty ? 0 : AlertStrip.stackHeight(alerts.length) + 10),
                ),
                if (alerts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Rise(child: AlertStrip(items: alerts)),
                  ),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: widget.card),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, c) in widget.children.indexed) Rise(key: c.key == null ? null : ValueKey((c.key,)), delay: Duration(milliseconds: 200 + 70 * i), child: c)]),
                ),
              ],
            ),
          ),
          // The school's name and the account button, moving with the film,
          // above the list so they stay tappable.
          ListenableBuilder(
            listenable: scroll,
            builder: (context, child) => Positioned(top: top + 8 + lift(), left: 20, right: 16, child: child!),
            child: _TopRow(name: '${school['name'] ?? ''}', logo: logoUrl(school['logo_path'] as String?), demi: widget.demi, account: widget.account),
          ),
          // Behind the status bar: clear over the film, the page colour once
          // the cards reach it.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: scroll,
                builder: (context, _) {
                  final reach = cardsTop - top; // scroll at which the cards meet the status bar
                  final o = scroll.hasClients ? ((scroll.offset - (reach - 60)) / 60).clamp(0.0, 1.0) : 0.0;
                  return ColoredBox(color: C.appBg.withValues(alpha: o));
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow({required this.name, required this.logo, required this.account, this.demi});
  final String name;
  final String? logo;
  final Widget account;
  final VoidCallback? demi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: Row(children: [
      if (logo != null) ...[
        Container(
          width: 30,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 8)]),
          child: CachedNetworkImage(imageUrl: logo!, fit: BoxFit.contain, errorWidget: (_, _, _) => const SizedBox()),
        ),
        const SizedBox(width: 10),
      ],
      Expanded(
        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
      ),
      if (demi != null) ...[const SizedBox(width: 10), DemiButton(onTap: demi!), const SizedBox(width: 10)],
      account,
    ]),
  );
}

// The round button at the top right: initials, or a person for parents.
// Solid, not blurred: a blur over the film would be redrawn every frame.
class AccountBubble extends StatelessWidget {
  const AccountBubble({super.key, required this.onTap, this.initials});
  final VoidCallback onTap;
  final String? initials;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Account',
    child: InkResponse(
      radius: 26,
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.85), border: Border.all(color: Colors.white)),
        child: initials == null
            ? Icon(Icons.person_outline_rounded, color: C.brand, size: 20)
            : Text(initials!, style: TextStyle(color: C.brand, fontWeight: FontWeight.w700, fontSize: 13)),
      ),
    ),
  );
}

// Demi's face, small and round, beside the account button on Home.
class DemiButton extends StatelessWidget {
  const DemiButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Ask Demi',
    child: InkResponse(
      radius: 26,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white, boxShadow: [BoxShadow(color: Color(0x1F28244A), blurRadius: 8, offset: Offset(0, 2))]),
        child: ClipOval(child: Image.asset('assets/demi/face.jpg', fit: BoxFit.cover)),
      ),
    ),
  );
}

// The school's colour with the engraved arcs of the staff ID.
class IndigoCard extends StatelessWidget {
  const IndigoCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      boxShadow: [BoxShadow(color: C.brand.withValues(alpha: 0.23), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -10)],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.cardStart, accent.value.mid, accent.value.deep]),
        ),
        child: Stack(children: [
          const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: Engraving()))),
          Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 18), child: child),
        ]),
      ),
    ),
  );
}

String greeting() {
  final h = DateTime.now().hour;
  return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
}

// A smaller card, two to a row: a picture, what it is, the thing itself and a
// line under it.
class SmallTile extends StatelessWidget {
  const SmallTile({super.key, required this.pic, required this.label, required this.value, required this.sub, this.subColor, this.badge = 0, this.onTap});
  final String pic, label;
  final String? value; // null while loading
  final String sub;
  final Color? subColor;
  final int badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tile(
    onTap: onTap,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Pic(pic),
        const Spacer(),
        if (badge > 0) Pill('$badge new', color: C.danger, soft: C.dangerSoft),
      ]),
      const SizedBox(height: 14),
      Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
      const SizedBox(height: 4),
      Text(value ?? '…', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.25, letterSpacing: -0.2)),
      const SizedBox(height: 4),
      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: subColor ?? C.text3, fontWeight: subColor == null ? null : FontWeight.w600)),
    ]),
  );
}

// Two smaller cards side by side, the same height.
class TilePair extends StatelessWidget {
  const TilePair(this.a, this.b, {super.key});
  final Widget a, b;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]),
    ),
  );
}

// The school's film, looping without sound. It plays only while Home is
// the screen in view; a still shows until it's ready. The phone pauses it for
// a call, a lock or another app's sound and never starts it again, so while
// it should be playing it's checked every two seconds. A school's own film
// (video, poster: set from Godview admin) is kept on the phone after the
// first download; without one, the built-in film plays.
class HeroVideo extends StatefulWidget {
  const HeroVideo({super.key, this.video, this.poster});
  final String? video, poster;

  @override
  State<HeroVideo> createState() => _HeroVideoState();
}

class _HeroVideoState extends State<HeroVideo> with WidgetsBindingObserver {
  VideoPlayerController? video;
  bool ready = false;
  bool shown = true;
  bool awake = true; // the app is on the screen
  bool starting = false;
  Timer? check;
  Duration? last; // where the film was at the last check

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    awake = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (state == AppLifecycleState.resumed && !ready) _start(); // there was no internet before
    _sync();
  }

  Future<void> _start() async {
    if (starting) return;
    starting = true;
    final options = VideoPlayerOptions(mixWithOthers: true);
    try {
      final url = widget.video;
      final v = url == null ? VideoPlayerController.asset('assets/hero.mp4', videoPlayerOptions: options) : VideoPlayerController.file(await DefaultCacheManager().getSingleFile(url), videoPlayerOptions: options);
      if (!mounted) return await v.dispose();
      unawaited(video?.dispose());
      video = v;
      await v.initialize();
      await v.setLooping(true);
      await v.setVolume(0);
      if (!mounted) return;
      setState(() => ready = true);
      _sync();
    } catch (_) {
      // No player (a test, an old phone) or no internet yet: the still stays.
    } finally {
      starting = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another tab, or another screen on top: pause.
    shown = Visibility.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  void _sync() {
    final v = video;
    if (!ready || v == null) return;
    if (shown && awake) {
      if (!v.value.isPlaying) v.play();
      check ??= Timer.periodic(const Duration(seconds: 2), (_) => _check());
    } else {
      check?.cancel();
      check = last = null;
      if (v.value.isPlaying) v.pause();
    }
  }

  void _check() {
    final v = video!;
    if (v.value.hasError) {
      // The player broke: back to the still, and open the film again.
      check?.cancel();
      check = last = null;
      setState(() => ready = false);
      _start();
    } else if (!v.value.isPlaying || v.value.position == last) {
      v.play();
    }
    last = v.value.position;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    check?.cancel();
    video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    if (widget.poster == null)
      Image.asset('assets/hero_poster.jpg', fit: BoxFit.cover)
    else
      CachedNetworkImage(imageUrl: widget.poster!, fit: BoxFit.cover, fadeInDuration: Duration.zero, errorWidget: (_, _, _) => const ColoredBox(color: C.surface2)),
    AnimatedOpacity(
      opacity: ready ? 1 : 0,
      duration: const Duration(milliseconds: 400),
      child: ready
          ? FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(width: video!.value.size.width, height: video!.value.size.height, child: VideoPlayer(video!)),
            )
          : const SizedBox(),
    ),
  ]);
}

// Above the film, the colour of the film's own top edge (read from its
// still), so the two meet without a seam whatever film the school has.
class _EdgeFill extends StatefulWidget {
  const _EdgeFill({this.poster, required this.solid});
  final String? poster;
  final double solid; // how much of the height is solid colour; the rest fades out

  @override
  State<_EdgeFill> createState() => _EdgeFillState();
}

final _edges = <String, Color>{}; // per still, read once

class _EdgeFillState extends State<_EdgeFill> {
  String get _key => widget.poster ?? 'built-in';
  Color? color;

  @override
  void initState() {
    super.initState();
    color = _edges[_key];
    if (color == null) _read();
  }

  @override
  void didUpdateWidget(_EdgeFill old) {
    super.didUpdateWidget(old);
    if (old.poster != widget.poster) {
      color = _edges[_key];
      if (color == null) _read();
    }
  }

  Future<void> _read() async {
    final key = _key;
    final ImageProvider image = widget.poster == null ? const AssetImage('assets/hero_poster.jpg') : CachedNetworkImageProvider(widget.poster!);
    final stream = image.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) async {
      stream.removeListener(listener);
      final img = info.image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return;
      // The average of the top few rows.
      final rows = math.min(4, img.height);
      var r = 0, g = 0, b = 0;
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < img.width; x++) {
          final i = (y * img.width + x) * 4;
          r += data.getUint8(i);
          g += data.getUint8(i + 1);
          b += data.getUint8(i + 2);
        }
      }
      final n = rows * img.width;
      final c = Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
      _edges[key] = c;
      if (mounted && key == _key) setState(() => color = c);
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.appBg;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c, c, c.withValues(alpha: 0)], stops: [0, widget.solid, 1]),
      ),
    );
  }
}


// A number counting up to its value when it arrives.
class CountUp extends StatelessWidget {
  const CountUp(this.value, this.format, this.style, {super.key});
  final num? value;
  final String Function(num) format;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: value == null
        ? Text('…', style: style)
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value!.toDouble()),
            duration: const Duration(milliseconds: 1100),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Text(format(v.round()), style: style),
          ),
  );
}

// The card's main number, with a word on the right.
class BigStat extends StatelessWidget {
  const BigStat({super.key, required this.label, required this.value, required this.format, required this.sub, this.onTap, this.trailing});
  final Widget? trailing;
  final String label;
  final num? value;
  final String Function(num) format;
  final String sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Color(0xEBFFFFFF), fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          CountUp(value, format, const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1)),
        ]),
      ),
      trailing ?? Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 8),
        child: Text(sub, style: const TextStyle(color: Color(0xE0FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500)),
      ),
    ]),
  );
}

// A small glass tile for a supporting number, on the indigo card.
class MiniStat extends StatelessWidget {
  const MiniStat({super.key, required this.label, required this.value, required this.format, this.alert = false, this.onTap});
  final String label;
  final num? value;
  final String Function(num) format;
  final bool alert;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.09),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.white.withValues(alpha: 0.14))),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (alert) ...[Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFFF8A7A), shape: BoxShape.circle)), const SizedBox(width: 5)],
            Text(label, style: const TextStyle(color: Color(0xEBFFFFFF), fontSize: 11.5, fontWeight: FontWeight.w500)),
          ]),
          const SizedBox(height: 3),
          CountUp(value, format, const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        ]),
      ),
    ),
  );
}

