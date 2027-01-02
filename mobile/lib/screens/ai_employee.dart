import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../data/ai_employee.dart';
import '../data/ai_story.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../data/wa_papers.dart';
import '../theme.dart';
import '../widgets/ai_scenes.dart';
import '../widgets/common.dart';
import '../widgets/upi_claims.dart' show confirmUpi, rejectUpi;

part 'ai_auto.dart';
part 'ai_desk.dart';
part 'ai_chat.dart';
part 'ai_check.dart';
part 'ai_inbox.dart';
part 'ai_mail.dart';
part 'ai_story.dart';
part 'ai_work.dart';

const _site = 'https://godview.in';

// Reduced motion, or a preview: she stays still.
bool _stillFor(BuildContext context) => MediaQuery.disableAnimationsOf(context) || WidgetsBinding.instance.runtimeType.toString().contains('Test');

// Her small portrait: mostly still, and every so often she tilts her head and
// looks away in thought. team: all of them in turn instead, always moving.
class EmployeeFace extends StatefulWidget {
  const EmployeeFace({super.key, this.size = 52, this.team = false});
  final double size;
  final bool team;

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
    final c = film = VideoPlayerController.asset('assets/employee/${widget.team ? 'team' : 'face'}.mp4', videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    unawaited(() async {
      try {
        await c.initialize();
        await c.setVolume(0);
        if (!mounted) return;
        setState(() {});
        if (widget.team) {
          await c.setLooping(true);
          return await c.play();
        }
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
          Image.asset('assets/employee/${widget.team ? 'team' : 'face'}.jpg', fit: BoxFit.cover),
          if (film?.value.isInitialized ?? false) VideoPlayer(film!),
        ]),
      ),
    ),
  );
}

// How many clips each of them has. On the website, so more can come without
// a new app; asked for once.
Future<Map>? _counts;
Future<Map> _clipCounts() => _counts ??= () async {
  try {
    final file = await DefaultCacheManager().getSingleFile('$_site/staff/clips.json');
    return jsonDecode(await file.readAsString()) as Map;
  } catch (_) {
    _counts = null; // ask again next time
    return const {};
  }
}();

// Any of them in their room, large: one quiet clip after another in a changing
// order, over their still, which every clip starts and ends on. hello: the
// receptionist greets first. card: the small films.
class _Moving extends StatefulWidget {
  const _Moving(this.role, {super.key, this.hello = false, this.card = false});
  final String role;
  final bool hello, card;

  @override
  State<_Moving> createState() => _MovingState();
}

class _MovingState extends State<_Moving> {
  VideoPlayerController? film, last; // last: under the new one while it fades in
  VideoPlayerController? coming; // the next, on its first picture
  Timer? soon, gone;
  bool started = false;
  int count = 1, now = 0;
  String version = ''; // new when their films are

