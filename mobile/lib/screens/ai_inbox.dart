part of 'ai_employee.dart';

// The school's WhatsApp, as on the web (WaInbox.jsx): who waits first, then
// those answered lately, and each chat on a screen of its own.

// How many of these screens are open: no note about a message then
int _waOpen = 0;
bool get waOnScreen => _waOpen > 0;

// chat: the one to open first, over the list
void openWhatsApp(BuildContext context, AppState app, {String? chat}) {
  final nav = Navigator.of(context);
  nav.push(MaterialPageRoute(builder: (_) => WaInbox(app: app)));
  if (chat != null) nav.push(MaterialPageRoute(builder: (_) => WaChat(app: app, chat: {'id': chat})));
}

String _clock(Object? at) => DateFormat('h:mm a', 'en_IN').format(DateTime.parse('$at').toLocal()).toLowerCase();
String _dayOf(Object? at) {
  final d = DateTime.parse('$at').toLocal(), now = DateTime.now();
  return switch (DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => DateFormat('d MMM', 'en_IN').format(d),
  };
}

// Their face, still: there may be many on a screen
class _Still extends StatelessWidget {
  const _Still(this.role, {required this.size});
  final String role;
  final double size;

  @override
  Widget build(BuildContext context) => aiRoles[role]?.pic != null
      ? _Dot(aiRoles[role]!.pic!, size: size)
      : ClipOval(child: Image.asset('assets/employee/${role == 'receptionist' ? 'face' : '$role-face'}.jpg', width: size, height: size, fit: BoxFit.cover, excludeFromSemantics: true));
}

// Who wrote, with the AI employee they wrote to in the corner
class WaFace extends StatelessWidget {
  const WaFace({super.key, required this.chat, this.size = 48, this.to = true});
  final DbRow chat;
  final double size;
  final bool to;

  @override
  Widget build(BuildContext context) {
    final name = '${chat['name'] ?? ''}', role = chat['role'] as String?;
    return SizedBox.square(
      dimension: size,
      child: Stack(clipBehavior: Clip.none, children: [
        if (name.isEmpty || name.startsWith(RegExp(r'[+\d]')))
          Container(alignment: Alignment.center, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFEDEFF2)), child: Icon(Icons.person_outline_rounded, size: size * 0.5, color: C.text2))
        else
          Initials(name, size: size),
        if (to && role != null)
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(padding: const EdgeInsets.all(2), decoration: const BoxDecoration(shape: BoxShape.circle, color: C.appBg), child: _Still(role, size: size * 0.42)),
          ),
      ]),
    );
  }
}

// Sent, delivered, read, as WhatsApp shows them
class _Ticks extends StatelessWidget {
  const _Ticks(this.state, {required this.color, required this.read});
  final Object? state;
  final Color color, read;

  static const _said = {'queued': 'Sending', 'sending': 'Sending', 'sent': 'Sent', 'delivered': 'Delivered', 'read': 'Read'};

  @override
  Widget build(BuildContext context) => _said[state] == null
      ? const SizedBox.shrink()
      : Semantics(
          label: _said[state],
          child: state == 'queued' || state == 'sending'
              ? Icon(Icons.schedule_rounded, size: 13, color: color)
              : Icon(state == 'sent' ? Icons.done_rounded : Icons.done_all_rounded, size: 16, color: state == 'read' ? read : color),
        );
}

class WaInbox extends StatefulWidget {
  const WaInbox({super.key, required this.app});
  final AppState app;

  @override
  State<WaInbox> createState() => _WaInboxState();
}

class _WaInboxState extends State<WaInbox> {
  DbRow? talk;
  bool failed = false;
  late final Timer timer;

