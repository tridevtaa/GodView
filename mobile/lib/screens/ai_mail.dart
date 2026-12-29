part of 'ai_employee.dart';

String _short(Object? d) => DateFormat('d MMM', 'en_IN').format(DateTime.parse('$d').toLocal());
int _daysTo(Object? d) => DateTime.parse('$d').difference(DateTime.parse(localDay())).inDays;
const _amber = Color(0xFFA35B00);

// Emails as a list: what each is about, who sent it, and by when
class _Mails extends StatelessWidget {
  const _Mails({required this.mails, required this.onOpen});
  final List<DbRow> mails;
  final void Function(DbRow mail) onOpen;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final (i, m) in mails.indexed) ...[
      if (i > 0) const Divider(height: 1, color: C.border),
      InkWell(
        onTap: () => onOpen(m),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${m['title']}', style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(text: '${m['from']}, ${_short(m['at'])}', children: [
                if (m['due'] != null) TextSpan(text: '   ${_daysTo(m['due']) < 0 ? 'Was due' : 'By'} ${_short(m['due'])}', style: TextStyle(fontWeight: FontWeight.w600, color: _daysTo(m['due']) <= 7 ? _amber : C.text)),
              ]),
              style: const TextStyle(fontSize: 13, height: 1.4, color: C.text2),
            ),
          ]),
        ),
      ),
    ],
  ]);
}

// On the page of the one they're for
class _MailList extends StatefulWidget {
  const _MailList({required this.mails, required this.onOpen});
  final List<DbRow> mails;
  final void Function(DbRow mail) onOpen;

  @override
  State<_MailList> createState() => _MailListState();
}

class _MailListState extends State<_MailList> {
  bool all = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Tile(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('From the school’s email', style: _title),
        const SizedBox(height: 6),
        _Mails(mails: all ? widget.mails : widget.mails.take(5).toList(), onOpen: widget.onOpen),
        if (widget.mails.length > 5 && !all) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => setState(() => all = true), child: Text('Show all ${widget.mails.length}'))),
      ]),
    ),
  );
}

// The ones nobody could be given. Gives back the email to open.
class SortMail extends StatelessWidget {
  const SortMail({super.key, required this.mails});
  final List<DbRow> mails;

  @override
  Widget build(BuildContext context) {
    final real = [for (final m in mails) if (m['kind'] != 'junk') m], junk = [for (final m in mails) if (m['kind'] == 'junk') m];
    void open(DbRow m) => Navigator.of(context).pop(m);
    return _SheetBody(title: 'Emails to sort', foot: const [], children: [
      if (real.isEmpty) const Text('Nothing to sort.', style: TextStyle(fontSize: 15, color: C.text2)) else _Mails(mails: real, onOpen: open),
      if (junk.isNotEmpty) _More('Junk (${junk.length}), deleted after 7 days', child: _Mails(mails: junk, onOpen: open)),
    ]);
  }
}

// A line that opens what's under it
class _More extends StatefulWidget {
  const _More(this.label, {required this.child, this.open = false});
  final String label;
  final Widget child;
  final bool open;

  @override
  State<_More> createState() => _MoreState();
}

class _MoreState extends State<_More> {
  late bool open = widget.open;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Semantics(
      expanded: open,
      button: true,
      child: InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(children: [
            Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 14, color: C.text2))),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: C.text2),
          ]),
        ),
      ),
    ),
    if (open) widget.child,
  ]);
}

// One email: what it says, what to do, its papers and its own words
class OneMail extends StatefulWidget {
  const OneMail({super.key, required this.app, required this.mail, required this.admin, required this.names});
  final AppState app;
  final DbRow mail;
  final bool admin;
  final Map<String, String> names; // who works here, by role

  @override
  State<OneMail> createState() => _OneMailState();
}

class _OneMailState extends State<OneMail> {
  DbRow? got; // body, files
  bool failed = false, busy = false, added = false;
  String? error;

