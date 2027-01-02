part of 'ai_employee.dart';

const _slideTime = Duration(milliseconds: 6500);

typedef AiTeller = ({DbRow person, List<AiSlide> slides});

// Tests: play the story and its drawings as on a phone
@visibleForTesting
bool playStories = false;
bool _storyStill(BuildContext context) => MediaQuery.disableAnimationsOf(context) || (_stillFor(context) && !playStories);

// The sentence, its figure counting up while live
class _Say extends StatelessWidget {
  const _Say(this.slide, this.style, {this.live = false});
  final AiSlide slide;
  final TextStyle style;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final parts = slide.say.split('{n}');
    Widget at(num n) => Text.rich(
      TextSpan(children: [
        TextSpan(text: parts.first),
        TextSpan(text: slide.figure(n), style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
        TextSpan(text: parts.last),
      ]),
      style: style,
      semanticsLabel: slide.words,
    );
    if (!live) return at(slide.n);
    return TweenAnimationBuilder(tween: Tween(begin: 0.0, end: slide.n.toDouble()), duration: const Duration(milliseconds: 900), curve: Curves.easeOutCubic, builder: (_, n, _) => at(n));
  }
}

// A round play button, ringed in colour until today's has been played
class _Play extends StatefulWidget {
  const _Play({required this.seen, required this.label, this.onTap, this.light = false});
  final bool seen, light;
  final String label;
  final VoidCallback? onTap; // none: what it sits on is tapped

  @override
  State<_Play> createState() => _PlayState();
}

class _PlayState extends State<_Play> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _turn();
  }

  @override
  void didUpdateWidget(_Play old) {
    super.didUpdateWidget(old);
    _turn();
  }

  void _turn() {
    final on = !widget.seen && !_stillFor(context);
    if (on && !c.isAnimating) c.repeat();
    if (!on) c.stop();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 60,
    child: Stack(alignment: Alignment.center, children: [
      if (!widget.seen) Positioned.fill(child: RotationTransition(turns: c, child: const CustomPaint(painter: _Ring()))),
      Semantics(
        button: widget.onTap != null,
        label: widget.onTap == null ? null : widget.label,
        child: Material(
          color: widget.light ? Colors.white : C.text,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: widget.onTap, child: SizedBox.square(dimension: 48, child: Icon(Icons.play_arrow_rounded, size: 27, color: widget.light ? C.text : Colors.white))),
        ),
      ),
    ]),
  );
}

class _Ring extends CustomPainter {
  const _Ring();

  @override
  void paint(Canvas canvas, Size size) {
    final all = (Offset.zero & size).deflate(1.5);
    canvas.drawOval(
      all,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..shader = const SweepGradient(colors: [Color(0xFF3D7FD6), Color(0xFF8FC0FF), Color(0xFFF4B545), Color(0xFF3D7FD6)]).createShader(all),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}

// Everyone's day in one go, a slide from each
class _Brief extends StatelessWidget {
  const _Brief({required this.people, required this.seen, required this.onPlay, this.wa, this.onWa});
  final List<AiTeller> people;
  final bool seen;
  final VoidCallback onPlay;
  final Map? wa; // theirs on WhatsApp, { on }; null while nobody can have it
  final VoidCallback? onWa;

  @override
  Widget build(BuildContext context) {
    final faces = people.take(wa != null && MediaQuery.sizeOf(context).width < 560 ? 2 : 4).toList(), on = wa?['on'] == true;
    final play = Semantics(
      button: true,
      child: Tile(
        onTap: onPlay,
        padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        child: Row(children: [
          SizedBox(
            width: 42.0 + (faces.length - 1) * 28,
            height: 42,
            child: Stack(children: [
              for (final (i, p) in faces.indexed)
                Positioned(
                  left: i * 28,
                  child: Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                    child: _StillFace('${p.person['role']}', size: 37),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Text('Today’s brief', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          _Play(seen: seen, label: 'Play'),
        ]),
      ),
    );
    if (wa == null) return play;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: play),
      const SizedBox(width: 10),
      Tooltip(
        message: on ? 'Your brief comes on WhatsApp' : 'Get your brief on WhatsApp',
        child: Tile(onTap: onWa, padding: const EdgeInsets.symmetric(horizontal: 15), child: Center(child: WaIcon(size: 30, on: on))),
      ),
    ]));
  }
}

// Their face without film
class _StillFace extends StatelessWidget {
  const _StillFace(this.role, {this.size = 40});
  final String role;
  final double size;

  @override
  Widget build(BuildContext context) => aiRoles[role]!.pic != null
      ? _Dot(aiRoles[role]!.pic!, size: size)
      : ClipOval(child: Image.asset('assets/employee/${role == 'receptionist' ? 'face' : '$role-face'}.jpg', width: size, height: size, fit: BoxFit.cover, excludeFromSemantics: true));
}

// What one of them tells, each with its drawing: a tap plays it
class _Tells extends StatelessWidget {
  const _Tells({required this.slides, required this.onPlay});
  final List<AiSlide> slides;
  final ValueChanged<int> onPlay;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final (i, s) in slides.indexed)
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Semantics(
          button: true,
          child: Tile(
            onTap: () => onPlay(i),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: AiScene(s))),
              const SizedBox(height: 16),
              _Say(s, const TextStyle(fontSize: 16.5, height: 1.35, fontWeight: FontWeight.w500)),
              if (s.sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(s.sub, style: const TextStyle(fontSize: 14, height: 1.35, color: C.text2))),
            ]),
          ),
        ),
      ),
  ]);
}

