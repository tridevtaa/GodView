import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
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
import '../widgets/hero_home.dart' show greeting;
import 'goddess_voice.dart';

// Goddess, the assistant (as on the web): her clips loop full screen, and
// she answers what's asked with a line and, sometimes, a page to open.
// Owners and admins open her with a swipe across Home.

const _still = bool.fromEnvironment('PREVIEW');
const _base = 'https://godview.in/concierge/';
const _voiceKey = 'godview.voice';

// Fetches all her clips into the cache once, greeting and talking first,
// so no clip has to download in the moment it's needed.
bool _warming = false;
Future<void> _warmClips() async {
  if (_warming) return;
  _warming = true;
  for (final m in ['greet', 'idle', 'talk', 'think', 'listen']) {
    for (final n in _clips[m]!) {
      try {
        await DefaultCacheManager().getSingleFile('$_base$n');
      } catch (_) {}
    }
  }
}
const _clips = {
  'idle': ['idle-1.mp4', 'idle-2.mp4', 'idle-3.mp4'],
  'think': ['think.mp4'],
  'listen': ['listen.mp4'],
  'talk': ['talk-1.mp4', 'talk-2.mp4', 'talk-3.mp4'],
  'greet': ['greet.mp4'],
};

const _errors = {
  'premium': 'The assistant is part of the Premium plan.',
  'not_allowed': 'The assistant is for owners, admins and the principal.',
  'busy': 'Lots of questions right now. Try again in a minute.',
  'too_fast': 'Let’s pause for a moment. Try again in a few minutes.',
  'daily_limit': 'That’s all the questions for today. Ask me again tomorrow.',
  'ai_failed': 'Something went wrong there. Try asking again.',
};

// The pages she can open here, with what they're called.
const _pages = [
  ('home', 'Home'),
  ('students', 'Students'),
  ('fees', 'Fees'),
  ('attendance', 'Attendance'),
  ('homework', 'Homework'),
  ('marks', 'Results'),
  ('requests', 'Messages'),
  ('calendar', 'Calendar'),
  ('notices', 'Notices'),
];

// Asks the concierge function (as the web does). Throws the reply's error
// code ('premium', 'too_fast', ...) when it says no.
Future<Map<String, dynamic>> Function(Map<String, Object?> body) askGoddess = _askGoddess;

Future<Map<String, dynamic>> _askGoddess(Map<String, Object?> body) async {
  try {
    final res = await db.functions.invoke('concierge', body: body);
    return Map<String, dynamic>.from(res.data as Map);
  } on FunctionException catch (e) {
    throw e.details is Map ? '${(e.details as Map)['error'] ?? 'ai_failed'}' : 'ai_failed';
  }
}

// What she chose to do: a page key, or a student's name.
typedef GoddessAct = void Function(String type, String target);

// Slides in from the side the finger came from.
Future<void> openGoddess(BuildContext context, AppState app, {required Map<String, Object?> facts, required GoddessAct onAct, bool fromLeft = false}) {
  HapticFeedback.lightImpact();
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => AppScope(state: app, child: GoddessScreen(facts: facts, onAct: onAct)),
    transitionsBuilder: (_, a, _, child) => SlideTransition(
      position: Tween(begin: Offset(fromLeft ? -1 : 1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
      child: child,
    ),
  ));
}

