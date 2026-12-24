import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

// Owners: the first time they open Home, what to call her. "Later" asks again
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
  if (named) return;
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
  late final had = widget.app.employeeName;
  late final box = TextEditingController(text: had);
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
      final name = await nameAiEmployee(widget.app.school.id, cleanName(box.text));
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
            Text(had == null ? 'Name your AI employee' : 'Change her name', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            if (had == null) ...[
              const SizedBox(height: 8),
              const Text('She gets the school’s everyday work ready. You approve it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.4, color: C.text2)),
            ],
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
              child: Text(busy ? 'Saving…' : had != null ? 'Save' : good ? 'Welcome ${cleanName(box.text)}' : 'Welcome her'),
            ),
            TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: Text(had == null ? 'Later' : 'Cancel')),
          ]),
        ),
      ]),
    );
  }
}

Future<void> openEmployee(BuildContext context, AppState app) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EmployeeScreen(app: app)));

// What she has ready, and what was approved lately. Owners, admins and the
// principal; her work needs Premium.
class EmployeeScreen extends StatefulWidget {
  const EmployeeScreen({super.key, required this.app});
  final AppState app;

  @override
  State<EmployeeScreen> createState() => _EmployeeScreenState();
}

class _EmployeeScreenState extends State<EmployeeScreen> {
  DbRow? got; // premium, jobs, done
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

  Future<void> _review(DbRow job) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (_) => ReviewJob(app: widget.app, job: job),
    );
    if (sent == true) await _load();
  }

  static List<DbRow> _rows(Object? v) => [for (final x in v as List? ?? const []) DbRow.from(x as Map)];

  Widget _job(DbRow j, bool premium) {
    final kind = aiJobs['${j['job']}']!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tile(
        onTap: premium ? () => _review(j) : null,
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        child: Row(children: [
          Pic(kind.pic, size: 48),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kind.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(kind.line(j), style: const TextStyle(fontSize: 14, height: 1.4, color: C.text2)),
            ]),
          ),
          const SizedBox(width: 8),
          Icon(premium ? Icons.chevron_right_rounded : Icons.lock_rounded, size: premium ? 22 : 18, color: C.text3),
        ]),
      ),
    );
  }

  Widget _done(DbRow d) {
    final at = DateTime.parse('${d['at']}').toLocal();
    final when = localDay(at) == localDay() ? DateFormat('h:mm a', 'en_IN').format(at).toLowerCase() : DateFormat('d MMM', 'en_IN').format(at);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.check_rounded, size: 18, color: Color(0xFF41A690)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(aiJobs['${d['job']}']?.done(d['count'] as num) ?? '', style: const TextStyle(fontSize: 14.5)),
            Text('${d['by']}, $when', style: const TextStyle(fontSize: 13, color: C.text3)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final app = widget.app, name = app.employeeName, g = got;
      final premium = g?['premium'] == true;
      final jobs = _rows(g?['jobs']).where((j) => aiJobs.containsKey(j['job'])).toList(), done = _rows(g?['done']);
      return Scaffold(
        backgroundColor: C.appBg,
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 40), children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: AspectRatio(
                aspectRatio: 1.02,
                child: Stack(fit: StackFit.expand, children: [
                  const _Portrait(),
                  const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x000C0907), Color(0xB80C0907)]))),
                  Positioned(
                    left: 22,
                    right: 84,
                    bottom: 20,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name ?? 'AI employee', style: const TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: Colors.white)),
                      if (name != null) const Text('AI employee', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.white)),
                    ]),
                  ),
                  Positioned(left: 12, top: 12, child: _Round(Icons.arrow_back_rounded, 'Back', () => Navigator.of(context).maybePop())),
                  if (app.role == 'owner') Positioned(right: 12, bottom: 16, child: _Round(Icons.edit_rounded, name == null ? 'Name her' : 'Change her name', () => nameHer(context, app))),
                ]),
              ),
            ),
            const SizedBox(height: 24),
            Text(g != null && jobs.isEmpty ? 'All caught up' : 'Ready for you', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            const SizedBox(height: 12),
            if (failed && g == null)
              Tile(
                onTap: _load,
                child: const Text('Couldn’t load her work. Tap to try again.', style: TextStyle(color: C.text2)),
              )
            else if (g == null)
              const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (jobs.isEmpty) const Text('Overdue fees, absences and unmarked classes show up here.', style: TextStyle(fontSize: 15, height: 1.4, color: C.text2)),
              for (final j in jobs) _job(j, premium),
              if (!premium) Text('${name ?? 'She'} starts work on the Premium plan.', style: const TextStyle(fontSize: 15, color: C.text2)),
              if (done.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Done', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                for (final d in done) _done(d),
              ],
            ],
          ]),
        ),
      );
    },
  );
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

// One job, before it goes out: who it's for and the words, both changeable.
class ReviewJob extends StatefulWidget {
  const ReviewJob({super.key, required this.app, required this.job});
  final AppState app;
  final DbRow job;

  @override
  State<ReviewJob> createState() => _ReviewJobState();
}

class _ReviewJobState extends State<ReviewJob> {
  late final kind = aiJobs['${widget.job['job']}']!;
  late final people = _EmployeeScreenState._rows(widget.job['students']), classes = _EmployeeScreenState._rows(widget.job['classes']);
  late final box = TextEditingController(text: kind.body?.call(widget.app.school.name));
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
    final toParents = kind.body != null;
    try {
      await runAiJob(widget.app.school.id, '${widget.job['job']}', toParents ? [for (final p in people) if (!off.contains('${p['id']}')) '${p['id']}'] : null, toParents ? box.text.trim() : null);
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

  static const _name = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600), _sub = TextStyle(fontSize: 13, color: C.text3);

  @override
  Widget build(BuildContext context) {
    final toParents = kind.body != null;
    final count = people.length - off.length;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), child: Text(kind.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
          Flexible(
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
              if (toParents) ...[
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
                  subtitle: Text('${p['class']}', style: _sub),
                  secondary: (p['rupees'] as num? ?? 0) > 0 ? Text(rupees(p['rupees'] as num), style: _name) : null,
                ),
              for (final c in classes) ListTile(contentPadding: EdgeInsets.zero, visualDensity: VisualDensity.compact, title: Text('${c['teacher']}', style: _name), subtitle: Text('${c['class']}', style: _sub)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: C.danger))),
              FilledButton(
                onPressed: busy || (toParents && (count == 0 || box.text.trim().isEmpty)) ? null : _approve,
                child: Text(busy ? 'Sending…' : toParents ? 'Approve and send to $count' : 'Approve and remind'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