Future<void> _playStory(BuildContext context, {required List<AiTeller> people, required List<DbRow> jobs, int start = 0, required Future<List<DbRow>> Function(BuildContext context, DbRow job) onJob}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => AiStory(people: people, jobs: jobs, start: start, onJob: onJob),
    transitionsBuilder: (_, a, _, child) {
      final e = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(opacity: e, child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(e), child: child));
    },
  ),
);

// Their day as a story: each on film, one sentence and one drawing at a time,
// and what needs a person at the end. Tap the right for the next, the left for
// the one before, hold to stop, swipe down to close. people: one of them, or
// everyone (the brief). onJob: opens the work over it and gives back what
// still waits.
class AiStory extends StatefulWidget {
  const AiStory({super.key, required this.people, required this.jobs, required this.onJob, this.start = 0});
  final List<AiTeller> people;
  final List<DbRow> jobs;
  final int start;
  final Future<List<DbRow>> Function(BuildContext context, DbRow job) onJob;

  @override
  State<AiStory> createState() => _AiStoryState();
}

class _AiStoryState extends State<AiStory> with SingleTickerProviderStateMixin {
  late final list = [for (final p in widget.people) for (final s in p.slides) (person: p.person, slide: s)];
  late List<DbRow> jobs = widget.jobs;
  late int at = widget.start.clamp(0, list.length); // list.length: what needs you
  late final bar = AnimationController(vsync: this, duration: _slideTime)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(1);
    });
  late final AppLifecycleListener life;
  bool held = false, busy = false, away = false, ready = false;
  double pull = 0, across = 0;

  bool get end => at >= list.length;
  bool get everyone => widget.people.length > 1;

  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onInactive: () => _stop(() => away = true), onResume: () => _stop(() => away = false));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ready) {
      ready = true;
      _run();
    }
  }

  @override
  void dispose() {
    life.dispose();
    bar.dispose();
    super.dispose();
  }

  // The bar runs unless something stops it. With a screen reader on, each
  // slide waits for the person.
  void _run() {
    if (held || busy || away || end || _storyStill(context) || MediaQuery.accessibleNavigationOf(context)) {
      bar.stop();
    } else {
      bar.forward();
    }
  }

  void _stop(VoidCallback change) {
    if (!mounted) return;
    setState(change);
    _run();
  }

  void _go(int by) {
    final to = (at + by).clamp(0, list.length);
    if (to == at && by > 0) return;
    setState(() => at = to);
    bar.value = 0;
    _run();
  }

  Future<void> _job(DbRow job) async {
    if (busy) return;
    _stop(() => busy = true);
    final left = await widget.onJob(context, job);
    _stop(() {
      busy = false;
      jobs = left;
    });
  }

  void _tap(TapUpDetails d, double width) {
    _stop(() => held = false);
    _go(d.localPosition.dx < width * 0.32 ? -1 : 1);
  }

  Widget _button(DbRow j) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
    decoration: const ShapeDecoration(shape: StadiumBorder(), color: C.text),
    child: Text(j['kind'] == 'calls' ? 'Call' : 'Review', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white)),
  );

  List<Widget> _last() => [
    Text(jobs.isEmpty ? 'Nothing needs you' : '${jobs.length} ${jobs.length == 1 ? 'thing needs' : 'things need'} you', style: const TextStyle(fontSize: 23, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
    if (jobs.isEmpty)
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(everyone ? 'They’ll tell you when something does.' : '${widget.people.first.person['name']} will tell you when something does.', style: const TextStyle(fontSize: 15, height: 1.4, color: C.text2)))
    else
      Flexible(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(top: 10), children: [
          for (final j in jobs)
            InkWell(
              onTap: () => _job(j),
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  everyone ? _StillFace('${j['role']}') : Pic(aiJobs[j['job']]!.pic, size: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(aiJobs[j['job']]!.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(aiJobs[j['job']]!.line(j), style: const TextStyle(fontSize: 13.5, height: 1.35, color: C.text2)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  _button(j),
                ]),
              ),
            ),
        ]),
      ),
  ];

  List<Widget> _tell(DbRow person, AiSlide slide) {
    final mine = jobs.where((j) => j['role'] == person['role']);
    final next = mine.where((j) => j['job'] == slide.job).firstOrNull ?? mine.firstOrNull, live = !_storyStill(context);
    return [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Say(slide, const TextStyle(fontSize: 23, height: 1.25, fontWeight: FontWeight.w500, letterSpacing: -0.4), live: live),
        if (slide.sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(slide.sub, style: const TextStyle(fontSize: 15, height: 1.35, color: C.text2))),
      ]),
      Flexible(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 232), child: AiScene(slide, live: live))),
        ),
      ),
      if (everyone && next != null)
        Material(
          color: C.surface2,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _job(next),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
              child: Row(children: [Expanded(child: Text(aiJobs[next['job']]!.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))), const SizedBox(width: 10), _button(next)]),
            ),
          ),
        )
      else
        const SizedBox.shrink(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
    final wide = size.width > 600, width = wide ? 460.0 : size.width, height = wide ? math.min(900.0, size.height - pad.vertical - 32) : size.height;
    final top = wide ? 0.0 : pad.top, foot = wide ? 0.0 : pad.bottom;
    final person = end ? widget.people.first.person : list[at].person, role = '${person['role']}';
    const white = TextStyle(color: Colors.white);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: Color.fromRGBO(6, 9, 16, wide ? 0.86 : (1 - pull / 500).clamp(0.3, 1)),
        child: Center(
          child: Transform.translate(
            offset: Offset(0, pull),
            child: GestureDetector(
              excludeFromSemantics: true,
              onTapDown: (_) => _stop(() => held = true),
              onTapUp: (d) => _tap(d, width),
              onTapCancel: () => _stop(() => held = false),
              onLongPressStart: (_) => _stop(() => held = true),
              onLongPressEnd: (_) => _stop(() => held = false),
              onVerticalDragStart: (_) => _stop(() => held = true),
              onVerticalDragUpdate: (d) => setState(() => pull = math.max(0, pull + d.delta.dy)),
              onVerticalDragEnd: (d) {
                if (pull > 110 || (pull > 20 && (d.primaryVelocity ?? 0) > 700)) {
                  Navigator.of(context).pop();
                } else {
                  _stop(() => (held = false, pull = 0));
                }
              },
              onVerticalDragCancel: () => _stop(() => (held = false, pull = 0)),
              onHorizontalDragStart: (_) => across = 0,
              onHorizontalDragUpdate: (d) => across += d.delta.dx,
              onHorizontalDragEnd: (_) {
                if (across.abs() > 45) _go(across < 0 ? 1 : -1);
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(wide || pull > 0 ? 32 : 0),
                child: Container(
                  width: width,
                  height: height,
                  color: const Color(0xFF0B0F18),
                  child: Stack(children: [
                    Positioned(left: 0, right: 0, top: 0, height: height * 0.58, child: _Moving(role, key: ValueKey(role), hello: true)),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: top + 110,
                      child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x9E060910), Color(0x00060910)]))),
                    ),
                    // For a screen reader: the same two sides as buttons
                    for (final (next, label) in const [(false, 'Before'), (true, 'Next')])
                      if (next ? !end : at > 0)
                        Positioned(
                          left: next ? width * 0.32 : 0,
                          right: next ? 0 : width * 0.68,
                          top: top + 80,
                          height: 120,
                          child: Semantics(button: true, label: label, onTap: () => _go(next ? 1 : -1), child: const SizedBox.expand()),
                        ),
                    Positioned(
                      left: 14,
                      right: 14,
                      top: top + 10,
                      child: ExcludeSemantics(
                        child: Row(spacing: 5, children: [
                          for (var i = 0; i <= list.length; i++)
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: SizedBox(
                                  height: 3.5,
                                  child: AnimatedBuilder(
                                    animation: bar,
                                    builder: (_, _) => LinearProgressIndicator(value: i < at || (i == at && end) ? 1 : i == at ? bar.value : 0, color: Colors.white, backgroundColor: const Color(0x61FFFFFF)),
                                  ),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 6,
                      top: top + 22,
                      child: Row(children: [
                        if (!(end && everyone)) ...[_StillFace(role, size: 38), const SizedBox(width: 11)],
                        Expanded(
                          child: end && everyone
                              ? Text('Everyone', style: white.copyWith(fontSize: 15.5, fontWeight: FontWeight.w700))
                              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${person['name']}', style: white.copyWith(fontSize: 15.5, height: 1.25, fontWeight: FontWeight.w700)),
                                  Text(aiRoles[role]!.title, style: white.copyWith(fontSize: 12.5, height: 1.25, fontWeight: FontWeight.w500)),
                                ]),
                        ),
                        IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded, color: Colors.white)),
                      ]),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        constraints: BoxConstraints(minHeight: height * 0.5, maxHeight: height * 0.74),
                        padding: EdgeInsets.fromLTRB(22, 26, 22, 22 + foot),
                        decoration: const BoxDecoration(color: C.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
                        child: Semantics(
                          liveRegion: true,
                          container: true,
                          child: KeyedSubtree(
                            key: ValueKey(at),
                            child: end
                                ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: _last())
                                : Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: _tell(person, list[at].slide)),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
