import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../data/ai_employee.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _clips = 'https://godview.in/concierge/';

// Reduced motion, or a preview: she stays still.
bool _stillFor(BuildContext context) => MediaQuery.disableAnimationsOf(context) || WidgetsBinding.instance.runtimeType.toString().contains('Test');

// Her small portrait: mostly still, and every so often she tilts her head and
// looks away in thought.
class EmployeeFace extends StatefulWidget {
  const EmployeeFace({super.key, this.size = 52});
  final double size;

  @override
  State<EmployeeFace> createState() => _EmployeeFaceState();
}

class _EmployeeFaceState extends State<EmployeeFace> {
  VideoPlayerController? film;
  Timer? next;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (film != null || _stillFor(context)) return;
    final c = film = VideoPlayerController.asset('assets/employee/face.mp4', videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    unawaited(() async {
      try {
        await c.initialize();
        await c.setVolume(0);
        if (!mounted) return;
        setState(() {});
        void move() {
          if (!mounted) return;
          c.seekTo(Duration.zero).then((_) => mounted ? c.play() : null);
          next = Timer(c.value.duration + const Duration(seconds: 14), move);
        }

        next = Timer(const Duration(milliseconds: 700), move);
      } catch (_) {
        // No player: the still stays
      }
    }());
  }

  @override
  void dispose() {
    next?.cancel();
    film?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipOval(
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/employee/face.jpg', fit: BoxFit.cover),
          if (film?.value.isInitialized ?? false) VideoPlayer(film!),
        ]),
      ),
    ),
  );
}

// Her in her room: one quiet clip after another. hello: she greets first. The
// still sits underneath until the first clip is ready.
class _Portrait extends StatefulWidget {
  const _Portrait({this.hello = false});
  final bool hello;

  @override
  State<_Portrait> createState() => _PortraitState();
}

class _PortraitState extends State<_Portrait> {
  VideoPlayerController? film;
  bool started = false;
  int last = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started || _stillFor(context)) return;
    started = true;
    _play(widget.hello ? 'greet' : 'idle-1');
  }

  Future<void> _play(String clip) async {
    try {
      final file = await DefaultCacheManager().getSingleFile('$_clips$clip.mp4');
      final c = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
      await c.initialize();
      await c.setVolume(0);
      if (!mounted) return await c.dispose();
      var over = false;
      c.addListener(() {
        if (over || !c.value.isCompleted || !mounted) return;
        over = true;
        last = (last + 1 + math.Random().nextInt(2)) % 3;
        _play('idle-${last + 1}');
      });
      await c.play();
      final old = film;
      if (!mounted) return await c.dispose();
      setState(() => film = c);
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    } catch (_) {
      // No internet or no player: the still stays
    }
  }

  @override
  void dispose() {
    film?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const at = Alignment(-0.3, 0);
    final v = film;
    // Scaled a touch: the film has a thin dark line along its top and bottom
    return ExcludeSemantics(
      child: ClipRect(
        child: Transform.scale(
          scale: 1.02,
          child: Stack(fit: StackFit.expand, children: [
            Image.asset('assets/employee/still.jpg', fit: BoxFit.cover, alignment: at),
            if (v != null && v.value.isInitialized) FittedBox(fit: BoxFit.cover, alignment: at, clipBehavior: Clip.hardEdge, child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v))),
          ]),
        ),
      ),
    );
  }
}

// Owners: the first time they open Home, what to call the receptionist. "Later" asks again
// in a few days.
bool _asking = false;
Future<void> askHerName(BuildContext context, AppState app) async {
  if (_asking || app.role != 'owner' || !app.hasEmployee || app.employeeName != null) return;
  final key = 'godview.ai-name:${app.school.id}';
  try {
    final later = (await SharedPreferences.getInstance()).getInt(key) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - later < const Duration(days: 3).inMilliseconds) return;
  } catch (_) {
    // Preference storage is optional.
  }
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
  _asking = true;
  final named = await nameHer(context, app).whenComplete(() => _asking = false);
  if (named) {
    if (context.mounted) await openEmployee(context, app);
    return;
  }
  try {
    await (await SharedPreferences.getInstance()).setInt(key, DateTime.now().millisecondsSinceEpoch);
  } catch (_) {}
}

