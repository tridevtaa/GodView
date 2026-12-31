import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

// Left alone on Home, Demi leans in from the left edge every half minute,
// looks round, waves and ducks away. A tap opens the assistant; a touch
// anywhere else sends Demi off and starts the wait again.
//
// The frames are one picture, assets/demi/peek.webp, drawn by
// GodView-demi/source/peek.py: 80 of them, 24 a second. The web does the same
// (frontend/src/data/demiPeek.js).

// Without a touch, before Demi comes, and from one peek to the next. Tests
// set their own.
Duration demiQuiet = const Duration(seconds: 30);

// The peek itself, also set by tests.
Peek Function() demiPeek = () => Peek.random(math.Random());

const _size = Size(86, 140); // a frame on the screen
const _fps = 24;
const _hold = 67; // rests here, waiting
const _glance = 22; // a shy look goes no further than this
const _duck = 68; // ducking away: 68 to 79
const _inMs = 420, _duckMs = 500, _slideMs = 320;

class Peek {
  const Peek({required this.x, required this.last, required this.stay, required this.at});

  // Mostly the whole hello; one in three is a quick shy look.
  factory Peek.random(math.Random r) {
    final shy = r.nextInt(3) == 0;
    return Peek(x: shy ? -28 : -5, last: shy ? _glance : _hold, stay: shy ? 300 + r.nextInt(600) : 500 + r.nextInt(2000), at: r.nextDouble());
  }

  final double x; // how far in Demi comes
  final int last, stay; // the frame to rest on, and for how many ms
  final double at; // how far down, 0 to 1

  int get ends => (last / _fps * 1000).round() + stay;

  static double _back(double k) => 1.0 + 2 * math.pow(k - 1, 3) + math.pow(k - 1, 2); // a little past, then back
  double _slide(int t) => -_size.width + (x + _size.width) * _back(math.min(1, t / _inMs));

  // Where Demi is after ms, or null once gone. left: when a touch sent Demi
  // off. still: no movement at all.
  (int frame, double x)? where(int ms, {int? left, bool still = false}) {
    if (still) return ms < 5000 && left == null ? (last, x) : null;
    final go = left == null ? ends : math.min(left, ends);
    if (ms < go) return (math.min(last, ms * _fps ~/ 1000), _slide(ms));
    final t = ms - go;
    if (t >= _duckMs) return null;
    final k = math.max(0, (t - (_duckMs - _slideMs)) / _slideMs), from = _slide(go);
    return (_duck + math.min(11, t * _fps ~/ 1000), from + (-_size.width - from) * k * k);
  }
}

class DemiPeek extends StatefulWidget {
  const DemiPeek({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  State<DemiPeek> createState() => _DemiPeekState();
}

class _DemiPeekState extends State<DemiPeek> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final _now = ValueNotifier<(int, double)>((0, -_size.width));
  ui.Image? _sheet;
  Timer? _next;
  Peek? _peek;
  int _ms = 0;
  int? _left;
  bool _shown = true, _awake = true, _mine = false;
  final _clock = Stopwatch(); // since Demi last came

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touch);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another tab, or another screen on top: gone until they're back
    _shown = Visibility.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() {
      _awake = state == AppLifecycleState.resumed;
      _sync();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touch);
    _next?.cancel();
    _ticker.dispose();
    _now.dispose();
    _sheet?.dispose();
    super.dispose();
  }

  void _sync() {
    if (_shown && _awake) {
      if (_peek == null && _next == null) _wait();
    } else {
      _next?.cancel();
      _next = null;
      _ticker.stop();
      _peek = null; // both callers build again
    }
  }

  // [passed]: how much of the wait is already behind us
  void _wait([Duration passed = Duration.zero]) {
    _next?.cancel();
    final left = demiQuiet - passed;
    _next = Timer(left.isNegative ? Duration.zero : left, _come);
  }

  // Any touch: theirs on Demi (its own listener hears first), or elsewhere
  void _touch(PointerEvent e) {
    if (e is! PointerDownEvent && e is! PointerMoveEvent) return;
    if (_peek == null) {
      if (_shown && _awake) _wait(); // a sign of life: the wait starts again
      return;
    }
    if (e is! PointerDownEvent) return;
    if (!_mine) {
      _left ??= _ms;
      _clock.reset();
    }
    _mine = false;
  }

  // Home is the page in front (the tabs lie side by side, all kept)
  bool get _inView {
    final box = context.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize && box.localToGlobal(Offset.zero).dx.abs() < 1;
  }

  Future<void> _come() async {
    final mine = _next;
    _sheet ??= await _load();
    // Touched, or out of sight, while the picture was loading
    if (!mounted || !_shown || !_awake || _peek != null || _next != mine) return;
    if (_sheet == null || !_inView) return _wait();
    _next = null;
    _clock
      ..reset()
      ..start();
    _ms = 0;
    _left = null;
    _now.value = (0, -_size.width);
    setState(() => _peek = demiPeek());
    _ticker.start();
  }

  Future<ui.Image?> _load() async {
    final got = Completer<ui.Image?>();
    final stream = const AssetImage('assets/demi/peek.webp').resolve(ImageConfiguration.empty);
    late final ImageStreamListener ear;
    ear = ImageStreamListener((info, _) {
      if (!got.isCompleted) got.complete(info.image.clone());
      info.dispose();
      stream.removeListener(ear);
    }, onError: (_, _) => got.isCompleted ? null : got.complete(null));
    stream.addListener(ear);
    final image = await got.future;
    if (mounted) return image;
    image?.dispose();
    return null;
  }

  void _tick(Duration t) {
    _ms = t.inMilliseconds;
    final to = _peek!.where(_ms, left: _left, still: MediaQuery.disableAnimationsOf(context));
    if (to != null) {
      _now.value = to;
      return;
    }
    _gone();
  }

  void _gone() {
    _ticker.stop();
    setState(() => _peek = null);
    _wait(_clock.elapsed);
  }

  @override
  Widget build(BuildContext context) {
    final peek = _peek, sheet = _sheet;
    if (peek == null || sheet == null) return const SizedBox.expand();
    return LayoutBuilder(
      builder: (context, box) {
        // Clear of the film at the top and the bars at the bottom
        final from = box.maxHeight * 0.3, to = math.max(from, box.maxHeight - 190 - MediaQuery.viewPaddingOf(context).bottom - _size.height);
        return Stack(children: [
          Positioned(
            left: 0,
            top: from + peek.at * (to - from),
            width: _size.width,
            height: _size.height,
            child: ValueListenableBuilder(
              valueListenable: _now,
              builder: (context, now, child) => Transform.translate(offset: Offset(now.$2, 0), child: child),
              child: Semantics(
                button: true,
                label: 'Ask Demi',
                child: Listener(
                  onPointerDown: (_) => _mine = true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _gone();
                      widget.onTap();
                    },
                    child: RepaintBoundary(child: CustomPaint(painter: _Cell(sheet, _now))),
                  ),
                ),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

class _Cell extends CustomPainter {
  _Cell(this.sheet, this.now) : super(repaint: now);
  final ui.Image sheet;
  final ValueListenable<(int, double)> now;

  @override
  void paint(Canvas canvas, Size size) {
    final n = now.value.$1, w = sheet.width / 10, h = sheet.height / 8;
    canvas.drawImageRect(sheet, Rect.fromLTWH(n % 10 * w, (n ~/ 10) * h, w, h), Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_Cell old) => old.sheet != sheet;
}