// What Home already knows, for answers without a lookup (as on the web).
Map<String, Object?> goddessFacts(AppState app, {List<DbRow>? classesToday}) {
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

class GoddessScreen extends StatefulWidget {
  const GoddessScreen({super.key, required this.facts, required this.onAct});
  final Map<String, Object?> facts;
  final GoddessAct onAct;

  @override
  State<GoddessScreen> createState() => _GoddessScreenState();
}

class _GoddessScreenState extends State<GoddessScreen> {
  final box = TextEditingController();
  final focus = FocusNode();
  final history = <Map<String, String>>[];
  String mode = 'greet'; // greet, idle, think, talk
  String asked = '', said = '';
  (String, String)? act; // what she's about to open
  bool busy = false, sorry = false;
  Timer? leave, hush;
  final voice = GoddessVoice();
  bool voiceOn = !_still;
  final ears = SpeechToText();
  bool earsReady = false, listening = false;
  String heard = '';

  bool hello = false; // her greeting is being said aloud
  double _swipe = 0;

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

  // Said aloud each time she opens, over the greeting clip (as on the web).
  // If the clip ends first, she carries on with a talking clip.
  Future<void> _greet() async {
    if (!voiceOn || asked.isNotEmpty) return;
    final app = AppScope.of(context);
    final first = app.displayName.split(' ').first;
    final name = first.contains('@') ? '' : first;
    hello = true;
    await voice.say(app.school.id, '${greeting()}${name.isEmpty ? '' : ', $name'}. I\'m Goddess. How can I help?', 'pleased', onStart: () {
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
          if (e.errorMsg.contains('permission')) _note('Allow the microphone to talk to Goddess.');
        },
      ).catchError((_) => false);
      if (!earsReady) return _note('Allow the microphone and speech recognition to talk to Goddess.');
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
    final app = AppScope.of(context);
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
      mode = 'think';
    });
    try {
      final data = await askGoddess({
        'school_id': app.school.id,
        'message': q,
        'history': history,
        'page': 'home',
        'facts': widget.facts,
        'name': app.displayName,
        'pages': [for (final p in _pages) [p.$1, p.$2]],
        'forms': const [],
        'cards': const [],
      });
      final say = '${data['say'] ?? ''}'.trim();
      final a = data['action'] is Map ? Map<String, dynamic>.from(data['action'] as Map) : const <String, dynamic>{};
      history
        ..add({'role': 'user', 'text': q})
        ..add({'role': 'assistant', 'text': say});
      if (history.length > 8) history.removeRange(0, history.length - 8);
      final type = '${a['type'] ?? 'none'}', target = '${a['target'] ?? ''}';
      final mood = '${data['mood'] ?? ''}';
      _reply(say, type == 'go' || type == 'student' ? (type, target) : null, mood: mood == 'neutral' ? '' : mood);
    } on String catch (code) {
      _reply(_errors[code] ?? _errors['ai_failed']!, null, sad: true);
    } catch (_) {
      _reply(_errors['ai_failed']!, null, sad: true);
    }
  }

  Future<void> _reply(String say, (String, String)? next, {bool sad = false, String mood = ''}) async {
    if (!mounted) return;
    hush?.cancel();
    setState(() {
      busy = false;
      said = say;
      sorry = sad;
      act = next;
      mode = voiceOn ? 'think' : 'talk';
    });
    if (!voiceOn) {
      // Talks for about as long as the line takes to read, then rests.
      hush = Timer(Duration(milliseconds: (900 + say.length * 55).clamp(1800, 7000)), () => mounted ? setState(() => mode = 'idle') : null);
      if (next != null) leave = Timer(const Duration(milliseconds: 2500), _go);
      return;
    }
    // Her voice: she thinks while it comes, talks while it plays, and opens
    // what she chose once she has said so.
    final asking = asked;
    await voice.say(AppScope.of(context).school.id, say, sad ? 'sorry' : mood, onStart: () {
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
    widget.onAct(a.$1, a.$2);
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
    final app = AppScope.of(context);
    final first = app.displayName.split(' ').first;
    final top = MediaQuery.paddingOf(context).top;
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 12.0);
    final label = act == null ? null : (act!.$1 == 'student' ? 'Opening ${act!.$2}' : 'Opening ${_pages.where((p) => p.$1 == act!.$2).firstOrNull?.$2 ?? act!.$2}');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      // A swipe to the left takes her away, back to Home (she sits to its left).
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _swipe = 0,
        onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -350 || _swipe < -70) Navigator.of(context).maybePop();
        },
        child: Scaffold(
        backgroundColor: const Color(0xFF0E1020),
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          Positioned.fill(child: _Stage(mode: mode, onShotEnd: () => setState(() => mode = hello && voice.speaking ? 'talk' : 'idle'))),
          // Dark at the foot, so the words read over her.
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.18, 0.5, 1],
                    colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000), Color(0xE60B0D1C)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: top + 6,
            left: 8,
            right: 8,
            child: Row(children: [
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
              ),
              const Spacer(),
              const Text('Goddess', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
              const Spacer(),
              IconButton(
                tooltip: voiceOn ? 'Mute her voice' : 'Turn her voice on',
                onPressed: _toggleVoice,
                icon: Icon(voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Colors.white, size: 24),
              ),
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
                    ? SizedBox(key: const ValueKey('hello'), width: double.infinity, child: _Hello(name: first.contains('@') ? '' : first, onPick: _ask))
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

// Before the first question: a hello and a few things to ask.
class _Hello extends StatelessWidget {
  const _Hello({required this.name, required this.onPick});
  final String name;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final asks = [
      'How is attendance today?',
      if (app.seesFees) 'How much fee is due?',
      if (app.seesFees) 'Who owes the most?',
      'Which classes aren’t marked yet?',
      'Any messages waiting?',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        name.isEmpty ? '${greeting()}.' : '${greeting()}, $name.',
        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.15),
      ),
      const SizedBox(height: 4),
      const Text('Ask me anything about your school.', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 15)),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final q in asks) _Chip(q, onTap: () => onPick(q))]),
    ]);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Glass(
    radius: 999,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
      ),
    ),
  );
}