Future<bool> nameHer(BuildContext context, AppState app) async =>
    await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: C.surface,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => NameHer(app: app),
    ) ??
    false;

class NameHer extends StatefulWidget {
  const NameHer({super.key, required this.app});
  final AppState app;

  @override
  State<NameHer> createState() => _NameHerState();
}

class _NameHerState extends State<NameHer> {
  final box = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || !goodName(box.text)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final name = await nameAi(widget.app.school.id, 'receptionist', cleanName(box.text));
      widget.app.setEmployeeName(name);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save the name. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final good = goodName(box.text);
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(aspectRatio: MediaQuery.viewInsetsOf(context).bottom > 0 ? 2 : 1.2, child: const _Portrait(hello: true)),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Name your AI receptionist', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            const SizedBox(height: 8),
            const Text('The first of your AI staff. They get the work ready, you approve it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.4, color: C.text2)),
            const SizedBox(height: 18),
            TextField(
              controller: box,
              maxLength: 20,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.words,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'Tara, Asha, Mira…', counterText: ''),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: C.danger))),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: good && !busy ? _save : null,
              child: Text(busy ? 'Saving…' : good ? 'Meet ${cleanName(box.text)}' : 'Meet her'),
            ),
            TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Later')),
          ]),
        ),
      ]),
    );
  }
}

Future<void> openEmployee(BuildContext context, AppState app) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EmployeeScreen(app: app)));

// The receptionist's moving portrait; the others' face, or their work as a
// picture until they have one.
class _Face extends StatelessWidget {
  const _Face(this.role, {this.size = 52});
  final String role;
  final double size;

  @override
  Widget build(BuildContext context) => role == 'receptionist'
      ? EmployeeFace(size: size)
      : aiRoles[role]!.photo
      ? ClipOval(child: Image.asset('assets/employee/$role-face.jpg', width: size, height: size, fit: BoxFit.cover, excludeFromSemantics: true))
      : _Dot(aiRoles[role]!.pic, size: size);
}

// A small picture on the round blue
class _Dot extends StatelessWidget {
  const _Dot(this.pic, {this.size = 44});
  final String pic;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE9F1FA)),
    child: Pic(pic, size: size * 0.62),
  );
}

// Any of them, large: the receptionist's clips, the others' film or a still
// that barely moves, or their work in the light of the room they'll have.
class _Moving extends StatefulWidget {
  const _Moving(this.role, {this.hello = false});
  final String role;
  final bool hello;

  @override
  State<_Moving> createState() => _MovingState();
}

class _MovingState extends State<_Moving> with SingleTickerProviderStateMixin {
  late final drift = AnimationController(vsync: this, duration: Duration(seconds: aiRoles[widget.role]!.photo ? 16 : 5));
  late final curve = CurvedAnimation(parent: drift, curve: Curves.easeInOut);
  VideoPlayerController? film;
  bool started = false;