  bool get her => widget.role == 'receptionist';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started || aiRoles[widget.role]!.pic != null || _stillFor(context)) return;
    started = true;
    unawaited(() async {
      if (her) {
        count = 3;
      } else {
        final clips = await _clipCounts();
        count = (clips[widget.role] as num? ?? 1).toInt();
        if (clips['v'] case final Map v when v[widget.role] != null) version = '?v=${v[widget.role]}';
      }
      if (mounted) await _play(her && widget.hello ? 'greet' : null);
    }());
  }

  String _next() {
    now = nextClip(now, count);
    return her ? '$_site/concierge/idle-$now.mp4' : '$_site/staff/${widget.role}${now > 1 ? '-$now' : ''}${widget.card ? '-card' : ''}.mp4$version';
  }

  Future<VideoPlayerController?> _open(String url) async {
    final file = await DefaultCacheManager().getSingleFile(url);
    if (!mounted) return null;
    final c = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await c.initialize();
      await c.setVolume(0);
    } catch (_) {
      await c.dispose();
      rethrow;
    }
    if (mounted) return c;
    await c.dispose();
    return null;
  }

  // The next clip opens shortly before this one ends, and fades in over its last
  // picture once it is moving: nothing blank shows in between, and only two
  // films are open for a moment.
  Future<void> _play([String? once]) async {
    try {
      final c = await _open(once == null ? _next() : '$_site/concierge/$once.mp4');
      if (c == null) return;
      // The first starts at another moment for each, so nobody moves in unison
      if (once == null) await c.seekTo(Duration(milliseconds: aiRoles.keys.toList().indexOf(widget.role) * 2900 % math.max(1, c.value.duration.inMilliseconds)));
      if (!mounted) return await c.dispose();
      await _start(c);
    } catch (_) {
      // No internet or no player: the still stays
    }
  }

  Future<void> _start(VideoPlayerController c) async {
    coming = null;
    var over = false, shown = false;
    void look() {
      if (!mounted || !c.value.isInitialized) return;
      if (!shown && c.value.isPlaying && c.value.position > Duration.zero) {
        shown = true;
        final old = film;
        setState(() {
          last = old;
          film = c;
        });
        gone?.cancel();
        gone = Timer(const Duration(milliseconds: 420), () {
          if (!mounted) return;
          setState(() => last = null);
          WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
        });
        soon?.cancel();
        final left = c.value.duration - c.value.position - const Duration(milliseconds: 1600);
        soon = Timer(left < const Duration(milliseconds: 500) ? const Duration(milliseconds: 500) : left, _ready);
      }
      if (over || !c.value.isCompleted) return;
      over = true;
      _follow(c);
    }

    c.addListener(look);
    await c.play();
  }

  Future<void>? _opening;
  Future<void> _ready() => _opening = () async {
    try {
      coming = await _open(_next());
    } catch (_) {
      // The one that ended plays again
    }
  }();

  Future<void> _follow(VideoPlayerController ended) async {
    await _opening;
    final next = coming;
    if (!mounted) return;
    if (next != null) return _start(next);
    await ended.dispose();
    film = null;
    if (mounted) await _play();
  }

  @override
  void dispose() {
    soon?.cancel();
    gone?.cancel();
    film?.dispose();
    last?.dispose();
    coming?.dispose();
    super.dispose();
  }

  Widget _picture(VideoPlayerController v, Alignment at) => FittedBox(
    fit: BoxFit.cover,
    alignment: at,
    clipBehavior: Clip.hardEdge,
    child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v)),
  );

  @override
  Widget build(BuildContext context) {
    final at = her ? const Alignment(-0.3, 0) : Alignment.topCenter; // tall ones keep the head
    final v = film;
    return ExcludeSemantics(
      child: ClipRect(
        child: Transform.scale(
          scale: her ? 1.02 : 1, // her film has a thin dark line along its top and bottom
          child: Stack(fit: StackFit.expand, children: [
            if (aiRoles[widget.role]!.pic case final pic?)
              Container(color: const Color(0xFFCDBFAE), alignment: const Alignment(0, -0.35), child: Pic(pic, size: widget.card ? 84 : 150))
            else
              Image.asset('assets/employee/${her ? 'still' : widget.role}.jpg', fit: BoxFit.cover, alignment: at),
            if (last case final old?) KeyedSubtree(key: ObjectKey(old), child: _picture(old, at)),
            if (v != null)
              KeyedSubtree(
                key: ObjectKey(v),
                child: TweenAnimationBuilder(tween: Tween(begin: 0.0, end: 1.0), duration: const Duration(milliseconds: 320), builder: (_, x, child) => Opacity(opacity: x, child: child), child: _picture(v, at)),
              ),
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
        AspectRatio(aspectRatio: MediaQuery.viewInsetsOf(context).bottom > 0 ? 2 : 1.2, child: const _Moving('receptionist', hello: true)),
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

// brief: play everyone's day at once (the morning notification)
Future<void> openEmployee(BuildContext context, AppState app, {bool brief = false}) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => EmployeeScreen(app: app, brief: brief)));

// The receptionist's moving portrait, or the others' face
class _Face extends StatelessWidget {
  const _Face(this.role, {this.size = 52});
  final String role;
  final double size;

  @override
  Widget build(BuildContext context) => role == 'receptionist'
      ? EmployeeFace(size: size)
      : aiRoles[role]!.pic != null
      ? _Dot(aiRoles[role]!.pic!, size: size)
      : ClipOval(child: Image.asset('assets/employee/$role-face.jpg', width: size, height: size, fit: BoxFit.cover, excludeFromSemantics: true));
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
    child: Pic(pic, size: size * 0.61),
  );
}

const _shade = DecoratedBox(
  decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment(0, -0.1), end: Alignment.bottomCenter, colors: [Color(0x000C0907), Color(0xC70C0907)])),
);

List<DbRow> _rows(Object? v) => [for (final x in v as List? ?? const []) DbRow.from(x as Map)];

Future<T?> _lift<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: C.surface,
  builder: (_) => child,
);
Future<bool> _sheet(BuildContext context, Widget child) async => await _lift<bool>(context, child) ?? false;

