import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/hero_home.dart' show greeting;
import 'demi_voice.dart';

// Demi, the assistant (as on the web): Demi's clips play at the top, and what
// is asked gets a line said aloud and, sometimes, a page to open. Premium
// schools, for everyone the owner has it on for: staff ask what their role
// shows them, parents ask about their own children (the server sees to it).
// Opened from the small face on Home or, for staff, a swipe across it.

const _still = bool.fromEnvironment('PREVIEW');
const _base = 'https://godview.in/demi/';
const _voiceKey = 'godview.voice';

const _ink = Color(0xFF17182B);
const _ink2 = Color(0xFF5B5D72);
const _floor = Color(0xFFF1EEF6); // what the clips are filmed on

const _clips = {
  'idle': ['idle-1.mp4', 'idle-2.mp4', 'idle-3.mp4'],
  'think': ['think.mp4'],
  'listen': ['listen.mp4'],
  'talk': ['talk-1.mp4', 'talk-2.mp4', 'talk-3.mp4'],
  'talk-pleased': ['talk-pleased.mp4'],
  'talk-concerned': ['talk-concerned.mp4'],
  'talk-sorry': ['talk-sorry.mp4'],
  'greet': ['greet.mp4'],
};

// Fetches the clips into the cache once, greeting and talking first, so none
// has to download in the moment it's needed.
bool _warming = false;
Future<void> _warmClips() async {
  if (_warming) return;
  _warming = true;
  for (final m in {'greet', 'idle', 'talk', 'think', 'listen', ..._clips.keys}) {
    for (final n in _clips[m]!) {
      try {
        await DefaultCacheManager().getSingleFile('$_base$n');
      } catch (_) {}
    }
  }
}

const _errors = {
  'premium': 'I come with the Premium plan.',
  'not_allowed': 'I’m switched off for you here. The school owner can turn me on.',
  'busy': 'Lots of questions right now. Try again in a minute.',
  'too_fast': 'Let’s pause for a moment. Try again in a few minutes.',
  'daily_limit': 'That’s all the questions for today. Ask me again tomorrow.',
  'ai_failed': 'Something went wrong there. Try asking again.',
};

// The pages Demi can open for this person, with what they're called.
List<(String, String)> demiPages(AppState app) => [
  ('home', 'Home'),
  ('students', 'Students'),
  if (app.seesFees) ('fees', 'Fees'),
  if (app.seesAttendance) ('attendance', 'Attendance'),
  if (app.classroom) ('homework', 'Homework'),
  if (app.writesResults) ('marks', 'Results') else if (app.seesResults) ('results', 'Results'),
  if (app.classroom) ('requests', 'Messages'),
  ('calendar', 'Calendar'),
  ('timetable', 'Timetable'),
  ('datesheet', 'Datesheet'),
  if (app.seesNotices) ('notices', 'Notices'),
];

// Asks the concierge function (as the web does). Throws the reply's error
// code ('premium', 'too_fast', ...) when it says no.
Future<Map<String, dynamic>> Function(Map<String, Object?> body) askDemi = _askDemi;

Future<Map<String, dynamic>> _askDemi(Map<String, Object?> body) async {
  try {
    final res = await db.functions.invoke('concierge', body: body);
    return Map<String, dynamic>.from(res.data as Map);
  } on FunctionException catch (e) {
    throw e.details is Map ? '${(e.details as Map)['error'] ?? 'ai_failed'}' : 'ai_failed';
  }
}

// What Demi chose to do: a page key or a student's name, and for parents the
// child it is about.
typedef DemiAct = void Function(String type, String target, String? child);

// Slides in from the side the finger came from, or up from the button.
// child: a parent's open child (id, name); facts: only for owners, admins and
// principals (the server reads them for everyone else).
Future<void> openDemi(
  BuildContext context, {
  required String schoolId,
  required String name,
  required List<(String, String)> pages,
  required List<String> asks,
  required DemiAct onAct,
  Map<String, Object?> facts = const {},
  (String, String)? child,
  bool fromLeft = false,
}) {
  HapticFeedback.lightImpact();
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => DemiScreen(schoolId: schoolId, name: name, pages: pages, asks: asks, facts: facts, child: child, onAct: onAct),
    transitionsBuilder: (_, a, _, child) => SlideTransition(
      position: Tween(begin: fromLeft ? const Offset(-1, 0) : const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
      child: child,
    ),
  ));
}