  static const _rooms = {
    'hr': (Color(0xFFDFE8DC), Color(0xFF93A68F)),
    'admissions': (Color(0xFFD8EDF0), Color(0xFF7FB3BD)),
    'academic': (Color(0xFFE6DCCF), Color(0xFF8F8069)),
    'transport': (Color(0xFFF2D9C8), Color(0xFFBD8A72)),
    'sales': (Color(0xFFDFE6EE), Color(0xFF8D9DB1)),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started || widget.role == 'receptionist' || _stillFor(context)) return;
    started = true;
    drift.repeat(reverse: true);
    if (aiRoles[widget.role]!.film) _play();
  }

  Future<void> _play() async {
    try {
      final file = await DefaultCacheManager().getSingleFile('https://godview.in/staff/${widget.role}.mp4');
      final c = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(true);
      if (!mounted) return await c.dispose();
      setState(() => film = c);
      await c.play();
    } catch (_) {
      // No internet or no player: the still stays
    }
  }

  @override
  void dispose() {
    curve.dispose();
    drift.dispose();
    film?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.role == 'receptionist') return _Portrait(hello: widget.hello);
    final r = aiRoles[widget.role]!, v = film;
    final at = Alignment(r.focus * 2 - 1, 0);
    if (v != null) return ExcludeSemantics(child: FittedBox(fit: BoxFit.cover, alignment: at, clipBehavior: Clip.hardEdge, child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v))));
    if (r.photo) {
      return ExcludeSemantics(
        child: ClipRect(
          child: ScaleTransition(
            alignment: const Alignment(-0.2, -0.4),
            scale: Tween(begin: 1.0, end: 1.08).animate(curve),
            child: Image.asset('assets/employee/${widget.role}.jpg', fit: BoxFit.cover, alignment: at),
          ),
        ),
      );
    }
    final (light, deep) = _rooms[widget.role] ?? (const Color(0xFFE9DCCB), const Color(0xFFBFA88B));
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [light, deep])),
        child: LayoutBuilder(
          builder: (context, box) => Align(
            alignment: const Alignment(0, -0.5),
            child: SlideTransition(position: Tween(begin: Offset.zero, end: const Offset(0, -0.08)).animate(curve), child: Pic(r.pic, size: box.biggest.shortestSide * 0.42)),
          ),
        ),
      ),
    );
  }
}

const _shade = DecoratedBox(
  decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment(0, -0.1), end: Alignment.bottomCenter, colors: [Color(0x000C0907), Color(0xC70C0907)])),
);

List<DbRow> _rows(Object? v) => [for (final x in v as List? ?? const []) DbRow.from(x as Map)];

Future<bool> _sheet(BuildContext context, Widget child) async =>
    await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (_) => child,
    ) ??
    false;

const _title = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4);

// The AI staff, each as a card: who works here, then who there is to hire.
// Owners, admins and the principal; hiring is the owner's.
class EmployeeScreen extends StatefulWidget {
  const EmployeeScreen({super.key, required this.app});
  final AppState app;

  @override
  State<EmployeeScreen> createState() => _EmployeeScreenState();
}

class _EmployeeScreenState extends State<EmployeeScreen> {
  DbRow? got; // premium, staff, jobs
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await aiEmployeeJobs(widget.app.school.id);
      if (mounted) {
        setState(() {
          got = r;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _open(String role) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AiPersonScreen(app: widget.app, role: role, first: got!)));
    if (mounted) await _load();
  }