  DbRow get mail => widget.mail;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      final r = await readMail('${mail['id']}');
      if (mounted) setState(() => got = r);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _move(String to, {bool calendar = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (calendar && !added) {
        await addMailDay(widget.app.school.id, '${mail['title']}', '${mail['due']}', '${mail['todo'] ?? ''}');
        added = true; // trying again after half of it failed doesn't add it twice
      }
      await moveMail('${mail['id']}', to);
    } catch (e) {
      if (!'$e'.contains('done already')) {
        if (mounted) {
          setState(() {
            busy = false;
            error = 'Couldn’t save that. Try again.';
          });
        }
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _file(DbRow f) async {
    try {
      await launchUrl(Uri.parse(await mailFileUrl('${f['path']}')), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t open that file. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = mail['role'] as String?, todo = '${mail['todo'] ?? ''}', files = _rows(got?['files']), body = '${got?['body'] ?? ''}';
    final dated = widget.admin && mail['due'] != null && _daysTo(mail['due']) >= 0;
    Widget big(String text, String to, {bool calendar = false}) => FilledButton(onPressed: busy ? null : () => _move(to, calendar: calendar), child: Text(text));
    Widget plain(String text, String to) => OutlinedButton(onPressed: busy ? null : () => _move(to), child: Text(text));
    Widget link(String text, String to) => TextButton(onPressed: busy ? null : () => _move(to), style: TextButton.styleFrom(foregroundColor: C.danger), child: Text(text));
    return _SheetBody(
      title: '${mail['title']}',
      error: error,
      foot: [
        if (role != null) ...[
          if (dated) ...[big('Add ${_short(mail['due'])} to the calendar', 'done', calendar: true), const SizedBox(height: 8), plain('Done', 'done')] else big('Done', 'done'),
          if (widget.admin) link('Not for ${widget.names[role]}', 'sort'),
        ] else ...[
          for (final r in const ['office', 'accountant'])
            if (widget.names[r] != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: plain('Give to ${widget.names[r]}, ${aiRoles[r]!.title}', r)),
          big('Done', 'done'),
          if (mail['kind'] != 'junk') link('It’s junk', 'junk'),
        ],
      ],
      children: [
        Text('${mail['from']}', style: const TextStyle(fontSize: 15)),
        if (mail['from'] != mail['email']) Text('${mail['email']}', style: const TextStyle(fontSize: 13, height: 1.4, color: C.text2)),
        if (mail['confirmed'] != true) const _Note('We couldn’t confirm who sent this. Check before you act on it.', back: Color(0xFFFDF3E4), color: Color(0xFF8A4D00)),
        if (todo.isNotEmpty) _Note(todo),
        if (failed) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Couldn’t open the email. Close it and try again.', style: TextStyle(color: C.danger))),
        if (got == null && !failed) const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: CircularProgressIndicator())),
        for (final f in files)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Material(
              color: C.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.border)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _file(f),
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Row(children: [
                    const Icon(Icons.description_outlined, size: 21),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${f['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                  ]),
                ),
              ),
            ),
          ),
        if (body.isNotEmpty)
          _More('Read the email', open: role == null || (todo.isEmpty && files.isEmpty), child: Padding(padding: const EdgeInsets.only(bottom: 8), child: SelectableText(body, style: const TextStyle(fontSize: 14.5, height: 1.5)))),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.back = const Color(0xFFF3F4F6), this.color = C.text2});
  final String text;
  final Color back, color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(16)),
    child: Text(text, style: TextStyle(fontSize: 14.5, height: 1.45, color: color)),
  );
}

class _Copy extends StatefulWidget {
  const _Copy(this.text, {this.size = 15});
  final String text;
  final double size;

  @override
  State<_Copy> createState() => _CopyState();
}

class _CopyState extends State<_Copy> {
  bool done = false;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(18)),
    child: Row(children: [
      Expanded(child: Text(widget.text, style: TextStyle(fontSize: widget.size, fontWeight: FontWeight.w600))),
      const SizedBox(width: 10),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: widget.text));
          if (mounted) setState(() => done = true);
        },
        child: Text(done ? 'Copied' : 'Copy', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
      ),
    ]),
  );
}

// The school's own address, and the three steps that make Gmail use it
class MailSetup extends StatefulWidget {
  const MailSetup({super.key, required this.app, required this.box});
  final AppState app;
  final DbRow box;

  @override
  State<MailSetup> createState() => _MailSetupState();
}