// What Home already knows, for answers without a lookup (as on the web).
Map<String, Object?> demiFacts(AppState app, {List<DbRow>? classesToday}) {
  final active = (app.students ?? const <Student>[]).where((s) => s.active).toList();
  final f = <String, Object?>{'session': app.session?.name ?? '', 'students': active.length, 'inbox_waiting': app.inboxCount};
  if (app.seesFees) {
    final owing = active.where((s) => (s.fees?.dueNow ?? 0) > 0).toList();
    f['fees'] = {
      'due_rupees': owing.fold<num>(0, (t, s) => t + s.fees!.dueNow),
      'students_owing': owing.length,
      'students_overdue': active.where((s) => s.fees?.status == 'overdue').length,
    };
    owing.sort((a, b) => b.fees!.dueNow.compareTo(a.fees!.dueNow));
    f['most_due'] = [for (final s in owing.take(10)) {'name': s.name, 'class': app.classText(s.klass, s.section), 'due': s.fees!.dueNow}];
  }
  final byClass = <String, Map<String, Object?>>{};
  for (final s in active) {
    final c = byClass.putIfAbsent(app.classText(s.klass, s.section), () => {'class': app.classText(s.klass, s.section), 'students': 0, if (app.seesFees) 'fee_due': 0});
    c['students'] = (c['students'] as int) + 1;
    if (app.seesFees) c['fee_due'] = (c['fee_due'] as num) + (s.fees?.dueNow ?? 0);
  }
  int n(Object? v) => (v as num?)?.toInt() ?? 0;
  if (classesToday != null) {
    var present = 0, absent = 0, leave = 0, notMarked = 0;
    for (final r in classesToday) {
      final c = byClass[app.classText('${r['class']}', r['section'] as String?)];
      if (n(r['students']) > 0 && n(r['unmarked']) == n(r['students'])) {
        notMarked++;
        c?['attendance'] = 'not marked';
      } else {
        c?.addAll({'present': n(r['present']) + n(r['late']), 'absent': n(r['absent']), 'on_leave': n(r['on_leave'])});
      }
      present += n(r['present']) + n(r['late']);
      absent += n(r['absent']);
      leave += n(r['on_leave']);
    }
    f['attendance_today'] = {'present': present, 'absent': absent, 'on_leave': leave, 'classes_not_marked': '$notMarked of ${classesToday.length}'};
  }
  f['classes'] = byClass.values.take(60).toList();
  return f;
}

class DemiScreen extends StatefulWidget {
  const DemiScreen({super.key, required this.schoolId, required this.name, required this.pages, required this.asks, required this.onAct, this.facts = const {}, this.child});
  final String schoolId, name;
  final List<(String, String)> pages;
  final List<String> asks;
  final Map<String, Object?> facts;
  final (String, String)? child;
  final DemiAct onAct;

  @override
  State<DemiScreen> createState() => _DemiScreenState();
}

class _DemiScreenState extends State<DemiScreen> {
  final box = TextEditingController();
  final focus = FocusNode();
  final history = <Map<String, String>>[];
  String mode = 'greet'; // greet, idle, think, talk
  String asked = '', said = '';
  String mood = ''; // how the answer is said
  (String, String, String?)? act; // what Demi is about to open
  bool busy = false, sorry = false;
  Timer? leave, hush;
  final voice = DemiVoice();
  bool voiceOn = !_still;
  final ears = SpeechToText();
  bool earsReady = false, listening = false;
  String heard = '';

  bool hello = false; // the greeting is being said aloud
  double _swipe = 0;

  String get _first {
    final first = widget.name.split(' ').first;
    return first.contains('@') ? '' : first;
  }

  // Shown, and said with a proper hello.
  String get _hello => widget.child != null ? 'Hi! Shall we see how ${widget.child!.$2.split(' ').first} is doing?' : 'Hi${_first.isEmpty ? '' : ' $_first'}! What shall we look up?';

