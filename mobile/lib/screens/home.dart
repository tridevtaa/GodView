import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/logo_splash.dart' show splashIndigo;
import '../data/api.dart';
import '../data/models.dart';
import 'account.dart';
import 'checkin.dart';
import 'home_cards.dart';
import 'notices.dart';
import 'planner.dart';
import 'shell.dart';

// Home: the school film at the top, the day's key numbers on a card just
// under it, then the day's cards, each rising in after the one above.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    // The film at its own 16:9 shape, so the whole school shows; above it,
    // the film's wall colour carries up behind the name and status bar.
    final videoTop = top + 22;
    final videoHeight = width * 9 / 16;
    final heroHeight = videoTop + videoHeight;
    var n = 0;
    Widget rise(Widget child) => Rise(delay: Duration(milliseconds: 200 + 70 * n++), child: child);

    // The film stays put for the first [slide] of a scroll while the cards
    // slide up over it; after that it scrolls away with the page.
    const slide = 110.0;
    double lift() => scroll.hasClients ? -(scroll.offset - slide).clamp(0.0, double.infinity) : 0.0;
    Widget follow({required double top, double? height, required Widget child}) => ListenableBuilder(
      listenable: scroll,
      builder: (context, child) => Positioned(top: top + lift(), left: 0, right: 0, height: height, child: child!),
      child: child,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        body: Stack(children: [
          follow(
            top: 0,
            height: heroHeight,
            child: Stack(children: [
              Positioned(top: 0, left: 0, right: 0, height: videoTop + 2, child: _EdgeFill(poster: heroUrl(app.school.raw['hero_poster_path'] as String?))),
              Positioned(top: videoTop, left: 0, right: 0, height: videoHeight, child: RepaintBoundary(child: _HeroVideo(key: ValueKey(app.school.raw['hero_video_path']), video: heroUrl(app.school.raw['hero_video_path'] as String?), poster: heroUrl(app.school.raw['hero_poster_path'] as String?)))),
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
            onRefresh: app.load,
            edgeOffset: top,
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.only(bottom: 110),
              children: [
                SizedBox(height: heroHeight - 40),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _TodayCard(key: ValueKey('today-${app.school.id}'), app: app),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (app.error != null) ...[ErrorNote(app.error!, onRetry: app.load), const SizedBox(height: 12)],
                    if (app.role != 'owner') rise(CheckInCard(key: ValueKey('checkin-${app.school.id}'), schoolId: app.school.id)),
                    rise(PlannerTiles(key: ValueKey('planner-${app.school.id}-${app.session?.id}'), app: app)),
                    if (app.seesAttendance) rise(AttendanceTodayTile(key: ValueKey('att-${app.school.id}-${app.session?.id}'), app: app)),
                    if (app.level('staff') >= 1) rise(StaffTodayTile(key: ValueKey('staff-${app.school.id}'), app: app)),
                    if (app.classroom) UnreadTile(app: app),
                    BirthdaysTile(app: app),
                    if (app.seesNotices) rise(Padding(padding: const EdgeInsets.only(top: 12), child: _LatestNotices(key: ValueKey(app.school.id), app: app))),
                  ]),
                ),
              ],
            ),
          ),
          // The school's name and the account button ride with the film,
          // above the list so they stay tappable.
          ListenableBuilder(
            listenable: scroll,
            builder: (context, child) => Positioned(top: top + 8 + lift(), left: 20, right: 16, child: child!),
            child: _TopRow(app: app),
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
                  final reach = heroHeight - 40 - top; // scroll at which the card meets the status bar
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

// The school's film, looping without sound. It plays only while Home is
// the screen in view; a still shows until it's ready. A school's own film
// (video, poster: set from Godview admin) is kept on the phone after the
// first download; without one, the built-in film plays.
class _HeroVideo extends StatefulWidget {
  const _HeroVideo({super.key, this.video, this.poster});
  final String? video, poster;

  @override
  State<_HeroVideo> createState() => _HeroVideoState();
}

class _HeroVideoState extends State<_HeroVideo> {
  VideoPlayerController? video;
  bool ready = false;
  bool shown = true;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final options = VideoPlayerOptions(mixWithOthers: true);
    try {
      final url = widget.video;
      final v = url == null ? VideoPlayerController.asset('assets/hero.mp4', videoPlayerOptions: options) : VideoPlayerController.file(await DefaultCacheManager().getSingleFile(url), videoPlayerOptions: options);
      if (!mounted) return await v.dispose();
      video = v;
      await v.initialize();
      await v.setLooping(true);
      await v.setVolume(0);
      if (!mounted) return;
      setState(() => ready = true);
      _sync();
    } catch (_) {
      // No player (a test, an old phone) or no internet yet: the still stays.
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
    if (shown && !v.value.isPlaying) v.play();
    if (!shown && v.value.isPlaying) v.pause();
  }

  @override
  void dispose() {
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
  const _EdgeFill({this.poster});
  final String? poster;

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
  Widget build(BuildContext context) => AnimatedContainer(duration: const Duration(milliseconds: 250), color: color ?? C.appBg);
}

class _TopRow extends StatelessWidget {
  const _TopRow({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final logo = logoUrl(app.school.raw['logo_path'] as String?);
    return SizedBox(
      height: 40,
      child: Row(children: [
        if (logo != null) ...[
          Container(
            width: 30,
            height: 30,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 8)]),
            child: CachedNetworkImage(imageUrl: logo, fit: BoxFit.contain, errorWidget: (_, _, _) => const SizedBox()),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(app.school.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
        ),
        _AccountButton(app: app),
      ]),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Account',
    child: InkResponse(
      radius: 26,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const AccountScreen()))),
      // Solid, not blurred: a blur over the film would be redrawn every frame.
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.85), border: Border.all(color: Colors.white)),
        child: Text(initials(app.displayName), style: const TextStyle(color: C.brand, fontWeight: FontWeight.w700, fontSize: 13)),
      ),
    ),
  );
}