  Widget _card(DbRow p) {
    final role = '${p['role']}', r = aiRoles[role]!, status = p['status'];
    final ready = _rows(got?['jobs']).where((j) => j['role'] == role && aiJobs.containsKey(j['job'])).length;
    const white = TextStyle(color: Colors.white);
    return Semantics(
      button: true,
      child: Material(
        color: const Color(0xFFCDBFAE),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          _Moving(role),
          _shade,
          Positioned(
            left: 14,
            right: 14,
            bottom: 14,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(status != null ? '${p['name']}' : r.title, style: white.copyWith(fontSize: 17, height: 1.2, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(status != null ? r.title : r.about, style: white.copyWith(fontSize: 13, height: 1.35)),
              if (status == null) Padding(padding: const EdgeInsets.only(top: 5), child: Text(monthly(p['price'] as num), style: white.copyWith(fontSize: 13, fontWeight: FontWeight.w600))),
            ]),
          ),
          if (status == null)
            const Positioned(top: 10, right: 10, child: _Tag('Hire'))
          else if (status == 'asked')
            const Positioned(top: 10, left: 10, child: _Tag('Waiting for payment'))
          else if (ready > 0)
            Positioned(top: 10, left: 10, child: _Tag('$ready to approve', live: true)),
          Positioned.fill(child: Material(type: MaterialType.transparency, child: InkWell(onTap: () => _open(role)))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = got, owner = widget.app.role == 'owner';
    final all = _rows(g?['staff']).where((p) => aiRoles.containsKey(p['role'])).toList();
    final shown = [...all.where((p) => p['status'] != null), if (owner) ...all.where((p) => p['status'] == null)];
    return Scaffold(
      backgroundColor: C.appBg,
      appBar: AppBar(title: const Text('AI staff')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: g != null && shown.isNotEmpty
            ? GridView.extent(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                maxCrossAxisExtent: 260,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 2 / 3,
                children: [for (final p in shown) KeyedSubtree(key: ValueKey(p['role']), child: _card(p))],
              )
            : ListView(padding: const EdgeInsets.all(16), children: [
                if (failed)
                  Tile(onTap: _load, child: const Text('Couldn’t load your AI staff. Tap to try again.', style: TextStyle(color: C.text2)))
                else if (g == null)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
                else
                  const Text('The school’s owner can hire them here.', style: TextStyle(fontSize: 15, color: C.text2)),
              ]),
      ),
    );
  }
}

// On a card: what it's waiting for. live: a green dot that pulses.
class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.live = false});
  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: const ShapeDecoration(shape: StadiumBorder(), color: Color(0xEBFFFFFF)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (live) const Padding(padding: EdgeInsets.only(right: 7), child: _Pulse()),
      Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
    ]),
  );
}

class _Pulse extends StatefulWidget {
  const _Pulse();

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_stillFor(context) && !c.isAnimating) c.repeat();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (_, _) => Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF2FA57F),
        boxShadow: [BoxShadow(color: const Color(0xFF2FA57F).withValues(alpha: 0.5 * (1 - c.value)), spreadRadius: 8 * c.value)],
      ),
    ),
  );
}

// One of them: their portrait, what they do with what is waiting now, the
// cost, and below it everything they've done.
class AiPersonScreen extends StatefulWidget {
  const AiPersonScreen({super.key, required this.app, required this.role, required this.first});
  final AppState app;
  final String role;
  final DbRow first; // as the cards had it

  @override
  State<AiPersonScreen> createState() => _AiPersonScreenState();
}

class _AiPersonScreenState extends State<AiPersonScreen> {
  late DbRow got = widget.first;
  DbRow? past; // since, month, done

  AiRole get about => aiRoles[widget.role]!;
  DbRow get person => _rows(got['staff']).firstWhere((p) => p['role'] == widget.role);

  @override
  void initState() {
    super.initState();
    _history();
  }

  Future<void> _history() async {
    try {
      final r = await aiHistory(widget.app.school.id, widget.role);
      if (mounted) setState(() => past = r);
    } catch (_) {
      // Their page stands without it
    }
  }

  Future<void> _load() async {
    unawaited(_history());
    try {
      final r = await aiEmployeeJobs(widget.app.school.id);
      if (mounted) setState(() => got = r);
    } catch (_) {
      // What was there stays
    }
  }

  Future<void> _then(Widget sheet) async {
    if (await _sheet(context, sheet)) await _load();
  }

