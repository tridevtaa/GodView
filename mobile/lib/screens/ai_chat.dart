part of 'ai_employee.dart';

const _green = Color(0xFF1D7A5C);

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

// Who waits for an answer on WhatsApp
class _Chats extends StatelessWidget {
  const _Chats({required this.chats, required this.onOpen});
  final List<DbRow> chats;
  final void Function(DbRow chat) onOpen;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final (i, c) in chats.indexed) ...[
      if (i > 0) const Divider(height: 1, color: C.border),
      InkWell(
        onTap: () => onOpen(c),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['name']}', style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600)),
            Text('${c['says'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.4)),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(text: sinceText(DateTime.parse('${c['at']}')), children: [
                if (c['failed'] == true)
                  const TextSpan(text: '   Your answer didn’t go out', style: TextStyle(fontWeight: FontWeight.w600, color: C.danger))
                else if (c['ready'] == true)
                  const TextSpan(text: '   Answer ready', style: TextStyle(fontWeight: FontWeight.w600, color: _green)),
              ]),
              style: const TextStyle(fontSize: 13, height: 1.4, color: C.text2),
            ),
          ]),
        ),
      ),
    ],
  ]);
}

class _ChatList extends StatelessWidget {
  const _ChatList({required this.chats, required this.onOpen});
  final List<DbRow> chats;
  final void Function(DbRow chat) onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Tile(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Text('Waiting on WhatsApp', style: _title), const SizedBox(height: 6), _Chats(chats: chats, onOpen: onOpen)]),
    ),
  );
}

// The ones nobody could be given. Gives back the chat to open.
class SortChats extends StatelessWidget {
  const SortChats({super.key, required this.chats});
  final List<DbRow> chats;

  @override
  Widget build(BuildContext context) => _SheetBody(title: 'WhatsApp messages', foot: const [], children: [_Chats(chats: chats, onOpen: (c) => Navigator.of(context).pop(c))]);
}

// One chat: what they wrote, and the answer that is ready, to change and send
class OneChat extends StatefulWidget {
  const OneChat({super.key, required this.chat, required this.admin, required this.names});
  final DbRow chat;
  final bool admin;
  final Map<String, String> names; // who works here, by role

  @override
  State<OneChat> createState() => _OneChatState();
}

class _OneChatState extends State<OneChat> {
  final box = TextEditingController();
  DbRow? got;
  bool failed = false, busy = false, give = false, touched = false;
  String? error;
  late final Timer timer;

  String get id => '${widget.chat['id']}';

  @override
  void initState() {
    super.initState();
    unawaited(_read());
    timer = Timer.periodic(const Duration(seconds: 8), (_) => _read());
  }