// The card under the film: the greeting, then what matters most to this
// person today. For the office, the money: collected today, due now and who
// is overdue; for teachers, their students and classes.
class _TodayCard extends StatefulWidget {
  const _TodayCard({super.key, required this.app});
  final AppState app;

  @override
  State<_TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<_TodayCard> {
  List<DbRow>? paidToday;
  List<Student>? seen; // the student list the payments were loaded with

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  Future<void> _load() async {
    final today = localDay();
    try {
      final got = await feeCollection(widget.app.school.id, today, today);
      if (mounted) setState(() => paidToday = got);
    } catch (_) {
      if (mounted) setState(() => paidToday = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    // A pull to refresh brings a new student list; fetch today's payments again.
    if (app.seesFees && app.students != null && !identical(seen, app.students)) {
      seen = app.students;
      _load();
    }
    final students = app.students;
    final active = students?.where((s) => s.active).toList() ?? [];
    final classes = {for (final s in active) '${s.klass}|${s.section ?? ''}'}.length;
    final fees = app.seesFees ? active.where((s) => s.fees != null).toList() : const <Student>[];
    final dueNow = fees.fold<num>(0, (t, s) => t + s.fees!.dueNow);
    final overdue = fees.where((s) => s.fees!.status == 'overdue').length;
    final collected = paidToday?.fold<num>(0, (t, p) => t + ((p['amount'] as num?) ?? 0));
    final first = app.displayName.split(' ').first;
    final day = DateFormat('EEE, d MMM', 'en_IN').format(DateTime.now());
    void go(String tab) => Shell.goTo(context, tab);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Color(0x401D2366), blurRadius: 32, offset: Offset(0, 14), spreadRadius: -10)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2E3794), splashIndigo]),
          ),
          child: Stack(children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(center: Alignment(0.9, -0.9), radius: 1.1, colors: [Color(0x4D7C8CFF), Color(0x00000000)]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      first.contains('@') ? _greeting() : '${_greeting()}, $first',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(day, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500)),
                ]),
                const SizedBox(height: 16),
                if (app.seesFees) ...[
                  _Big(
                    label: 'Collected today',
                    value: collected,
                    format: rupees,
                    sub: paidToday == null ? '' : (paidToday!.isEmpty ? 'No payments yet' : plural(paidToday!.length, 'payment')),
                    onTap: () => go('fees'),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: _Mini(label: 'Due now', value: students == null ? null : dueNow, format: rupees, onTap: () => go('fees'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Mini(label: 'Overdue', value: students == null ? null : overdue, format: count, alert: overdue > 0, onTap: () => go('fees')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _Mini(label: 'Students', value: students == null ? null : active.length, format: count, onTap: () => go('students'))),
                  ]),
                ] else
                  _Big(
                    label: app.leads ? 'Students' : 'My students',
                    value: students == null ? null : active.length,
                    format: count,
                    sub: students == null ? '' : plural(classes, 'class', 'classes'),
                    onTap: () => go('students'),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// A number counting up to its value when it arrives.
class _Count extends StatelessWidget {
  const _Count(this.value, this.format, this.style);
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

class _Big extends StatelessWidget {
  const _Big({required this.label, required this.value, required this.format, required this.sub, this.onTap});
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
          Text(label, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          _Count(value, format, const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 8),
        child: Text(sub, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12.5, fontWeight: FontWeight.w500)),
      ),
    ]),
  );
}

// A small glass tile for a supporting number.
class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.value, required this.format, this.alert = false, this.onTap});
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
            Text(label, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 11.5, fontWeight: FontWeight.w500)),
          ]),
          const SizedBox(height: 3),
          _Count(value, format, const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        ]),
      ),
    ),
  );
}

// The newest notices (pinned first), with the way to the noticeboard.
class _LatestNotices extends StatefulWidget {
  const _LatestNotices({super.key, required this.app});
  final AppState app;

  @override
  State<_LatestNotices> createState() => _LatestNoticesState();
}

class _LatestNoticesState extends State<_LatestNotices> {
  List<Notice>? notices;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await listNotices(widget.app.school.id);
      if (mounted) setState(() => notices = got);
    } catch (_) {
      if (mounted) setState(() => notices = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final top = (notices ?? const <Notice>[]).take(3).toList();
    return Tile(
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const NoticesScreen())));
        _load();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Pic('loudspeaker', size: 38),
          const SizedBox(width: 12),
          const Expanded(child: Text('Notices', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          Text(app.postsNotices ? 'See all or post' : 'See all', style: const TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13)),
          const Icon(Icons.chevron_right_rounded, color: C.brand, size: 20),
        ]),
        if (notices != null && top.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 10), child: Text('Nothing posted yet.', style: TextStyle(color: C.text3))),
        for (final n in top)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 24,
                height: 20,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Icon(n.pinned ? Icons.push_pin_rounded : Icons.circle, size: n.pinned ? 15 : 7, color: n.pinned ? C.brand : C.text3),
                ),
              ),
              Expanded(child: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, height: 1.3))),
              const SizedBox(width: 10),
              Text(noticeWhen(n.createdAt), style: const TextStyle(fontSize: 12.5, color: C.text3)),
            ]),
          ),
      ]),
    );
  }
}