// What was asked, and her answer (dots while she thinks).
class _Answer extends StatelessWidget {
  const _Answer({required this.asked, required this.said, required this.busy, required this.sorry, required this.label, required this.onGo, required this.onClose});
  final String asked, said;
  final bool busy, sorry;
  final String? label;
  final VoidCallback onGo, onClose;

  @override
  Widget build(BuildContext context) => _Glass(
    radius: 24,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(asked, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13.5, fontWeight: FontWeight.w500)),
            ),
          ),
          IconButton(tooltip: 'Clear', onPressed: onClose, icon: const Icon(Icons.close_rounded, color: Color(0xB3FFFFFF), size: 20)),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: busy
              ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: _Dots())
              : Text(said, style: TextStyle(color: sorry ? const Color(0xFFFFD6CF) : Colors.white, fontSize: 19, fontWeight: FontWeight.w700, height: 1.35, letterSpacing: -0.2)),
        ),
        if (label != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onGo,
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF15172B), shape: const StadiumBorder()),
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
            color: Colors.white.withValues(alpha: 0.35 + 0.65 * (0.5 + 0.5 * math.sin((c.value - i * 0.18) * 2 * math.pi)).clamp(0, 1)),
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
  Widget build(BuildContext context) => _Glass(
    radius: 999,
    child: Row(children: [
      const SizedBox(width: 18),
      Expanded(
        child: TextField(
          controller: box,
          focusNode: focus,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => onSend(),
          style: const TextStyle(color: Colors.white, fontSize: 15.5),
          cursorColor: Colors.white,
          readOnly: listening,
          decoration: InputDecoration(
            hintText: listening ? 'Listening…' : 'Ask Goddess',
            hintStyle: TextStyle(color: Color(0x99FFFFFF)),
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
                color: listening ? const Color(0xFFE5533D) : Colors.white,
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
                        color: listening ? Colors.white : (busy ? const Color(0x6615172B) : const Color(0xFF15172B)),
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

// Frosted glass over her.
class _Glass extends StatelessWidget {
  const _Glass({required this.child, required this.radius});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      child: Material(
        color: const Color(0x2EFFFFFF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: const BorderSide(color: Color(0x33FFFFFF))),
        child: child,
      ),
    ),
  );
}

// Her clips, one after another for the mood she's in. Every clip starts
// and ends on the same still, so the cuts don't show. The still sits
// underneath until the first clip is ready.
class _Stage extends StatefulWidget {
  const _Stage({required this.mode, required this.onShotEnd});
  final String mode;
  final VoidCallback onShotEnd; // a one-off clip (the greeting) is over

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  VideoPlayerController? front;
  // A talking clip, loaded and paused while she thinks, so she starts
  // moving her lips the moment her voice does.
  VideoPlayerController? spare;
  final rnd = math.Random();
  int seq = 0;
  bool ended = false;

  @override
  void initState() {
    super.initState();
    if (!_still) _next();
  }

  @override
  void didUpdateWidget(_Stage old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode && !_still) _next();
  }

  Future<VideoPlayerController> _load(String mode) async {
    final list = _clips[mode] ?? _clips['idle']!;
    final file = await DefaultCacheManager().getSingleFile('$_base${list[rnd.nextInt(list.length)]}');
    final c = VideoPlayerController.file(file, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    await c.initialize();
    await c.setVolume(0);
    return c;
  }

  Future<void> _ready() async {
    if (spare != null) return;
    try {
      final c = await _load('talk');
      if (!mounted || spare != null) return await c.dispose();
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

  @override
  Widget build(BuildContext context) {
    final v = front;
    return Stack(fit: StackFit.expand, children: [
      if (_still)
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A3F6B), Color(0xFF0E1020)])))
      else
        CachedNetworkImage(imageUrl: '${_base}still.jpg', fit: BoxFit.cover, alignment: const Alignment(-0.24, -0.44), fadeInDuration: Duration.zero),
      if (v != null && v.value.isInitialized)
        FittedBox(
          fit: BoxFit.cover,
          alignment: const Alignment(-0.24, -0.44),
          clipBehavior: Clip.hardEdge,
          child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v)),
        ),
    ]);
  }
}