  Widget _task(String job, DbRow? j) {
    final kind = aiJobs[job]!;
    if (j == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 11, 12, 11),
        child: Row(children: [
          Pic(kind.pic, size: 28),
          const SizedBox(width: 20),
          Expanded(child: Text(about.does[job]!, style: const TextStyle(fontSize: 15, height: 1.35, color: C.text2))),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _then(ReviewJob(app: widget.app, job: j)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(children: [
              Pic(kind.pic, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(kind.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(kind.line(j), style: const TextStyle(fontSize: 13.5, height: 1.35, color: C.text2)),
                ]),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                decoration: const ShapeDecoration(shape: StadiumBorder(), color: C.text),
                child: const Text('Review', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = person, status = p['status'], owner = widget.app.role == 'owner', premium = got['premium'] == true;
    final ready = {for (final j in _rows(got['jobs'])) if (j['role'] == widget.role && aiJobs.containsKey(j['job'])) '${j['job']}': j};
    final h = past;
    return Scaffold(
      backgroundColor: C.appBg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 40), children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: AspectRatio(
              aspectRatio: 1.05,
              child: Stack(fit: StackFit.expand, children: [
                _Moving(widget.role, hello: true),
                _shade,
                Positioned(
                  left: 22,
                  right: 22,
                  bottom: 18,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(status != null ? '${p['name']}' : about.title, style: const TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: Colors.white)),
                    const SizedBox(height: 3),
                    Text(status != null ? 'AI ${about.title}' : about.about, style: const TextStyle(fontSize: 15.5, color: Colors.white)),
                  ]),
                ),
                Positioned(left: 12, top: 12, child: _Round(Icons.arrow_back_rounded, 'Back', () => Navigator.of(context).maybePop())),
                if (owner && status != null) Positioned(right: 12, top: 12, child: _Round(Icons.edit_outlined, 'Change ${p['name']}', () => _then(ManageAi(app: widget.app, person: p)))),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Tile(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final job in ready.keys) _task(job, ready[job]),
              for (final job in about.does.keys)
                if (!ready.containsKey(job)) _task(job, null),
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: C.border)),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 2, children: [
                    Text(monthly(p['price'] as num), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    Text(
                      status == 'asked' ? 'Starts once the payment is confirmed' : !premium ? 'Needs the Premium plan' : ready.isNotEmpty ? 'Waiting for your approval' : 'All caught up',
                      style: const TextStyle(fontSize: 14, color: C.text2),
                    ),
                  ]),
                )
              else
                HireAi(app: widget.app, person: p, premium: premium, onDone: _load),
            ]),
          ),
          if (status == 'working' && h != null) ...[const SizedBox(height: 14), _History(past: h, person: p)],
        ]),
      ),
    );
  }
}

// What was done, newest first down a line, with what came of it
class _History extends StatelessWidget {
  const _History({required this.past, required this.person});
  final DbRow past, person;

  static String _day(DateTime at) => switch (localDay()) {
    final now when now == localDay(at) => 'Today',
    _ when localDay(DateTime.now().subtract(const Duration(days: 1))) == localDay(at) => 'Yesterday',
    _ => DateFormat('d MMM', 'en_IN').format(at),
  };

  @override
  Widget build(BuildContext context) {
    final done = _rows(past['done']).where((d) => aiJobs.containsKey(d['job'])).toList();
    final month = monthFigures(past['month'] as Map? ?? const {});
    final since = past['since'] == null ? null : DateTime.parse('${past['since']}').toLocal();
    const quiet = TextStyle(fontSize: 13, color: C.text3);
    String? day;
    Widget step(DateTime at, Widget dot, List<Widget> words, {bool last = false}) {
      final now = _day(at), fresh = now != day;
      day = now;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (fresh) Padding(padding: const EdgeInsets.only(top: 18, bottom: 12), child: Text(now, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Column(children: [dot, if (!last) Expanded(child: Container(width: 2, color: C.border))]),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 18),
                child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: words)),
              ),
            ),
          ]),
        ),
      ]);
    }

    Widget did(DbRow d, bool last) {
      final at = DateTime.parse('${d['at']}').toLocal(), names = [for (final n in d['names'] as List? ?? const []) '$n'];
      final more = (d['count'] as num) - names.length, good = cameOf(d);
      return step(at, _Dot(aiJobs[d['job']]!.pic), last: last, [
        Text(aiJobs[d['job']]!.done(d['count'] as num), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        if (names.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text('${names.join(', ')}${more > 0 ? ' and $more more' : ''}', style: const TextStyle(fontSize: 14, height: 1.35, color: C.text2))),
        if (good.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6, bottom: 2),
            padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
            decoration: const ShapeDecoration(shape: StadiumBorder(), color: Color(0xFFE5F4EE)),
            child: Text.rich(TextSpan(children: [const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.check_rounded, size: 15, color: Color(0xFF1C6B50)))), TextSpan(text: good)]), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1C6B50))),
          ),
        Padding(padding: const EdgeInsets.only(top: 3), child: Text('${DateFormat('h:mm a', 'en_IN').format(at).toLowerCase()}, approved by ${d['by']}', style: quiet)),
      ]);
    }

    return Tile(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('History', style: _title),
        if (month.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('This month', style: quiet),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, (figure, words)) in month.indexed) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(figure, style: const TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
                  Text(words, style: const TextStyle(fontSize: 12.5, height: 1.35, color: C.text2)),
                ]),
              ),
            ],
          ]),
        ],
        for (final (i, d) in done.indexed) did(d, since == null && i == done.length - 1),
        if (since != null) step(since, _Face('${person['role']}', size: 44), last: true, [Text('${person['name']} started work', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))]),
      ]),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    style: IconButton.styleFrom(backgroundColor: const Color(0x590C0907), foregroundColor: Colors.white, minimumSize: const Size.square(44)),
    icon: Icon(icon, size: 20),
  );
}