  @override
  void dispose() {
    timer.cancel();
    box.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final r = await readChat(id);
      if (!mounted) return;
      setState(() {
        got = r;
        failed = false;
        if (!touched) box.text = '${r['draft'] ?? ''}';
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
      if (mounted) Navigator.of(context).pop(true);
      return;
    } catch (e) {
      if (!mounted) return;
      final why = '$e';
      if (why.contains('something new')) {
        touched = box.text.trim().isNotEmpty; // what they had written stays
        await _read();
        error = 'Something new came in. Look again before you send.';
      } else if (why.contains('too late')) {
        await _read();
      } else {
        error = why.contains('number off') ? 'The school’s WhatsApp is switched off.' : 'That didn’t work. Try again.';
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _file(DbRow m) async {
    try {
      await launchUrl(Uri.parse('${m['url']}'), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t open that file. Try again.');
    }
  }

  static String _clock(DateTime at) => DateFormat('h:mm a', 'en_IN').format(at.toLocal()).toLowerCase();

  Widget _bubble(DbRow m) {
    final ours = m['out'] == true, kind = '${m['kind']}', body = '${m['body'] ?? ''}', url = m['url'], lost = m['state'] == 'failed', state = chatState('${m['state']}');
    return Align(
      alignment: ours ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(15, 11, 15, 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.76),
        decoration: BoxDecoration(
          color: ours ? const Color(0xFFE3F3EC) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20).copyWith(bottomRight: ours ? const Radius.circular(6) : null, bottomLeft: ours ? null : const Radius.circular(6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (url != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: InkWell(
                onTap: () => _file(m),
                child: kind == 'image'
                    ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network('$url', height: 200, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Text('Photo')))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(kind == 'audio' || kind == 'video' ? Icons.play_circle_outline_rounded : Icons.description_outlined, size: 24),
                        const SizedBox(width: 10),
                        Flexible(child: Text(kind == 'audio' ? 'Voice message' : '${(m['file'] as Map)['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.6, fontWeight: FontWeight.w600))),
                      ]),
              ),
            ),
          if (body.isNotEmpty)
            Text(body, style: const TextStyle(fontSize: 15, height: 1.45))
          else if (url == null)
            const Text('Something that only opens in WhatsApp', style: TextStyle(fontSize: 15, color: C.text2)),
          const SizedBox(height: 4),
          Text(lost ? '${m['problem']}' : '${_clock(DateTime.parse('${m['at']}'))}${ours && state.isNotEmpty ? ', $state' : ''}', style: TextStyle(fontSize: 12, color: lost ? C.danger : C.text2)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = got, role = widget.chat['role'], phone = g?['phone'];
    final others = {for (final e in widget.names.entries) if (e.key != role) e.key: e.value};
    final open = g != null && g['until'] != null && DateTime.parse('${g['until']}').isAfter(DateTime.now());
    final messages = _rows(g?['messages']);
    Widget link(String text, VoidCallback onTap) => TextButton(onPressed: busy ? null : onTap, style: TextButton.styleFrom(foregroundColor: C.text), child: Text(text));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 2), child: Text('${widget.chat['name']}', style: _title)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text('${widget.chat['sub']}${g?['stopped'] == true ? '. Asked for no more reminders' : ''}', style: const TextStyle(fontSize: 14, height: 1.4, color: C.text2)),
          ),
          if (g == null) Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 40), child: failed ? const Text('Couldn’t open the chat. Close it and try again.', style: TextStyle(color: C.danger)) : const Center(child: CircularProgressIndicator())),
          // From the end: the newest message is what matters
          if (g != null)
            Flexible(
              child: ListView(
                shrinkWrap: true,
                reverse: true,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final (i, m) in messages.indexed) ...[
                    if (i == 0 || _short(m['at']) != _short(messages[i - 1]['at']))
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_short(m['at']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: C.text3))),
                    _bubble(m),
                  ],
                ].reversed.toList(),
              ),
            ),
          if (g != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: C.danger))),
                if (give) ...[
                  for (final e in others.entries)
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: OutlinedButton(onPressed: busy ? null : () => _run(() => moveChat(id, e.key)), child: Text('${e.value}, ${aiRoles[e.key]!.title}'))),
                  link('Back', () => setState(() => give = false)),
                ] else ...[
                  if (open) ...[
                    TextField(
                      controller: box,
                      minLines: 2,
                      maxLines: 6,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Write an answer', counterText: ''),
                      style: const TextStyle(fontSize: 15, height: 1.45),
                      onChanged: (_) => setState(() => touched = true),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
                      child: Text('${!touched && box.text.isNotEmpty ? 'Check it before you send. ' : ''}Signed ${g['sign']}', style: const TextStyle(fontSize: 13, color: C.text2)),
                    ),
                    FilledButton(onPressed: busy || box.text.trim().isEmpty ? null : () => _run(() => replyChat(id, '${g['last']}', box.text.trim())), child: Text(busy ? 'Sending…' : 'Send on WhatsApp')),
                  ] else ...[
                    const _Note('WhatsApp only lets you answer for 24 hours.', back: Color(0xFFFDF3E4), color: Color(0xFF8A4D00)),
                    if (phone != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: FilledButton.icon(onPressed: () => launchUrl(Uri.parse('tel:$phone')), icon: const Icon(Icons.phone_outlined, size: 19), label: Text('Call ${'${widget.chat['name']}'.split(' ').first}')),
                      ),
                  ],
                  Wrap(alignment: WrapAlignment.center, children: [
                    link('No answer needed', () => _run(() => chatDone(id, '${g['last']}'))),
                    if (widget.admin && others.isNotEmpty) link('Give to someone else', () => setState(() => give = true)),
                  ]),
                ],
              ]),
            ),
        ]),
      ),
    );
  }
}