// Who works here, by role
Map<String, String> _names(DbRow? got) => {for (final p in _rows(got?['staff'])) if (p['status'] == 'working') '${p['role']}': '${p['name']}'};

const _title = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4);

// The AI staff, each as a card: who works here, then who there is to hire.
// Owners, admins and the principal; hiring is the owner's.
class EmployeeScreen extends StatefulWidget {
  const EmployeeScreen({super.key, required this.app, this.brief = false});
  final AppState app;
  final bool brief;

  @override
  State<EmployeeScreen> createState() => _EmployeeScreenState();
}

class _EmployeeScreenState extends State<EmployeeScreen> {
  DbRow? got; // premium, staff, jobs
  DbRow? box; // the school's email: admin, address, mails
  DbRow? talk; // its WhatsApp: admin, number, chats
  List<DbRow> autos = const []; // what they may do by themselves
  List<DbRow>? tells; // what each of them has to tell
  late bool play = widget.brief; // as soon as it's here
  bool failed = false, team = false, expanded = false, briefSeen = true;
  String? picked;
  int chatRequest = 0;
  Timer? poll;

  @override
  void initState() {
    super.initState();
    _load();
    poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (talk?['number'] != null && (ModalRoute.of(context)?.isCurrent ?? true) && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_talk());
      }
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  Future<void> _post() async {
    try {
      final r = await schoolMail(widget.app.school.id);
      if (mounted) setState(() => box = r);
    } catch (_) {
      // The cards stand without it
    }
  }

  Future<void> _tell() async {
    try {
      final r = await aiBrief(widget.app.school.id);
      if (!mounted) return;
      setState(() => tells = r);
      _asked();
      final seen = await playedToday(widget.app.school.id, ['all']);
      if (mounted && seen.contains('all') != briefSeen) setState(() => briefSeen = !briefSeen);
    } catch (_) {
      // The cards stand without it
    }
  }

  // A slide from each who works here
  List<AiTeller> get _people => [
    if (got?['premium'] == true)
      for (final p in _rows(got?['staff']))
        if (p['status'] == 'working' && aiRoles.containsKey(p['role']))
          if (slidesOf((tells ?? const []).where((t) => t['role'] == p['role']).firstOrNull) case [final first, ...]) (person: p, slides: [first]),
  ];

  void _asked() {
    if (!play || got == null || tells == null) return;
    play = false;
    if (_people.isNotEmpty && (ModalRoute.of(context)?.isCurrent ?? true)) _playAll();
  }

  Future<void> _playAll() async {
    final people = _people;
    List<DbRow> jobs() => [for (final j in _rows(got?['jobs'])) if (aiJobs.containsKey(j['job']) && people.any((p) => p.person['role'] == j['role'])) j];
    unawaited(setPlayed(widget.app.school.id, 'all'));
    setState(() => briefSeen = true);
    await _playStory(
      context,
      people: people,
      jobs: jobs(),
      onJob: (over, j) async {
        await _sheet(over, _workOn(widget.app, j, talk));
        if (mounted) await _load();
        return jobs();
      },
    );
  }

  Future<void> _auto() async {
    try {
      final r = await aiAutos(widget.app.school.id);
      if (mounted) setState(() => autos = r);
    } catch (_) {
      // The page stands without it
    }
  }