// What every sheet here shares: a title, what scrolls, and its buttons.
class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.title, required this.children, required this.foot, this.error});
  final String title;
  final List<Widget> children, foot;
  final String? error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), child: Text(title, style: _title)),
        Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: children)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: C.danger))),
            ...foot,
          ]),
        ),
      ]),
    ),
  );
}

Widget _nameRow(String role, TextEditingController box, VoidCallback changed) => Row(children: [
  _Face(role, size: 72),
  const SizedBox(width: 16),
  Expanded(
    child: TextField(
      controller: box,
      maxLength: 20,
      textCapitalization: TextCapitalization.words,
      autocorrect: false,
      decoration: const InputDecoration(labelText: 'Name', counterText: ''),
      onChanged: (_) => changed(),
    ),
  ),
]);

// Hiring them, on their page: their name, and the price agreed to.
class HireAi extends StatefulWidget {
  const HireAi({super.key, required this.app, required this.person, required this.premium, required this.onDone});
  final AppState app;
  final DbRow person;
  final bool premium;
  final VoidCallback onDone;

  @override
  State<HireAi> createState() => _HireAiState();
}

class _HireAiState extends State<HireAi> {
  late final String role = '${widget.person['role']}';
  late final int price = (widget.person['price'] as num).toInt();
  late final box = TextEditingController(text: '${widget.person['name']}');
  bool busy = false;
  String? error;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  Future<void> _hire() async {
    setState(() {
      busy = true;
      error = null;
    });
    final name = cleanName(box.text);
    try {
      await hireAi(widget.app.school.id, role, name, price);
      if (role == 'receptionist') widget.app.setEmployeeName(name);
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = '$e'.contains('price changed') ? 'The price has changed. Go back and look again.' : 'Couldn’t send that. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final good = goodName(box.text);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: box,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Name', counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: C.danger))),
        const SizedBox(height: 12),
        FilledButton(onPressed: busy || !good ? null : _hire, child: Text(busy ? 'Asking…' : 'Hire at ${monthly(price)}', textAlign: TextAlign.center)),
        const SizedBox(height: 10),
        Text(
          '${widget.premium ? 'Billed every month, on top of Premium.' : 'Needs the Premium plan too.'} We’ll contact you for the payment, then ${good ? cleanName(box.text) : widget.person['name']} starts.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, height: 1.45, color: C.text3),
        ),
      ]),
    );
  }
}

// One of the staff, for the owner: a new name, or goodbye.
class ManageAi extends StatefulWidget {
  const ManageAi({super.key, required this.app, required this.person});
  final AppState app;
  final DbRow person;