  @override
  void initState() {
    super.initState();
    _waOpen++;
    unawaited(_load());
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _load();
    });
  }

  @override
  void dispose() {
    _waOpen--;
    timer.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await schoolChats(widget.app.school.id);
      if (!mounted) return;
      setState(() {
        talk = r;
        failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _open(DbRow c) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WaChat(app: widget.app, chat: c)));
    if (mounted) await _load();
  }

  Widget _row(DbRow c, bool waiting) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () => _open(c),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
      child: Row(children: [
        WaFace(chat: c),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${c['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: waiting ? FontWeight.w700 : FontWeight.w600))),
              const SizedBox(width: 8),
              Text(_dayOf(c['at']) == 'Today' ? _clock(c['at']) : _dayOf(c['at']), style: const TextStyle(fontSize: 12, color: C.text3)),
            ]),
            const SizedBox(height: 3),
            Row(children: [
              if (c['failed'] == true || c['state'] == 'failed')
                const Expanded(child: Text('Not sent', style: TextStyle(fontSize: 14, color: C.danger)))
              else ...[
                if (c['ours'] == true) Padding(padding: const EdgeInsets.only(right: 4), child: _Ticks(c['state'], color: C.text3, read: const Color(0xFF2F9FE0))),
                Expanded(child: Text('${c['says'] ?? ''}'.replaceAll('\n', ' '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: waiting ? C.text : C.text3))),
              ],
              if (waiting)
                Semantics(
                  label: c['ready'] == true ? 'Answer ready' : 'Waiting for an answer',
                  child: Container(width: 10, height: 10, margin: const EdgeInsets.only(left: 10), decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF25D366))),
                ),
            ]),
          ]),
        ),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final waiting = _rows(talk?['chats']), all = [for (final c in waiting) (c, true), for (final c in _rows(talk?['recent'])) (c, false)];
    return Scaffold(
      backgroundColor: C.appBg,
      appBar: AppBar(title: const Text('WhatsApp')),
      body: talk == null
          ? failed
                ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote('Couldn’t load the chats. Check your internet and try again.', onRetry: _load))
                : const Center(child: Loader())
          : RefreshIndicator(
              onRefresh: _load,
              child: all.isEmpty
                  ? ListView(children: const [EmptyNote('No messages yet')])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 40),
                      itemCount: all.length,
                      separatorBuilder: (_, _) => const Padding(padding: EdgeInsets.only(left: 70), child: Divider(height: 1)),
                      itemBuilder: (_, i) => _row(all[i].$1, all[i].$2),
                    ),
            ),
    );
  }
}

// One chat. The answer that is ready sits in the box, to change and send.
// chat: its row from a list, or only its id from a notification.
class WaChat extends StatefulWidget {
  const WaChat({super.key, required this.app, required this.chat});
  final AppState app;
  final DbRow chat;

  @override
  State<WaChat> createState() => _WaChatState();
}

class _WaChatState extends State<WaChat> {
  final box = TextEditingController();
  DbRow? got;
  Map<String, String> names = const {}; // who works here, by role
  bool failed = false, busy = false, touched = false;
  String? error;
  _Adds? file; // goes with the answer
  Object? looked; // the message whose offer was looked at
  int seq = 0;
  late final Timer timer;

  String get id => '${widget.chat['id']}';
  DbRow get who => {...widget.chat, ...?got};

  @override
  void initState() {
    super.initState();
    _waOpen++;
    unawaited(_read());
    unawaited(aiEmployeeJobs(widget.app.school.id).then((r) => mounted ? setState(() => names = _names(r)) : null, onError: (_) {}));
    timer = Timer.periodic(const Duration(seconds: 5), (_) => busy ? null : _read());
  }

  @override
  void dispose() {
    _waOpen--;
    timer.cancel();
    box.dispose();
    super.dispose();
  }

  // Only the last one asked for counts
  Future<void> _read() async {
    final at = ++seq;
    try {
      final r = await readChat(id);
      if (!mounted || at != seq) return;
      setState(() {
        got = r;
        failed = false;
        final ready = r['waiting'] == true ? '${r['draft'] ?? ''}' : '';
        if (!touched && box.text != ready) box.text = ready;
      });
      if (r['waiting'] == true && r['offer'] != null && looked != r['last'] && !touched) {
        looked = r['last'];
        unawaited(_offer(r['offer'] as Map));
      }
    } catch (_) {
      if (mounted && at == seq) setState(() => failed = true);
    }
  }

  // What was offered with the answer, made here and shown as it will go out
  Future<void> _offer(Map offer) async {
    try {
      final p = offeredPaper(papersOf(await chatPapers(id)), offer);
      if (p == null) return;
      final it = _Adds(p.name, await p.draw(), 'image/png');
      if (mounted && file == null && !touched) setState(() => file = it);
    } catch (_) {
      // It can still be picked
    }
  }

