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

// The receptionist's moving portrait; the others' work as a picture until
// they have portraits of their own.
class _Face extends StatelessWidget {
  const _Face(this.role, {this.size = 52});
  final String role;
  final double size;

  @override
  Widget build(BuildContext context) => role == 'receptionist'
      ? EmployeeFace(size: size)
      : Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE9F1FA)),
          child: Pic(aiRoles[role]!.pic, size: size * 0.64),
        );
}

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

// The AI staff: who works here and what they have ready, or who there is to
// hire. Owners, admins and the principal; hiring is the owner's.
class EmployeeScreen extends StatefulWidget {
  const EmployeeScreen({super.key, required this.app});
  final AppState app;

  @override
  State<EmployeeScreen> createState() => _EmployeeScreenState();
}

class _EmployeeScreenState extends State<EmployeeScreen> {
  DbRow? got; // premium, staff, jobs, done
  bool failed = false;

  bool get owner => widget.app.role == 'owner';
  List<DbRow> get staff => _rows(got?['staff']).where((p) => aiRoles.containsKey(p['role'])).toList();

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

  Future<void> _then(Widget sheet) async {
    if (await _sheet(context, sheet)) await _load();
  }

  Future<void> _hire(DbRow p) => _then(HireAi(app: widget.app, person: p, premium: got?['premium'] == true));

  // The seven, from the Hire button once someone works here
  Future<void> _hireMore() async {
    final p = await showModalBottomSheet<DbRow>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (c) => SafeArea(
        top: false,
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), children: [
          const Text('Hire AI staff', style: _title),
          const SizedBox(height: 6),
          _Roles(staff: staff, onPick: (p) => Navigator.pop(c, p)),
        ]),
      ),
    );
    if (p != null && mounted) await _hire(p);
  }

  Widget _job(DbRow j) {
    final kind = aiJobs['${j['job']}']!;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _then(ReviewJob(app: widget.app, job: j)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
            child: Row(children: [
              Pic(kind.pic, size: 38),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(kind.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(kind.line(j), style: const TextStyle(fontSize: 13.5, height: 1.35, color: C.text2)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, size: 22, color: C.text3),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _person(DbRow p, List<DbRow> jobs) {
    final asked = p['status'] == 'asked';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tile(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            _Face('${p['role']}'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p['name']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text('AI ${aiRoles[p['role']]!.title}', style: const TextStyle(fontSize: 13.5, color: C.text2)),
              ]),
            ),
            if (owner) IconButton(tooltip: 'Change ${p['name']}', onPressed: () => _then(ManageAi(app: widget.app, person: p)), icon: const Icon(Icons.edit_outlined, size: 20, color: C.text3)),
          ]),
          if (jobs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 66, top: 4),
              child: Text(asked ? 'Starts once the payment is confirmed' : got?['premium'] != true ? 'Needs the Premium plan' : 'Nothing waiting right now', style: const TextStyle(fontSize: 14, color: C.text2)),
            )
          else ...[const SizedBox(height: 4), for (final j in jobs) _job(j)],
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
  Widget build(BuildContext context) {
    final g = got, all = staff;
    final here = all.where((p) => p['status'] != null).toList();
    final jobs = _rows(g?['jobs']).where((j) => aiJobs.containsKey(j['job'])).toList(), done = _rows(g?['done']);
    return Scaffold(
      backgroundColor: C.appBg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 40), children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: AspectRatio(
              aspectRatio: 1.25,
              child: Stack(fit: StackFit.expand, children: [
                const _Portrait(),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x000C0907), Color(0xB80C0907)]))),
                const Positioned(left: 22, bottom: 18, child: Text('AI staff', style: TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: Colors.white))),
                Positioned(left: 12, top: 12, child: _Round(Icons.arrow_back_rounded, 'Back', () => Navigator.of(context).maybePop())),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          if (failed && g == null)
            Tile(
              onTap: _load,
              child: const Text('Couldn’t load your AI staff. Tap to try again.', style: TextStyle(color: C.text2)),
            )
          else if (g == null)
            const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
          else ...[
            if (here.isEmpty) ...[
              const SizedBox(height: 8),
              Text(owner ? 'Hire AI staff' : 'No AI staff yet', style: _title),
              const SizedBox(height: 10),
              if (owner)
                Tile(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: _Roles(staff: all, onPick: _hire))
              else
                const Text('The school’s owner can hire them here.', style: TextStyle(fontSize: 15, color: C.text2)),
            ] else if (owner && here.length < all.length) ...[
              FilledButton.icon(onPressed: _hireMore, icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Hire AI staff')),
              const SizedBox(height: 14),
            ],
            for (final p in here) _person(p, jobs.where((j) => j['role'] == p['role']).toList()),
            if (done.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Done', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              for (final d in done) _done(d),
            ],
          ],
        ]),
      ),
    );
  }
}

// The seven, each with their price. Those already here say so.
class _Roles extends StatelessWidget {
  const _Roles({required this.staff, required this.onPick});
  final List<DbRow> staff;
  final ValueChanged<DbRow> onPick;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final (i, p) in staff.indexed) ...[
      if (i > 0) const Divider(height: 1, color: C.border),
      InkWell(
        onTap: p['status'] != null ? null : () => onPick(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            _Face('${p['role']}'),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(aiRoles[p['role']]!.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 1),
                Text(monthly(p['price'] as num), style: const TextStyle(fontSize: 13.5, color: C.text2)),
              ]),
            ),
            const SizedBox(width: 8),
            if (p['status'] != null)
              Text(p['status'] == 'working' ? 'Hired' : 'Asked', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.text3))
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                decoration: const ShapeDecoration(shape: StadiumBorder(), color: C.text),
                child: const Text('Hire', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
          ]),
        ),
      ),
    ],
  ]);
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

// Hiring one: what they do, their name, and the price agreed to.
class HireAi extends StatefulWidget {
  const HireAi({super.key, required this.app, required this.person, required this.premium});
  final AppState app;
  final DbRow person;
  final bool premium;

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
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = '$e'.contains('price changed') ? 'The price has changed. Close this and look again.' : 'Couldn’t send that. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final about = aiRoles[role]!, good = goodName(box.text);
    return _SheetBody(
      title: 'AI ${about.title}',
      error: error,
      foot: [
        FilledButton(onPressed: busy || !good ? null : _hire, child: Text(busy ? 'Asking…' : 'Hire ${about.title} at ${monthly(price)}', textAlign: TextAlign.center)),
        const SizedBox(height: 10),
        Text(
          '${widget.premium ? 'Billed every month, on top of Premium.' : 'Needs the Premium plan too.'} We’ll contact you for the payment, then ${good ? cleanName(box.text) : widget.person['name']} starts.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, height: 1.45, color: C.text3),
        ),
      ],
      children: [
        const SizedBox(height: 6),
        _nameRow(role, box, () => setState(() {})),
        const SizedBox(height: 20),
        for (final d in [...about.does, 'Nothing goes out until you approve it'])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              const Icon(Icons.check_rounded, size: 18, color: Color(0xFF41A690)),
              const SizedBox(width: 10),
              Expanded(child: Text(d, style: const TextStyle(fontSize: 15))),
            ]),
          ),
      ],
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