  @override
  void initState() {
    super.initState();
    if (_still) return;
    _warmClips();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() => voiceOn = p.getBool(_voiceKey) ?? true);
      _greet();
    });
  }

  // Said aloud each time the page opens, over the greeting clip (as on the
  // web). If the clip ends first, a talking clip carries on.
  Future<void> _greet() async {
    if (!voiceOn || asked.isNotEmpty) return;
    hello = true;
    final line = widget.child != null
        ? _hello.replaceFirst('Hi!', 'Hi! I\'m Demi.')
        : '${greeting()}${_first.isEmpty ? '' : ', $_first'}! I\'m Demi. What shall we look up?';
    await voice.say(widget.schoolId, line, 'pleased', onStart: () {
      if (mounted && asked.isEmpty && mode == 'idle') setState(() => mode = 'talk');
    });
    hello = false;
    if (mounted && asked.isEmpty && mode == 'talk') setState(() => mode = 'idle');
  }

  @override
  void dispose() {
    leave?.cancel();
    hush?.cancel();
    voice.dispose();
    if (listening) ears.cancel();
    box.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    HapticFeedback.selectionClick();
    final on = !voiceOn;
    setState(() => voiceOn = on);
    if (!on) {
      await voice.stop();
      if (mounted && mode == 'talk') setState(() => mode = 'idle');
    }
    (await SharedPreferences.getInstance()).setBool(_voiceKey, on);
  }

  // The microphone: what's said shows in the box as it's heard, and is
  // asked once they pause.
  Future<void> _listen() async {
    if (listening) return ears.stop();
    HapticFeedback.mediumImpact();
    await voice.stop();
    if (!earsReady) {
      earsReady = await ears.initialize(
        onStatus: (st) {
          if ((st == 'done' || st == 'notListening') && listening) _heard();
        },
        onError: (e) {
          if (!mounted) return;
          setState(() => listening = false);
          if (e.errorMsg.contains('permission')) _note('Allow the microphone to talk to Demi.');
        },
      ).catchError((_) => false);
      if (!earsReady) return _note('Allow the microphone and speech recognition to talk to Demi.');
    }
    heard = '';
    box.clear();
    setState(() {
      listening = true;
      mode = 'listen';
    });
    await ears.listen(
      onResult: (r) {
        heard = r.recognizedWords;
        box.text = heard;
        if (r.finalResult) _heard();
      },
      listenOptions: SpeechListenOptions(
        localeId: 'en_IN',
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  void _heard() {
    if (!listening) return;
    setState(() {
      listening = false;
      if (mode == 'listen') mode = 'idle';
    });
    ears.stop();
    if (heard.trim().isNotEmpty) _ask(heard);
  }

  void _note(String text) {
    if (!mounted) return;
    setState(() {
      listening = false;
      mode = 'idle';
      asked = ' ';
      said = text;
      sorry = true;
    });
  }

  Future<void> _ask(String text) async {
    final q = text.trim();
    if (q.isEmpty || busy) return;
    focus.unfocus();
    leave?.cancel();
    voice.stop();
    box.clear();
    setState(() {
      busy = true;
      asked = q;
      said = '';
      act = null;
      sorry = false;
      mood = '';
      mode = 'think';
    });
    try {
      final data = await askDemi({
        'school_id': widget.schoolId,
        'message': q,
        'history': history,
        'page': 'home',
        'facts': widget.facts,
        'name': widget.name,
        'pages': [for (final p in widget.pages) [p.$1, p.$2]],
        'forms': const [],
        'cards': const [],
        if (widget.child != null) 'student_id': widget.child!.$1,
      });
      final say = '${data['say'] ?? ''}'.trim();
      final a = data['action'] is Map ? Map<String, dynamic>.from(data['action'] as Map) : const <String, dynamic>{};
      history
        ..add({'role': 'user', 'text': q})
        ..add({'role': 'assistant', 'text': say});
      if (history.length > 8) history.removeRange(0, history.length - 8);
      final type = '${a['type'] ?? 'none'}', target = '${a['target'] ?? ''}';
      final mood = '${data['mood'] ?? ''}';
      _reply(say, type == 'go' || type == 'student' ? (type, target, data['student_id'] as String?) : null, mood: mood == 'neutral' ? '' : mood);
    } on String catch (code) {
      _reply(_errors[code] ?? _errors['ai_failed']!, null, sad: true);
    } catch (_) {
      _reply(_errors['ai_failed']!, null, sad: true);
    }
  }

  Future<void> _reply(String say, (String, String, String?)? next, {bool sad = false, String mood = ''}) async {
    if (!mounted) return;
    hush?.cancel();
    setState(() {
      busy = false;
      said = say;
      sorry = sad;
      this.mood = sad ? 'sorry' : mood;
      act = next;
      mode = voiceOn ? 'think' : 'talk';
    });
    if (!voiceOn) {
      // Talks for about as long as the line takes to read, then rests.
      hush = Timer(Duration(milliseconds: (900 + say.length * 55).clamp(1800, 7000)), () => mounted ? setState(() => mode = 'idle') : null);
      if (next != null) leave = Timer(const Duration(milliseconds: 2500), _go);
      return;
    }
    // Demi thinks while the voice comes, talks while it plays, and opens the
    // page once it has been said.
    final asking = asked;
    await voice.say(widget.schoolId, say, sad ? 'sorry' : mood, onStart: () {
      if (mounted && asked == asking) setState(() => mode = 'talk');
    });
    if (!mounted || asked != asking) return;
    if (mode == 'talk' || mode == 'think') setState(() => mode = 'idle');
    if (next != null && act == next) _go();
  }

  void _go() {
    final a = act;
    if (a == null || !mounted) return;
    Navigator.of(context).pop();
    widget.onAct(a.$1, a.$2, a.$3);
  }

  void _clear() {
    leave?.cancel();
    voice.stop();
    setState(() {
      asked = '';
      said = '';
      act = null;
      mode = 'idle';
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 12.0);
    final label = act == null ? null : (act!.$1 == 'student' ? 'Opening ${act!.$2}' : 'Opening ${widget.pages.where((p) => p.$1 == act!.$2).firstOrNull?.$2 ?? act!.$2}');
    // Demi steps back while they type.
    final wide = kb > 0 ? math.min(size.width * 0.8, (size.height - kb) * 0.5) : math.min(size.width * 1.18, size.height * 0.58);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      // A swipe to the left goes back to Home (Demi sits to its left).
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _swipe = 0,
        onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -350 || _swipe < -70) Navigator.of(context).maybePop();
        },
        child: Scaffold(
        backgroundColor: _floor,
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          // Soft colour below, plain floor behind Demi.
          const Positioned.fill(child: _Glow(Alignment(1.1, 1.05), Color(0xFFE0D2F3), 0.9)),
          const Positioned.fill(child: _Glow(Alignment(-1.2, 0.45), Color(0xFFFDE6DA), 0.7)),
          const Positioned.fill(child: _Glow(Alignment(-1.1, 1.2), Color(0xFFCFEEF0), 0.7)),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            top: top + 40,
            left: (size.width - wide) / 2,
            width: wide,
            height: wide * 0.8,
            child: _Stage(mode: mode, mood: mood, onShotEnd: () => setState(() => mode = hello && voice.speaking ? 'talk' : 'idle')),
          ),
          Positioned(
            top: top + 6,
            left: 14,
            right: 14,
            child: Row(children: [
              _Round(voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded, voiceOn ? 'Mute Demi' : 'Turn Demi’s voice on', _toggleVoice),
              const Spacer(),
              _Round(Icons.close_rounded, 'Close', () => Navigator.of(context).pop()),
            ]),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: 16,
            right: 16,
            bottom: (kb > 0 ? kb : bottom) + 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                layoutBuilder: (cur, prev) => Stack(alignment: Alignment.bottomLeft, children: [...prev, ?cur]),
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: c)),
                child: asked.isEmpty
                    ? SizedBox(key: const ValueKey('hello'), width: double.infinity, child: _Hello(text: _hello, asks: widget.asks, onPick: _ask))
                    : SizedBox(
                        key: ValueKey('a-$asked'),
                        width: double.infinity,
                        child: _Answer(asked: asked, said: said, busy: busy, sorry: sorry, label: label, onGo: _go, onClose: _clear),
                      ),
              ),
              const SizedBox(height: 12),
              _AskBar(box: box, focus: focus, busy: busy, listening: listening, onSend: () => _ask(box.text), onMic: _still ? null : _listen),
            ]),
          ),
        ]),
      ),
      ),
    );
  }
}