  @override
  State<ManageAi> createState() => _ManageAiState();
}

class _ManageAiState extends State<ManageAi> {
  late final String role = '${widget.person['role']}', had = '${widget.person['name']}';
  late final box = TextEditingController(text: had);
  bool sure = false, busy = false;
  String? error;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Couldn’t save that. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final asked = widget.person['status'] == 'asked', name = cleanName(box.text);
    return _SheetBody(
      title: 'AI ${aiRoles[role]!.title}',
      error: error,
      foot: [
        FilledButton(
          onPressed: busy || !goodName(name) || name == had
              ? null
              : () => _run(() async {
                  await nameAi(widget.app.school.id, role, name);
                  if (role == 'receptionist') widget.app.setEmployeeName(name);
                }),
          child: Text(busy ? 'Saving…' : 'Save'),
        ),
        TextButton(
          onPressed: busy ? null : () => sure || asked ? _run(() => letGoAi(widget.app.school.id, role)) : setState(() => sure = true),
          child: Text(asked ? 'Take back the request' : sure ? 'Yes, $had stops today' : 'Let $had go', style: const TextStyle(color: C.danger)),
        ),
      ],
      children: [const SizedBox(height: 6), _nameRow(role, box, () => setState(() {}))],
    );
  }
}

// One job, before it goes out: who it's for and the words, both changeable.
class ReviewJob extends StatefulWidget {
  const ReviewJob({super.key, required this.app, required this.job});
  final AppState app;
  final DbRow job;

  @override
  State<ReviewJob> createState() => _ReviewJobState();
}

class _ReviewJobState extends State<ReviewJob> {
  late final words = aiJobs['${widget.job['job']}']!;
  late final String kind = '${widget.job['kind']}';
  late final people = _rows(widget.job['people']);
  late final box = TextEditingController(text: words.body?.call(widget.app.school.name));
  final off = <String>{};
  bool busy = false;
  String? error;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await runAiJob(widget.app.school.id, '${widget.job['job']}', [for (final p in people) if (!off.contains('${p['id']}')) '${p['id']}'], kind == 'parents' ? box.text.trim() : null);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if ('$e'.contains('done already')) return Navigator.pop(context, true);
      setState(() {
        busy = false;
        error = 'That didn’t go out. Try again.';
      });
    }
  }

  Future<void> _whatsApp(String phone) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final ten = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    await launchUrl(Uri.parse('https://wa.me/91$ten?text=${Uri.encodeComponent(box.text)}'), mode: LaunchMode.externalApplication);
  }

  static const _name = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600), _sub = TextStyle(fontSize: 13, color: C.text3);

  @override
  Widget build(BuildContext context) {
    final count = people.length - off.length;
    return _SheetBody(
      title: words.title,
      error: error,
      foot: [
        FilledButton(onPressed: busy || count == 0 || (words.body != null && box.text.trim().isEmpty) ? null : _approve, child: Text(busy ? 'Working…' : approveWords(kind, count))),
      ],
      children: [
        if (words.body != null) ...[
          TextField(controller: box, minLines: 5, maxLines: 9, maxLength: 2000, decoration: const InputDecoration(counterText: ''), style: const TextStyle(fontSize: 15, height: 1.45), onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
        ],
        for (final p in people)
          CheckboxListTile(
            value: !off.contains('${p['id']}'),
            onChanged: (on) => setState(() => on == true ? off.remove('${p['id']}') : off.add('${p['id']}')),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            title: Text('${p['name']}', style: _name),
            subtitle: p['sub'] == null ? null : Text('${p['sub']}', style: _sub),
            secondary: p['phone'] != null
                ? TextButton(onPressed: () => _whatsApp('${p['phone']}'), child: const Text('WhatsApp'))
                : (p['rupees'] as num? ?? 0) > 0
                ? Text(rupees(p['rupees'] as num), style: _name)
                : null,
          ),
      ],
    );
  }
}