  Future<void> _automations(List<DbRow> staff) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AutoScreen(app: widget.app, staff: staff, first: autos, talk: talk)));
    if (mounted) await _load();
  }

  Future<void> _talk() async {
    final request = ++chatRequest;
    try {
      final r = await schoolChats(widget.app.school.id);
      if (mounted && request == chatRequest) setState(() => talk = r);
    } catch (_) {
      // The same
    }
  }

  Future<void> _briefOnWa() async {
    await _sheet(context, BriefOnWa(school: widget.app.school.id, brief: DbRow.from(talk!['brief'] as Map)));
    if (mounted) await _talk();
  }

  Future<void> _inbox() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WaInbox(app: widget.app)));
    if (mounted) await _talk();
  }

  Future<void> _setUp() async {
    await _sheet(context, MailSetup(app: widget.app, box: box!));
    if (mounted) await _post();
  }

  // The list, then the one tapped, then the list again until it's closed
  Future<void> _sort() async {
    while (true) {
      if (!mounted) return;
      final m = await _lift<DbRow>(context, SortMail(mails: [for (final m in _rows(box?['mails'])) if (m['role'] == null) m]));
      if (m == null || !mounted) return;
      if (await _sheet(context, OneMail(app: widget.app, mail: m, admin: box?['admin'] == true, names: _names(got)))) return _post();
    }
  }

  Future<void> _load() async {
    unawaited(_post());
    unawaited(_tell());
    unawaited(_talk());
    unawaited(_auto());
    try {
      final r = await aiEmployeeJobs(widget.app.school.id);
      if (mounted) {
        setState(() {
          got = r;
          failed = false;
        });
        _asked();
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
    final mine = _rows(got?['jobs']).where((j) => j['role'] == role && aiJobs.containsKey(j['job']));
    final ready = mine.where((j) => j['kind'] != 'calls').length, calls = mine.where((j) => j['kind'] == 'calls').fold<num>(0, (a, j) => a + (j['count'] as num));
    final post = _rows(box?['mails']).where((m) => m['role'] == role).length;
    final asks = _rows(talk?['chats']).where((c) => c['role'] == role).length;
    final waits = asks > 0 ? '$asks to answer' : ready > 0 ? '$ready to approve' : calls > 0 ? '$calls to call' : post > 0 ? '$post new ${post == 1 ? 'email' : 'emails'}' : null;
    const white = TextStyle(color: Colors.white);
    return Semantics(
      button: true,
      child: Material(
        color: const Color(0xFFCDBFAE),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          _Moving(role, card: true),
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
          else if (waits != null)
            Positioned(top: 10, left: 10, child: _Tag(waits, live: true)),
          Positioned.fill(child: Material(type: MaterialType.transparency, child: InkWell(onTap: () => _open(role)))),
        ]),
      ),
    );
  }

  Future<void> _connections() async {
    final choice = await _lift<String>(context, _SheetBody(title: 'Connections', foot: const [], children: [
      if (talk?['number'] != null)
        ListTile(leading: const WaIcon(size: 26), title: const Text('WhatsApp inbox'), subtitle: Text('${talk!['number']}'), onTap: () => Navigator.pop(context, 'inbox')),
      if (box?['admin'] == true)
        ListTile(leading: const Icon(Icons.mail_outline_rounded), title: const Text('School email'), subtitle: Text('${box!['address'] ?? 'Set up Gmail forwarding'}'), onTap: () => Navigator.pop(context, 'email')),
      if (talk?['brief'] != null)
        ListTile(leading: const Icon(Icons.notifications_none_rounded), title: const Text('Your brief on WhatsApp'), subtitle: Text((talk!['brief'] as Map)['on'] == true ? 'On' : 'Off'), onTap: () => Navigator.pop(context, 'updates')),
    ]));
    if (!mounted) return;
    if (choice == 'inbox') await _inbox();
    if (choice == 'email') await _setUp();
    if (choice == 'updates') await _briefOnWa();
  }

  Future<void> _review(_Decision item) async {
    final app = widget.app;
    if (item.kind == 'sort') return _sort();
    if (item.kind == 'chat') {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WaChat(app: app, chat: item.row)));
      if (mounted) await _talk();
      return;
    }
    await _sheet(context, switch (item.kind) {
      'auto' => AutoSheet(app: app, auto: item.row, talk: talk),
      'mail' => OneMail(app: app, mail: item.row, admin: box?['admin'] == true, names: _names(got)),
      _ => _workOn(app, item.row, talk),
    });
    if (mounted) await _load();
  }

  Future<void> _inspect(_Activity row) async {
    final action = await _lift<String>(context, _ActivitySheet(row));
    if (!mounted || action == null) return;
    if (action == 'profile') return _open(row.role);
    final a = row.rules.firstWhere((a) => a['job'] == action);
    if (await _sheet(context, AutoSheet(app: widget.app, auto: a, talk: talk)) && mounted) await _load();
  }

  void _sent(DbRow chat) {
    if (!mounted) return;
    setState(() => talk = {...?talk, 'chats': _rows(talk?['chats'])..removeWhere((c) => c['id'] == chat['id'] && c['at'] == chat['at'])});
    unawaited(widget.app.refreshWa());
    unawaited(_talk());
  }

  void _back() => setState(() {
    if (team) {
      team = false;
    } else {
      expanded = false;
    }
  });

  @override
  Widget build(BuildContext context) {
    final g = got, owner = widget.app.role == 'owner';
    final all = _rows(g?['staff']).where((p) => aiRoles.containsKey(p['role'])).toList();
    final here = all.where((p) => p['status'] != null).toList();
    final shown = [...here, if (owner) ...all.where((p) => p['status'] == null)];
    final working = here.where((p) => p['status'] == 'working' && g?['premium'] == true).toList();
    final queue = _decisions(g, talk, box, autos);
    final connections = box?['admin'] == true || talk?['number'] != null || talk?['brief'] != null;
    final showTeam = team || working.isEmpty;
    return PopScope(
      canPop: !team && !expanded,
      onPopInvokedWithResult: (popped, _) { if (!popped) _back(); },
      child: Scaffold(
        backgroundColor: C.appBg,
        appBar: AppBar(
          leading: team || expanded ? BackButton(onPressed: _back) : null,
          title: Text(team ? 'My team' : 'AI staff'),
          actions: [
            if (showTeam) ...[
              if (autos.isNotEmpty) IconButton(tooltip: 'Automations', onPressed: () => _automations(here), icon: const Icon(Icons.bolt_outlined)),
              if (connections) IconButton(tooltip: 'Connections', onPressed: _connections, icon: const Icon(Icons.tune_rounded)),
            ] else
              Padding(padding: const EdgeInsets.only(right: 14), child: _TeamButton(working, () => setState(() => team = true))),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            key: ValueKey((team, expanded)),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (failed)
                SliverToBoxAdapter(child: Tile(onTap: _load, child: const Text('Couldn’t load your AI staff. Tap to try again.', style: TextStyle(color: C.text2))))
              else if (g == null)
                const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Loader()))),
              if (g != null && !team && (working.isNotEmpty || queue.isNotEmpty))
                SliverPadding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 156), sliver: SliverToBoxAdapter(child: _Desk(
                  queue: queue, activities: [for (final p in working) _Activity(p, tells, autos, _rows(talk?['recent']))],
                  school: widget.app.school.name, picked: picked, expanded: expanded,
                  onPick: (id) => setState(() => picked = id),
                  onExpand: () => setState(() => expanded = !expanded),
                  onTeam: () => setState(() => team = true),
                  onReview: _review, onSent: _sent, onInspect: _inspect,
                  onBrief: _people.length > 1 ? _playAll : null, briefSeen: briefSeen,
                ))),
              if (g != null && showTeam && shown.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 156),
                  sliver: SliverGrid.extent(maxCrossAxisExtent: 260, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 2 / 3,
                    children: [for (final p in shown) KeyedSubtree(key: ValueKey(p['role']), child: _card(p))]),
                )
              else if (g != null && shown.isEmpty)
                const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(16), child: Text('The school’s owner can hire them here.'))),
            ],
          ),
        ),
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
  DbRow? report; // what they have to tell, and the lists that go with it
  bool seen = true; // played today
  DbRow? box; // the school's email
  DbRow? talk; // its WhatsApp
  List<DbRow> autos = const []; // what they may do by themselves
  Timer? timer;

  AiRole get about => aiRoles[widget.role]!;
  DbRow get person => _rows(got['staff']).firstWhere((p) => p['role'] == widget.role);

  @override
  void initState() {
    super.initState();
    _history();
    _report();
    _post();
    _auto();
    // Someone who writes on WhatsApp waits now
    unawaited(_talk().then((_) {
      if (mounted && talk?['number'] != null) timer = Timer.periodic(const Duration(seconds: 30), (_) => _talk());
    }));
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _auto() async {
    try {
      final r = await aiAutos(widget.app.school.id);
      if (mounted) setState(() => autos = r);
    } catch (_) {
      // The page stands without it
    }
  }

  Future<void> _talk() async {
    try {
      final r = await schoolChats(widget.app.school.id);
      if (mounted) setState(() => talk = r);
    } catch (_) {
      // Their page stands without it
    }
  }

  Future<void> _chat(DbRow c) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WaChat(app: widget.app, chat: c)));
    if (mounted) await _talk();
  }

  Future<void> _inbox() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WaInbox(app: widget.app)));
    if (mounted) await _talk();
  }

  Future<void> _post() async {
    try {
      final r = await schoolMail(widget.app.school.id);
      if (mounted) setState(() => box = r);
    } catch (_) {
      // Their page stands without it
    }
  }

  Future<void> _history() async {
    try {
      final r = await aiHistory(widget.app.school.id, widget.role);
      if (mounted) setState(() => past = r);
    } catch (_) {
      // Their page stands without it
    }
  }

  Future<void> _report() async {
    try {
      final r = await aiBrief(widget.app.school.id, widget.role), was = await playedToday(widget.app.school.id, [widget.role]);
      if (!mounted) return;
      setState(() {
        report = r.firstOrNull;
        seen = was.isNotEmpty;
      });
    } catch (_) {
      // The same
    }
  }

  Future<void> _load() async {
    unawaited(_history());
    unawaited(_report());
    unawaited(_post());
    unawaited(_talk());
    unawaited(_auto());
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

  Future<void> _work(BuildContext over, DbRow j) async {
    final done = await _sheet(over, _workOn(widget.app, j, talk));
    // In these some may be done before it closes
    if (mounted && (done || j['kind'] == 'upi' || j['kind'] == 'cover')) await _load();
  }

  Future<void> _playFrom(List<AiSlide> slides, int start) async {
    List<DbRow> jobs() => [for (final j in _rows(got['jobs'])) if (j['role'] == widget.role && aiJobs.containsKey(j['job'])) j];
    unawaited(setPlayed(widget.app.school.id, widget.role));
    setState(() => seen = true);
    await _playStory(
      context,
      people: [(person: person, slides: slides)],
      jobs: jobs(),
      start: start,
      onJob: (over, j) async {
        await _work(over, j);
        return jobs();
      },
    );
  }

  Widget _task(String job, DbRow? j) {
    final auto = autos.where((a) => a['job'] == job && a['on'] == true).firstOrNull;
    if (j == null && auto != null && aiJobs.containsKey(job)) {
      return InkWell(
        onTap: () => _then(AutoSheet(app: widget.app, auto: auto, talk: talk)),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 11, 14, 11),
          child: Row(children: [
            Pic(aiJobs[job]!.pic, size: 28),
            const SizedBox(width: 20),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(about.does[job]!, style: const TextStyle(fontSize: 15, height: 1.35, color: C.text2)),
                Text(autoRule(auto), style: const TextStyle(fontSize: 13, height: 1.5, color: C.text2)),
              ]),
            ),
            const SizedBox(width: 10),
            const Icon(Icons.bolt_outlined, size: 22, color: C.text2),
          ]),
        ),
      );
    }
    if (j == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 11, 12, 11),
        child: Row(children: [
          Pic(aiJobs[job]?.pic ?? aiWatch[job]!, size: 28),
          const SizedBox(width: 20),
          Expanded(child: Text(about.does[job]!, style: const TextStyle(fontSize: 15, height: 1.35, color: C.text2))),
        ]),
      );
    }
    final kind = aiJobs[job]!;
    return _now(Pic(kind.pic, size: 40), kind.title, kind.line(j), j['kind'] == 'calls' ? 'Call' : 'Review', () => _work(context, j));
  }

  // Something that waits for the person looking
  Widget _now(Widget pic, String title, String line, String act, VoidCallback onTap, {int? lines}) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Material(
      color: const Color(0xFFF3F4F6),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            pic,
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(line, maxLines: lines, overflow: lines == null ? null : TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.35, color: C.text2)),
              ]),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
              decoration: const ShapeDecoration(shape: StadiumBorder(), color: C.text),
              child: Text(act, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ]),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = person, status = p['status'], owner = widget.app.role == 'owner', premium = got['premium'] == true;
    final ready = {for (final j in _rows(got['jobs'])) if (j['role'] == widget.role && aiJobs.containsKey(j['job'])) '${j['job']}': j};
    final mails = [for (final m in _rows(box?['mails'])) if (m['role'] == widget.role) m];
    final slides = status == 'working' && premium ? slidesOf(report) : const <AiSlide>[];
    final chats = [for (final c in _rows(talk?['chats'])) if (c['role'] == widget.role) c];
    // The emails and chats they dealt with, among the rest of what was done
    final h = past == null ? null : {...past!, 'done': [..._rows(past!['done']), for (final m in _rows(box?['done'])) if (m['role'] == widget.role) {...m, 'count': 1, 'names': [m['title']]}, for (final c in _rows(talk?['done'])) if (c['role'] == widget.role) c]..sort((a, b) => DateTime.parse('${b['at']}').compareTo(DateTime.parse('${a['at']}')))};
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
                  right: slides.isEmpty ? 22 : 84,
                  bottom: 18,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(status != null ? '${p['name']}' : about.title, style: const TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: Colors.white)),
                    const SizedBox(height: 3),
                    Text(status != null ? 'AI ${about.title}' : about.about, style: const TextStyle(fontSize: 15.5, color: Colors.white)),
                  ]),
                ),
                if (slides.isNotEmpty) Positioned(right: 16, bottom: 16, child: _Play(seen: seen, light: true, label: 'Play ${p['name']}’s day', onTap: () => _playFrom(slides, 0))),
                Positioned(left: 12, top: 12, child: _Round(Icons.arrow_back_rounded, 'Back', () => Navigator.of(context).maybePop())),
                if (owner && status != null) Positioned(right: 12, top: 12, child: _Round(Icons.edit_outlined, 'Change ${p['name']}', () => _then(ManageAi(app: widget.app, person: p)))),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Tile(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (status == 'working' && premium) ...[
                for (final c in chats.take(3)) _now(WaFace(chat: c, size: 40, to: false), '${c['name']}', c['failed'] == true ? 'Not sent' : '${c['says'] ?? ''}', c['ready'] == true && c['failed'] != true ? 'Check' : 'Answer', () => _chat(c), lines: 1),
                if (chats.length > 3) TextButton(onPressed: _inbox, style: TextButton.styleFrom(foregroundColor: C.text), child: Text('${chats.length - 3} more on WhatsApp')),
              ],
              for (final job in ready.keys) _task(job, ready[job]),
              for (final job in about.does.keys)
                if (!ready.containsKey(job)) _task(job, null),
              if (widget.role == 'sales' && status == 'working' && premium)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(onPressed: () => _then(CanvassList(app: widget.app)), icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Canvassing list')),
                ),
              if (widget.role == 'hr' && status == 'working' && premium && !ready.containsKey('cover'))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(onPressed: () => _work(context, const {'kind': 'cover'}), icon: const Icon(Icons.add_rounded, size: 20), label: const Text('A teacher is away')),
                ),
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: C.border)),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 2, children: [
                    Text(monthly(p['price'] as num), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    Text(
                      status == 'asked' ? 'Starts once the payment is confirmed' : !premium ? 'Needs the Premium plan' : chats.isNotEmpty ? 'Parents waiting for an answer' : ready.values.any((j) => j['kind'] != 'calls') ? 'Waiting for your approval' : ready.isNotEmpty ? 'Calls to make' : mails.isNotEmpty ? 'Emails to look at' : 'All caught up',
                      style: const TextStyle(fontSize: 14, color: C.text2),
                    ),
                  ]),
                )
              else
                HireAi(app: widget.app, person: p, premium: premium, onDone: _load),
            ]),
          ),
          if (status == 'working' && premium && mails.isNotEmpty) _MailList(mails: mails, onOpen: (m) => _then(OneMail(app: widget.app, mail: m, admin: box?['admin'] == true, names: _names(got)))),
          if (slides.isNotEmpty) _Tells(slides: slides, onPlay: (i) => _playFrom(slides, i)),
          if (status == 'working' && premium && report != null) _Lists(app: widget.app, report: report!, then: _then),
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
    final done = _rows(past['done']).where((d) => aiJobs.containsKey(d['job']) || mailJobs.containsKey(d['job'])).toList();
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
      final more = (d['count'] as num) - names.length, good = cameOf(d), job = aiJobs[d['job']];
      return step(at, _Dot(job?.pic ?? (d['job'] == 'chat' ? 'speech-balloon' : 'email')), last: last, [
        Text(job?.done(d['count'] as num) ?? (d['job'] == 'chat' ? answered(d['count'] as num) : mailJobs[d['job']]!), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        if (names.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text('${names.join(', ')}${more > 0 ? ' and $more more' : ''}', style: const TextStyle(fontSize: 14, height: 1.35, color: C.text2))),
        if (good.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6, bottom: 2),
            padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
            decoration: const ShapeDecoration(shape: StadiumBorder(), color: Color(0xFFE5F4EE)),
            child: Text.rich(TextSpan(children: [const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.check_rounded, size: 15, color: Color(0xFF1C6B50)))), TextSpan(text: good)]), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1C6B50))),
          ),
        Padding(padding: const EdgeInsets.only(top: 3), child: Text('${DateFormat('h:mm a', 'en_IN').format(at).toLowerCase()}, ${d['auto'] == true ? 'by itself' : '${d['job'] == 'chat' ? 'sent' : job == null ? 'done' : d['job'] == 'upi' ? 'decided' : job.results.isEmpty ? 'approved' : 'called'} by ${d['by']}'}', style: quiet)),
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
  const ReviewJob({super.key, required this.app, required this.job, this.talk});
  final AppState app;
  final DbRow job;
  final DbRow? talk; // the school's WhatsApp

  @override
  State<ReviewJob> createState() => _ReviewJobState();
}