// A patch of soft colour.
class _Glow extends StatelessWidget {
  const _Glow(this.at, this.color, this.radius);
  final Alignment at;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: at, radius: radius, colors: [color, color.withValues(alpha: 0)]))),
  );
}

class _Round extends StatelessWidget {
  const _Round(this.icon, this.tip, this.onTap);
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Card(
    radius: 999,
    child: IconButton(tooltip: tip, onPressed: onTap, icon: Icon(icon, color: _ink, size: 21)),
  );
}

// Before the first question: a hello and a few things to ask.
class _Hello extends StatelessWidget {
  const _Hello({required this.text, required this.asks, required this.onPick});
  final String text;
  final List<String> asks;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Text(text, style: const TextStyle(color: _ink, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.18)),
    ),
    const SizedBox(height: 14),
    Wrap(spacing: 8, runSpacing: 8, children: [for (final q in asks) _Chip(q, onTap: () => onPick(q))]),
  ]);
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Card(
    radius: 999,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        child: Text(text, style: const TextStyle(color: _ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
      ),
    ),
  );
}

// What was asked, and the answer (dots while Demi thinks).
class _Answer extends StatelessWidget {
  const _Answer({required this.asked, required this.said, required this.busy, required this.sorry, required this.label, required this.onGo, required this.onClose});
  final String asked, said;
  final bool busy, sorry;
  final String? label;
  final VoidCallback onGo, onClose;