class _MailSetupState extends State<MailSetup> {
  late DbRow now = widget.box;
  late int step = now['ready'] == true ? 0 : 1; // 0: set up already
  bool busy = false;
  String? error, sure;
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _set(String what) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final address = await mailAddress(widget.app.school.id, what);
      if (!mounted) return;
      if (what == 'stop') return Navigator.of(context).pop(true);
      setState(() {
        now = {...now, 'address': address, 'code': null, 'code_for': null};
        sure = null;
        if (what == 'new') step = 1;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'That didn’t work. Try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  void _go(int to) {
    timer?.cancel();
    setState(() => step = to);
    // Gmail sends its code within a minute or so
    if (to == 2 && now['code'] == null) {
      unawaited(_look());
      timer = Timer.periodic(const Duration(seconds: 5), (_) => _look());
    }
  }

  Future<void> _look() async {
    try {
      final b = await schoolMail(widget.app.school.id);
      if (!mounted || b['code'] == null) return;
      timer?.cancel();
      setState(() => now = b);
    } catch (_) {
      // Looks again in a moment
    }
  }

  @override
  Widget build(BuildContext context) {
    const quiet = TextStyle(fontSize: 14.5, height: 1.45, color: C.text2);
    Widget next(String label, VoidCallback onTap) => FilledButton(onPressed: busy ? null : onTap, child: Text(label));
    Widget twice(String what, String label, String yes) => TextButton(
      onPressed: busy ? null : () => sure == what ? _set(what) : setState(() => sure = what),
      style: TextButton.styleFrom(foregroundColor: C.danger),
      child: Text(sure == what ? yes : label),
    );
    Widget how(List<String> lines) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, l) in lines.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 24, child: Text('${i + 1}.', style: const TextStyle(fontSize: 15, height: 1.45))), Expanded(child: Text(l, style: const TextStyle(fontSize: 15, height: 1.45)))]),
        ),
    ]);

    if (now['address'] == null) {
      return _SheetBody(title: 'School email', error: error, foot: [next(busy ? 'Working…' : 'Get the school’s address', () => _set('open'))], children: [
        for (final (pic, what, who) in const [('loudspeaker', 'CBSE and office notices', 'Admin head'), ('rupee', 'Statements and bills', 'Accountant')])
          Padding(padding: const EdgeInsets.only(bottom: 16), child: Row(children: [Pic(pic, size: 40), const SizedBox(width: 16), Expanded(child: _Two(what, 'go to your $who'))])),
        const Text('Forward the emails you choose. Godview never signs in to your Gmail.', style: quiet),
      ]);
    }
    final code = now['code'];
    return _SheetBody(
      title: const ['School email', 'Add this address in Gmail', 'Enter Gmail’s code', 'Choose what to forward'][step],
      error: error,
      foot: [
        if (step == 1) next('Next', () => _go(2)),
        if (step == 2) next(code != null ? 'Next' : 'Skip, not Gmail', () => _go(3)),
        if (step == 3) next('Done', () => Navigator.of(context).pop(true)),
        if (step == 0) ...[
          OutlinedButton(onPressed: busy ? null : () => _go(1), child: const Text('Show the steps')),
          twice('new', 'Get a new address', 'Yes, the old one stops now'),
          twice('stop', 'Stop', 'Yes, stop receiving emails'),
        ],
      ],
      children: [
        if (step > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Semantics(
              label: 'Step $step of 3',
              child: Row(children: [
                for (final n in const [1, 2, 3]) ...[if (n > 1) const SizedBox(width: 6), Expanded(child: Container(height: 4, decoration: BoxDecoration(color: n <= step ? C.text : C.border, borderRadius: BorderRadius.circular(4))))],
              ]),
            ),
          ),
        if (step < 2) _Copy('${now['address']}'),
        if (step == 1) how(const ['On a computer, open Gmail, then Settings, then Forwarding', 'Press “Add a forwarding address” and enter it']),
        if (step == 2)
          if (code != null) ...[
            _Copy('$code', size: 26),
            Text('${'${now['code_for'] ?? ''}'.isEmpty ? '' : 'Asked for by ${now['code_for']}. '}Enter it in Gmail and press Verify.', style: quiet),
          ] else
            const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Row(children: [_Pulse(), SizedBox(width: 12), Expanded(child: Text('Waiting for Gmail. It takes about a minute.', style: TextStyle(fontSize: 15)))])),
        if (step == 3) ...[
          const _Copy(mailSearch),
          how(const ['Enter this in Gmail’s search and open the search options', 'Press “Create filter”', 'Tick “Forward it to” and pick the school’s address']),
          const Text('Add your bank’s email address to the search too.', style: quiet),
        ],
      ],
    );
  }
}