class _ReviewJobState extends State<ReviewJob> {
  late final words = aiJobs['${widget.job['job']}']!;
  late final String kind = '${widget.job['kind']}';
  late final people = _rows(widget.job['people']);
  late final box = TextEditingController(text: words.body?.call(widget.app.school.name));
  late final wa = _waOf(widget.talk, '${widget.job['job']}'); // the words WhatsApp approved for it
  final off = <String>{};
  bool busy = false, also = false;
  bool get families => kind == 'families'; // they aren't in the app: WhatsApp or nothing
  bool get whatsapp => wa != null && (families || also);
  bool _noPhone(DbRow p) => kind == 'staff' && !_hasPhone(widget.talk, p['id']);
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
      await runAiJob(widget.app.school.id, '${widget.job['job']}', [for (final p in people) if (!off.contains('${p['id']}')) '${p['id']}'], kind == 'parents' ? box.text.trim() : null, whatsapp: whatsapp);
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
    final count = people.length - off.length, chosen = [for (final p in people) if (!off.contains('${p['id']}')) p];
    return _SheetBody(
      title: words.title,
      error: error,
      foot: [
        FilledButton(onPressed: busy || count == 0 || (words.body != null && box.text.trim().isEmpty) ? null : _approve, child: Text(busy ? 'Working…' : approveWords(whatsapp && families ? 'parents' : kind, count))),
      ],
      children: [
        if (wa != null && !families && !people.every(_noPhone))
          _Also(on: also, onChanged: (on) => setState(() => also = on), words: wa!, person: chosen.where((p) => !_noPhone(p)).firstOrNull ?? chosen.firstOrNull),
        if (whatsapp && families) _Words(waWords(wa!, chosen.firstOrNull)),
        if (whatsapp && kind == 'parents') const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('In the app', style: _sub)),
        if (words.body != null && !(whatsapp && families)) ...[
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
            secondary: p['phone'] != null && !whatsapp
                ? TextButton(onPressed: () => _whatsApp('${p['phone']}'), child: const Text('WhatsApp'))
                : whatsapp && _noPhone(p)
                ? const Text('No phone number', style: _sub)
                : (p['rupees'] as num? ?? 0) > 0
                ? Text(rupees(p['rupees'] as num), style: _name)
                : null,
          ),
      ],
    );
  }
}