  @override
  Widget build(BuildContext context) => _Card(
    radius: 24,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(asked, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _ink2, fontSize: 13.5, fontWeight: FontWeight.w500)),
            ),
          ),
          IconButton(tooltip: 'Clear', onPressed: onClose, icon: const Icon(Icons.close_rounded, color: _ink2, size: 20)),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: busy
              ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: _Dots())
              : Text(said, style: TextStyle(color: sorry ? const Color(0xFFB3392A) : _ink, fontSize: 18, fontWeight: FontWeight.w600, height: 1.4, letterSpacing: -0.2)),
        ),
        if (label != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onGo,
            style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, shape: const StadiumBorder()),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(label!, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ]),
    ),
  );
}

class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (_, _) => Row(children: [
      for (var i = 0; i < 3; i++)
        Container(
          width: 9,
          height: 9,
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: C.brand.withValues(alpha: 0.25 + 0.75 * (0.5 + 0.5 * math.sin((c.value - i * 0.18) * 2 * math.pi)).clamp(0, 1)),
          ),
        ),
    ]),
  );
}

// The box to type a question in.
class _AskBar extends StatelessWidget {
  const _AskBar({required this.box, required this.focus, required this.busy, required this.listening, required this.onSend, this.onMic});
  final TextEditingController box;
  final FocusNode focus;
  final bool busy, listening;
  final VoidCallback onSend;
  final VoidCallback? onMic; // null: no microphone (previews)

  @override
  Widget build(BuildContext context) => _Card(
    radius: 999,
    child: Row(children: [
      const SizedBox(width: 18),
      Expanded(
        child: TextField(
          controller: box,
          focusNode: focus,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => onSend(),
          style: const TextStyle(color: _ink, fontSize: 15.5),
          cursorColor: _ink,
          readOnly: listening,
          decoration: InputDecoration(
            hintText: listening ? 'Listening…' : 'Ask Demi anything',
            hintStyle: const TextStyle(color: _ink2),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 16),
          ),
        ),
      ),
      // Send when there's something typed; otherwise the microphone (a stop
      // button while it listens).
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: box,
        builder: (context, v, _) {
          final mic = onMic != null && (listening || v.text.trim().isEmpty);
          return Padding(
            padding: const EdgeInsets.all(5),
            child: _Pulse(
              on: listening,
              child: Material(
                color: listening ? const Color(0xFFE5533D) : _ink,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: busy ? null : (mic ? onMic : onSend),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                      child: Icon(
                        listening ? Icons.stop_rounded : (mic ? Icons.mic_rounded : Icons.arrow_upward_rounded),
                        key: ValueKey('$listening$mic'),
                        color: Colors.white.withValues(alpha: busy ? 0.45 : 1),
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ]),
  );
}

// A soft ring breathing out from the microphone while it listens.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didUpdateWidget(_Pulse old) {
    super.didUpdateWidget(old);
    if (widget.on && !c.isAnimating) c.repeat();
    if (!widget.on && c.isAnimating) c.reset();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (_, child) => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: widget.on ? [BoxShadow(color: const Color(0xFFE5533D).withValues(alpha: 0.5 * (1 - c.value)), spreadRadius: 14 * c.value)] : const [],
      ),
      child: child,
    ),
    child: widget.child,
  );
}