  // A QR to pay with, a receipt, or a photo
  Future<void> _add() async {
    final pick = await _lift<Object>(context, _AddSheet(chat: id));
    if (pick == null || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      _Adds? it;
      if (pick is WaPaper) {
        it = _Adds(pick.name, await pick.draw(), 'image/png');
        // Words about another paper don't fit this one
        if (box.text.trim().isEmpty || (!touched && got?['offer'] != null)) {
          box.text = pick.words;
          touched = true;
        }
      } else {
        final photo = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000, imageQuality: 85, requestFullMetadata: false);
        if (photo != null) {
          final bytes = await photo.readAsBytes(), png = bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50;
          if (!png && !(bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8)) throw const FormatException('Pick a JPG or PNG photo.');
          if (bytes.length > 5 * 1024 * 1024) throw const FormatException('That photo is over 5 MB.');
          it = _Adds('Photo.${png ? 'png' : 'jpg'}', bytes, png ? 'image/png' : 'image/jpeg');
        }
      }
      if (mounted && it != null) setState(() => file = it);
    } catch (e) {
      if (mounted) setState(() => error = e is FormatException ? e.message : 'Couldn’t make that. Try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      busy = true;
      error = null;
    });
    String? wrong;
    try {
      await fn();
      unawaited(widget.app.refreshWa());
      await _read();
    } catch (e) {
      final why = '$e';
      if (why.contains('something new')) {
        touched = box.text.trim().isNotEmpty; // what was written stays
        await _read();
        wrong = 'They just wrote again. Read it, then send.';
      } else if (why.contains('too late')) {
        await _read();
      } else if (why.contains('too long')) {
        wrong = 'Make the message shorter to send it with a picture.';
      } else {
        wrong = why.contains('number off') ? 'The school’s WhatsApp is switched off.' : 'That didn’t work. Try again.';
      }
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      error = wrong;
    });
  }

  Future<void> _send() => _run(() async {
    final f = file;
    if (f != null) f.path ??= await addChatFile(widget.app.school.id, id, f.bytes, f.type);
    await replyChat(id, '${got!['last']}', box.text.trim(), file: f == null ? null : {'name': f.name, 'path': f.path!});
    HapticFeedback.lightImpact();
    if (!mounted) return;
    touched = false;
    file = null;
    box.clear();
  });

  Future<void> _done() => _run(() => chatDone(id, '${got!['last']}'));

  Future<void> _file(DbRow m) async {
    try {
      await launchUrl(Uri.parse('${m['url']}'), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t open that file. Try again.');
    }
  }

  // Full size, to check it before it goes
  void _look(_Adds f) => showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: Colors.white,
      child: GestureDetector(onTap: () => Navigator.pop(c), child: InteractiveViewer(child: Image.memory(f.bytes))),
    ),
  );

  void _call() => launchUrl(Uri.parse('tel:${got!['phone']}'));

  Widget _bubble(DbRow m, bool same) {
    final ours = m['out'] == true, kind = '${m['kind']}', body = '${m['body'] ?? ''}', url = m['url'], ink = ours ? Colors.white : C.text;
    return Padding(
      padding: EdgeInsets.only(top: same ? 3 : 10),
      child: Column(crossAxisAlignment: ours ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          decoration: BoxDecoration(
            color: ours ? C.brand : C.surface,
            border: ours ? null : Border.all(color: C.border),
            borderRadius: BorderRadius.circular(18).copyWith(bottomRight: ours ? const Radius.circular(6) : null, bottomLeft: ours ? null : const Radius.circular(6)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (url != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 5),
                child: InkWell(
                  onTap: () => _file(m),
                  child: kind == 'image'
                      ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network('$url', height: 220, fit: BoxFit.cover, errorBuilder: (_, _, _) => Text('Photo', style: TextStyle(color: ink))))
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(kind == 'audio' || kind == 'video' ? Icons.play_circle_outline_rounded : Icons.description_outlined, size: 26, color: ink),
                          const SizedBox(width: 10),
                          Flexible(child: Text(kind == 'audio' ? 'Voice message' : '${(m['file'] as Map?)?['name'] ?? 'File'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.6, fontWeight: FontWeight.w600, color: ink))),
                        ]),
                ),
              ),
            if (body.isNotEmpty)
              Text(body, style: TextStyle(fontSize: 15, height: 1.38, color: ink))
            else if (url == null)
              Text('Something that only opens in WhatsApp', style: TextStyle(fontSize: 15, color: ours ? Colors.white70 : C.text2)),
            const SizedBox(height: 3),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_clock(m['at']), style: TextStyle(fontSize: 11.5, color: ours ? Colors.white70 : C.text3)),
              if (ours) Padding(padding: const EdgeInsets.only(left: 4), child: _Ticks(m['state'], color: Colors.white70, read: const Color(0xFF8FD6FF))),
            ]),
          ]),
        ),
        if (m['state'] == 'failed') Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 0), child: Text('${m['problem'] ?? 'Not sent'}', style: const TextStyle(fontSize: 12.5, color: C.danger))),
      ]),
    );
  }

  // Who in the AI staff has it. The owner and admins can give it to another.
  Widget? _with() {
    final role = who['role'] as String?, name = names[role], others = [for (final e in names.entries) if (e.key != role && aiRoles.containsKey(e.key)) e];
    if (got == null || names.isEmpty) return null;
    final gives = widget.app.isAdmin && others.isNotEmpty;
    final look = Row(mainAxisSize: MainAxisSize.min, children: [
      if (name != null) _Still(role!, size: 30) else if (gives) const Text('Give to', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      if (gives) const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: C.text2),
    ]);
    if (!gives) return name == null ? null : Tooltip(message: 'With $name', child: look);
    return PopupMenuButton<String>(
      tooltip: name == null ? 'Give it to someone' : 'With $name. Give it to someone else',
      enabled: !busy,
      position: PopupMenuPosition.under,
      color: C.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      onSelected: (r) => _run(() => moveChat(id, r)),
      itemBuilder: (_) => [
        for (final e in others)
          PopupMenuItem(
            value: e.key,
            height: 60,
            child: Row(children: [
              _Still(e.key, size: 38),
              const SizedBox(width: 12),
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                Text(aiRoles[e.key]!.title, style: const TextStyle(fontSize: 13, color: C.text2)),
              ]),
            ]),
          ),
      ],
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: look),
    );
  }

  Widget _foot(DbRow g) {
    final open = DateTime.tryParse('${g['until']}')?.isAfter(DateTime.now()) ?? false, waiting = g['waiting'] == true, role = who['role'] as String?, name = names[role];
    final ready = waiting && !touched && '${g['draft'] ?? ''}'.isNotEmpty;
    final last = _rows(g['messages']).lastOrNull;
    // The answer takes a moment; after that there is none to come
    final tried = waiting && g['draft'] == null && last != null && DateTime.now().difference(DateTime.parse('${last['at']}')).inSeconds > 45;
    final note = ready ? '${name ?? 'Godview'} wrote this. Check it, then send.' : !touched && tried && name != null ? '$name doesn’t have this answer. Write it yourself.' : '';
    Widget link(String text) => TextButton(
      onPressed: busy ? null : _done,
      style: TextButton.styleFrom(foregroundColor: C.text, padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 44)),
      child: Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (error != null) Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6), child: Text(error!, style: const TextStyle(color: C.danger))),
        if (!open)
          Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              const Expanded(child: Text('WhatsApp only lets you answer for 24 hours.', style: TextStyle(fontSize: 14, height: 1.35, color: C.text2))),
              if (waiting) link('Done'),
              if (g['phone'] != null) FilledButton(onPressed: _call, style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 20)), child: const Text('Call')),
            ]),
          )
        else ...[
          if (waiting)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Row(children: [
                if (note.isNotEmpty && name != null) ...[_Still(role!, size: 24), const SizedBox(width: 8)],
                Expanded(child: Text(note, style: const TextStyle(fontSize: 13, height: 1.3, color: C.text2))),
                link('No answer needed'),
              ]),
            ),
          if (file case final f?)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: C.surface, border: Border.all(color: C.border), borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                GestureDetector(
                  onTap: () => _look(f),
                  child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(f.bytes, height: 96, width: 78, fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: 'Look at it')),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(f.name.replaceFirst(RegExp(r'\.[^.]*$'), ''), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'Take it off', onPressed: busy ? null : () => setState(() => file = null), icon: const Icon(Icons.close_rounded, size: 20, color: C.text2)),
              ]),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 3, right: 4),
              child: IconButton(tooltip: 'Attach', onPressed: busy ? null : _add, style: IconButton.styleFrom(fixedSize: const Size(44, 44)), icon: const Icon(Icons.add_rounded, size: 26)),
            ),
            Expanded(
              child: TextField(
                controller: box,
                minLines: 1,
                maxLines: 6,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Message', counterText: ''),
                style: const TextStyle(fontSize: 15, height: 1.4),
                onChanged: (_) => setState(() => touched = true),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'Send on WhatsApp',
              onPressed: busy || (box.text.trim().isEmpty && file == null) ? null : _send,
              style: IconButton.styleFrom(backgroundColor: C.brand, fixedSize: const Size(50, 50)),
              icon: const Icon(Icons.send_rounded, size: 20),
            ),
          ]),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = got, messages = _rows(g?['messages']), give = _with();
    final sub = [if (who['sub'] != null) '${who['sub']}', if (g?['stopped'] == true) 'Wants no reminders'].join('. ');
    return Scaffold(
      backgroundColor: C.appBg,
      appBar: AppBar(
        titleSpacing: 0,
        title: who['name'] == null
            ? null
            : Row(children: [
                WaFace(chat: who, size: 38, to: false),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${who['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
                    if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.text3, fontWeight: FontWeight.w400)),
                  ]),
                ),
              ]),
        actions: [
          ?give,
          if (g?['phone'] != null) IconButton(tooltip: 'Call', onPressed: _call, icon: const Icon(Icons.phone_outlined, size: 22)),
          const SizedBox(width: 4),
        ],
      ),
      body: g == null
          ? failed
                ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote('Couldn’t open the chat. Check your internet and try again.', onRetry: _read))
                : const Center(child: Loader())
          : Column(children: [
              Expanded(
                // From the end: the newest message is what matters
                child: ListView(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  children: [
                    for (final (i, m) in messages.indexed) ...[
                      if (i == 0 || _dayOf(m['at']) != _dayOf(messages[i - 1]['at'])) Padding(padding: const EdgeInsets.only(top: 14, bottom: 4), child: Center(child: Pill(_dayOf(m['at']), color: C.text3, soft: C.surface2))),
                      _bubble(m, i > 0 && messages[i - 1]['out'] == m['out'] && _dayOf(m['at']) == _dayOf(messages[i - 1]['at'])),
                    ],
                  ].reversed.toList(),
                ),
              ),
              _foot(g),
            ]),
    );
  }
}

