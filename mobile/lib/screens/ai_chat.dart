part of 'ai_employee.dart';

// The words WhatsApp approved for a job, if they may go out
String? _waOf(DbRow? talk, String job) => (talk?['words'] as Map?)?[job] as String?;
bool _hasPhone(DbRow? talk, Object? email) => (talk?['phones'] as List? ?? const []).contains(email);

// WhatsApp's mark, grey while it's off
class WaIcon extends StatelessWidget {
  const WaIcon({super.key, this.size = 24, this.on = true});
  final double size;
  final bool on;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WaBubble(on ? const Color(0xFF25D366) : const Color(0xFFA9AEB6)),
    child: SizedBox.square(dimension: size, child: Icon(Icons.call, size: size * 0.52, color: Colors.white)),
  );
}

class _WaBubble extends CustomPainter {
  const _WaBubble(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width, paint = Paint()..color = color;
    canvas.drawCircle(Offset(s / 2, s / 2), s / 2, paint);
    canvas.drawPath(Path()..moveTo(s * 0.02, s)..lineTo(s * 0.06, s * 0.68)..lineTo(s * 0.34, s * 0.95)..close(), paint);
  }

  @override
  bool shouldRepaint(_WaBubble old) => old.color != color;
}

// A reminder as it goes out on WhatsApp
class _Words extends StatelessWidget {
  const _Words(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(16)),
    child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.45, color: C.text2)),
  );
}

// Sends what is being approved on WhatsApp too, as the first one gets it
class _Also extends StatelessWidget {
  const _Also({required this.on, required this.onChanged, required this.words, this.person});
  final bool on;
  final ValueChanged<bool> onChanged;
  final String words;
  final DbRow? person;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    SwitchListTile(value: on, onChanged: onChanged, contentPadding: EdgeInsets.zero, secondary: const WaIcon(), title: const Text('On WhatsApp too', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
    if (on) _Words(waWords(words, person)),
  ]);
}

// The morning brief on their own WhatsApp. They ask for it from their phone,
// so it goes to nobody else; how it stands is looked up when they come back.
class BriefOnWa extends StatefulWidget {
  const BriefOnWa({super.key, required this.school, required this.brief});
  final String school;
  final DbRow brief; // on, to

  @override
  State<BriefOnWa> createState() => _BriefOnWaState();
}

class _BriefOnWaState extends State<BriefOnWa> {
  late DbRow now = widget.brief;
  DbRow? ask; // number, say
  Timer? timer;
  bool busy = false;
  String? error;
  bool get on => now['on'] == true;

  @override
  void initState() {
    super.initState();
    if (on) return;
    askBrief(widget.school).then(
      (r) => mounted ? setState(() => ask = r) : null,
      onError: (_) => mounted ? setState(() => error = 'Couldn’t load this. Close it and try again.') : null,
    );
    timer = Timer.periodic(const Duration(seconds: 4), (_) => _look());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _look() async {
    try {
      final b = (await schoolChats(widget.school))['brief'] as Map?;
      if (!mounted || b?['on'] != true) return;
      timer?.cancel();
      setState(() => now = DbRow.from(b!));
    } catch (_) {
      // Looked up again in a moment
    }
  }

  Future<void> _end() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await endBrief(widget.school);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Couldn’t stop it. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => _SheetBody(
    title: 'Your brief on WhatsApp',
    error: error,
    foot: [
      if (on)
        OutlinedButton(onPressed: busy ? null : _end, child: Text(busy ? 'Stopping…' : 'Stop it'))
      else
        FilledButton(
          onPressed: ask == null
              ? null
              : () => launchUrl(Uri.parse('https://wa.me/${'${ask!['number']}'.replaceAll(RegExp(r'\D'), '')}?text=${Uri.encodeComponent('${ask!['say']}')}'), mode: LaunchMode.externalApplication),
          child: const Text('Open WhatsApp'),
        ),
    ],
    children: [
      const SizedBox(height: 14),
      const Center(child: WaIcon(size: 64)),
      const SizedBox(height: 18),
      Text(
        on ? 'It comes${now['to'] == null ? '' : ' to ${now['to']}'} at 8 in the morning on school days.' : 'Send the message that is ready there, and your brief comes at 8 in the morning on school days.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 15.5, height: 1.45, color: C.text2),
      ),
      const SizedBox(height: 10),
    ],
  );
}