// White, softly raised.
class _Card extends StatelessWidget {
  const _Card({required this.child, required this.radius});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [BoxShadow(color: Color(0x1428244A), blurRadius: 22, offset: Offset(0, 8))],
    ),
    child: Material(color: Colors.white, borderRadius: BorderRadius.circular(radius), clipBehavior: Clip.antiAlias, child: child),
  );
}

// Demi's clips, one after another for the mood. Every clip starts and ends in
// the same pose, so the cuts don't show. The still sits underneath until the
// first clip is ready.
class _Stage extends StatefulWidget {
  const _Stage({required this.mode, required this.mood, required this.onShotEnd});
  final String mode, mood;
  final VoidCallback onShotEnd; // a one-off clip (the greeting) is over

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  VideoPlayerController? front;
  // A talking clip, loaded and paused while Demi thinks, so the mouth moves
  // the moment the voice does; swapped for one in the answer's mood.
  VideoPlayerController? spare;
  final rnd = math.Random();
  int seq = 0, spares = 0;
  bool ended = false;

  @override
  void initState() {
    super.initState();
    if (!_still) _next();
  }

  @override
  void didUpdateWidget(_Stage old) {
    super.didUpdateWidget(old);
    if (_still) return;
    if (old.mode != widget.mode) _next();
    if (old.mood != widget.mood && widget.mood.isNotEmpty && widget.mode != 'talk') _ready('talk-${widget.mood}');
  }

  Future<VideoPlayerController> _load(String mode) async {
    final list = _clips[mode] ?? _clips['idle']!;
    final file = await DefaultCacheManager().getSingleFile('$_base${list[rnd.nextInt(list.length)]}');
    final c = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    await c.initialize();
    await c.setVolume(0);
    return c;
  }

  Future<void> _ready([String kind = 'talk']) async {
    if (spare != null && kind == 'talk') return;
    final mine = ++spares;
    try {
      final c = await _load(kind);
      if (!mounted || mine != spares) return await c.dispose();
      await spare?.dispose();
      spare = c;
    } catch (_) {}
  }

  Future<void> _next() async {
    final mine = ++seq;
    if (widget.mode == 'think' || widget.mode == 'listen' || widget.mode == 'greet') _ready();
    try {
      final VideoPlayerController c;
      if (widget.mode == 'talk' && spare != null) {
        c = spare!;
        spare = null;
        spares++;
      } else {
        c = await _load(widget.mode);
      }
      if (!mounted || mine != seq) return await c.dispose();
      await c.seekTo(Duration.zero);
      await c.play();
      final old = front;
      ended = false;
      c.addListener(() => _tick(c));
      setState(() => front = c);
      // The old one goes once the new one is on screen.
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    } catch (_) {
      // No internet or no player: the still stays.
    }
  }

  void _tick(VideoPlayerController c) {
    if (c != front || ended) return;
    final v = c.value;
    if (v.isCompleted || (v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 60) && !v.isPlaying)) {
      ended = true;
      if (widget.mode == 'greet') {
        widget.onShotEnd();
      } else {
        _next();
      }
    }
  }

  @override
  void dispose() {
    seq++;
    front?.dispose();
    spare?.dispose();
    super.dispose();
  }

  // The clips' plain floor fades into the page at the edges.
  static Widget _soft(Widget child) {
    Widget fade(Alignment from, Alignment to, double edge, Widget child) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(begin: from, end: to, stops: [0, edge, 1 - edge, 1], colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)]).createShader(r),
      child: child,
    );
    return fade(Alignment.centerLeft, Alignment.centerRight, 0.08, fade(Alignment.topCenter, Alignment.bottomCenter, 0.07, child));
  }

  @override
  Widget build(BuildContext context) {
    final v = front;
    return _soft(Stack(fit: StackFit.expand, children: [
      Image.asset('assets/demi/still.jpg', fit: BoxFit.contain),
      if (v != null && v.value.isInitialized) FittedBox(child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v))),
    ]));
  }
}