class _Adds {
  _Adds(this.name, this.bytes, this.type);
  final String name, type;
  final Uint8List bytes;
  String? path; // once it's up
}

// What may go with the answer. Gives back a WaPaper, or 'photo'.
class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.chat});
  final String chat;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  List<WaPaper>? list;

  @override
  void initState() {
    super.initState();
    chatPapers(widget.chat).then((k) => mounted ? setState(() => list = papersOf(k)) : null, onError: (_) => mounted ? setState(() => list = const []) : null);
  }

  Widget _row(IconData icon, String title, String? sub, Object pick) => ListTile(
    onTap: () => Navigator.pop(context, pick),
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    leading: CircleAvatar(radius: 21, backgroundColor: const Color(0xFFE3F6E9), child: Icon(icon, size: 21, color: const Color(0xFF157A3E))),
    title: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
    subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 13.5, color: C.text2)),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: list == null
        ? const Padding(padding: EdgeInsets.fromLTRB(20, 20, 20, 60), child: Center(heightFactor: 1, child: Loader()))
        : ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
            for (final p in list!) _row(p.payment == null ? Icons.qr_code_rounded : Icons.receipt_long_outlined, p.title, p.sub, p),
            _row(Icons.photo_outlined, 'Photo', null, 'photo'),
          ]),
  );
}
