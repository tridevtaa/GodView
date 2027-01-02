part of 'ai_employee.dart';

const _odd = TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: Color(0xFFA35B00));
const _hint = TextStyle(fontSize: 14.5, height: 1.4, color: C.text2);
const _small = TextStyle(fontSize: 13, height: 1.4, color: C.text3);

// What opens for a job that waits. talk: the school's WhatsApp, with the words
// that may go there and who works here with a phone number
Widget _workOn(AppState app, DbRow j, [DbRow? talk]) => switch (j['kind']) {
  'calls' => CallList(app: app, job: j),
  'upi' => UpiCheck(app: app),
  'cover' => Cover(app: app, talk: talk),
  _ => ReviewJob(app: app, job: j, talk: talk),
};

// Payments parents say they made by UPI, the odd ones first. Nothing is ticked
// to begin with: a person looks for each UTR in the bank and ticks it.
class UpiCheck extends StatefulWidget {
  const UpiCheck({super.key, required this.app});
  final AppState app;

  @override
  State<UpiCheck> createState() => _UpiCheckState();
}

class _UpiCheckState extends State<UpiCheck> {
  List<DbRow>? list;
  final on = <String>{}, why = TextEditingController();
  String? not; // the one being turned down
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    aiUpi(widget.app.school.id).then(
      (r) => mounted ? setState(() => list = r) : null,
      onError: (_) => mounted ? setState(() => error = 'Couldn’t load the payments. Close this and try again.') : null,
    );
  }

  @override
  void dispose() {
    why.dispose();
    super.dispose();
  }

  Future<void> _run(List<DbRow> claims, Future<void> Function(DbRow c) fn) async {
    setState(() {
      busy = true;
      error = null;
    });
    var bad = false;
    // One at a time: each makes a receipt
    for (final c in claims) {
      try {
        await fn(c);
        on.remove(c['id']);
      } catch (e) {
        if (!'$e'.contains('already-decided')) bad = true;
      }
    }
    unawaited(widget.app.load());
    List<DbRow>? left;
    try {
      left = await aiUpi(widget.app.school.id);
    } catch (_) {
      bad = true;
    }
    if (!mounted) return;
    if (left?.isEmpty ?? false) return Navigator.pop(context, true);
    setState(() {
      busy = false;
      not = null;
      list = left ?? list;
      if (bad) error = 'Some didn’t save. Check your internet and try again.';
    });
  }

  String _flag(DbRow c) => switch (c['flag']) {
    'used' => 'This UTR was used before${c['other'] == null ? '' : ', on ${c['other']}'}',
    'twice' => '${rupees(c['amount'] as num)} came in already: ${c['other']}',
    _ => (c['owed'] as num? ?? 0) > 0 ? 'Only ${rupees(c['owed'] as num)} is due' : 'Nothing is due',
  };

  Widget _claim(DbRow c) {
    final id = '${c['id']}', utr = '${c['utr']}'.replaceAllMapped(RegExp('(.{4})(?=.)'), (m) => '${m[1]} ');
    void flip() => setState(() => on.remove(id) || on.add(id));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MergeSemantics(
        child: InkWell(
          onTap: busy ? null : flip,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox.square(dimension: 30, child: Checkbox(value: on.contains(id), onChanged: busy ? null : (_) => flip())),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${c['name']}', style: const TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w700)),
                  Text([if (c['sub'] != null) '${c['sub']}', 'paid ${DateFormat('d MMM', 'en_IN').format(DateTime.parse('${c['on']}'))}'].join(' · '), style: _small),
                  Text('UTR $utr', style: _small.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                  if (c['flag'] != null) Text(_flag(c), style: _odd),
                ]),
              ),
              const SizedBox(width: 8),
              Text(rupees(c['amount'] as num), style: const TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
      if (not == id)
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 10, 0, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: why, maxLength: 200, decoration: const InputDecoration(labelText: 'Why, for the parent', counterText: ''), onChanged: (_) => setState(() {})),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: C.danger, minimumSize: const Size(0, 44)),
              onPressed: busy || why.text.trim().isEmpty ? null : () => _run([c], (c) => rejectUpi(id, why.text.trim())),
              child: const Text('Tell the parent'),
            ),
          ]),
        )
      else
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 28),
            child: TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      not = id;
                      why.text = c['flag'] == 'used' ? 'This UTR was already used' : 'Not in the school’s bank account';
                    }),
              child: const Text('Not received', style: TextStyle(fontSize: 13.5, color: C.text3)),
            ),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final chosen = [for (final c in list ?? const <DbRow>[]) if (on.contains(c['id'])) c];
    final first = widget.app.displayName.split(' ').first;
    return _SheetBody(
      title: 'UPI payments to check',
      error: error,
      foot: [
        FilledButton(
          onPressed: busy || chosen.isEmpty ? null : () => _run(chosen, (c) => confirmUpi('${c['id']}', first)),
          child: Text(busy ? 'Saving…' : chosen.isEmpty ? 'Confirm' : 'Confirm ${chosen.length} · ${rupees(chosen.fold<num>(0, (a, c) => a + (c['amount'] as num)))}'),
        ),
      ],
      children: [
        const Text('Tick the ones you see in the bank.', style: _hint),
        if (list == null && error == null) const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Loader())),
        for (final (i, c) in (list ?? const <DbRow>[]).indexed) ...[if (i > 0) const Divider(height: 1, color: C.border), _claim(c)],
      ],
    );
  }
}

// A name to choose from a list
class _Choose extends StatelessWidget {
  const _Choose({required this.text, required this.label, required this.items, required this.onPick, this.off = const {}});
  final String text, label;
  final List<(String, String)> items; // (email, name)
  final Set<String> off;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: label,
    enabled: onPick != null,
    onSelected: onPick,
    color: C.surface,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    itemBuilder: (_) => [for (final (email, name) in items) PopupMenuItem(value: email, enabled: !off.contains(email), child: Text(name))],
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.fromLTRB(15, 8, 9, 8),
      decoration: const ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: C.border)), color: C.surface),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500))),
        const SizedBox(width: 4),
        const Icon(Icons.expand_more_rounded, size: 20, color: C.text2),
      ]),
    ),
  );
}

// Who is away today, and someone free for each of their lessons.
class Cover extends StatefulWidget {
  const Cover({super.key, required this.app, this.talk});
  final AppState app;
  final DbRow? talk;

  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  DbRow? got; // lessons, teachers, timetable
  final pick = <String, String>{}; // lesson -> email, where changed
  bool busy = false, also = false;
  String? error;

  String get school => widget.app.school.id;
  static String _id(DbRow l) => '${l['class']}|${l['section']}|${l['period']}';
  String? _who(DbRow l) => pick[_id(l)] ?? l['pick'] as String?;
  // Why HR would ask this one
  static String _why(DbRow f) => f['subject'] == true
      ? 'Same subject'
      : f['class'] == true
      ? 'Knows the class'
      : switch (f['lessons']) {
          0 || null => 'No lessons today',
          1 => '1 lesson today',
          final n => '$n lessons today',
        };

  @override
  void initState() {
    super.initState();
    _load().catchError((_) {
      if (mounted) setState(() => error = 'Couldn’t load today. Close this and try again.');
    });
  }

  Future<void> _load() async {
    final r = await aiCover(school);
    if (!mounted) return;
    setState(() {
      got = r;
      pick.clear();
    });
  }

  Future<bool> _run(Future<void> Function() fn) async {
    setState(() {
      busy = true;
      error = null;
    });
    String? bad;
    try {
      await fn();
    } catch (e) {
      bad = '$e'.contains('not free') ? 'One of them was just given another lesson. Look again.' : 'Couldn’t save that. Try again.';
    }
    try {
      await _load();
    } catch (_) {
      // What was there stays
    }
    if (mounted) {
      setState(() {
        busy = false;
        error = bad;
      });
    }
    return bad == null;
  }

  Widget _lesson(DbRow l, List<DbRow> lessons) {
    final free = _rows(l['free']), who = _who(l), now = free.where((f) => f['email'] == who).firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xFFE6EDF7), borderRadius: BorderRadius.circular(12)),
          child: Text('${l['period']}', semanticsLabel: 'Period ${l['period']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF2B61AD))),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 9,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${l['title']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text('${l['subject']}, for ${l['away']}', style: _small),
          ]),
        ),
        const SizedBox(width: 10),
        if (free.isEmpty)
          const Text('Nobody is free', style: _odd)
        else
          Expanded(
            flex: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Choose(
                text: now == null ? 'Choose' : '${now['name']}',
                label: 'Who takes ${l['title']}, period ${l['period']}',
                items: [for (final f in free) ('${f['email']}', '${f['name']}')],
                off: {for (final x in lessons) if (x != l && x['period'] == l['period']) ?_who(x)},
                onPick: busy ? null : (email) => setState(() => pick[_id(l)] = email),
              ),
              if (now != null) Padding(padding: const EdgeInsets.fromLTRB(15, 4, 0, 0), child: Text(l['cover'] == now['email'] ? 'Told' : _why(now), style: _small)),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lessons = _rows(got?['lessons']), teachers = _rows(got?['teachers']);
    final open = [for (final l in lessons) if (_who(l) != null && _who(l) != l['cover']) l];
    final away = [for (final t in teachers) if (t['away'] == true && (t['said'] == true || lessons.any((l) => l['from'] == t['email']))) t];
    final wa = _waOf(widget.talk, 'cover'), reach = open.where((l) => _hasPhone(widget.talk, _who(l))).firstOrNull;
    return _SheetBody(
      title: 'Teachers away today',
      error: error,
      foot: [
        FilledButton(
          onPressed: busy || open.isEmpty
              ? null
              : () async {
                  final set = [for (final l in open) {'class': l['class'], 'section': l['section'], 'period': l['period'], 'email': _who(l)}];
                  if (await _run(() => setCover(school, set, whatsapp: wa != null && reach != null && also)) && context.mounted) Navigator.pop(context, true);
                },
          child: Text(busy ? 'Saving…' : open.isEmpty ? 'Approve' : 'Approve and tell ${open.map(_who).toSet().length}'),
        ),
      ],
      children: [
        if (got == null && error == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Loader()))
        else if (got != null && got!['timetable'] != true)
          const Text('Add the timetable first: it says who teaches what, and when.', style: _hint)
        else if (got != null) ...[
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final t in away)
              Container(
                padding: const EdgeInsets.only(left: 16, right: 4),
                decoration: const ShapeDecoration(shape: StadiumBorder(), color: C.surface2),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text('${t['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600))),
                  TextButton(onPressed: busy ? null : () => _run(() => setAway(school, '${t['email']}', false)), child: const Text('Is here', style: TextStyle(fontSize: 13))),
                ]),
              ),
            _Choose(
              text: away.isEmpty ? 'Who is away?' : 'Someone else',
              label: 'Who is away',
              items: [for (final t in teachers) if (!away.contains(t)) ('${t['email']}', '${t['name']}')],
              onPick: busy ? null : (email) => _run(() => setAway(school, email, true)),
            ),
          ]),
          const SizedBox(height: 6),
          for (final (i, l) in lessons.indexed) ...[if (i > 0) const Divider(height: 1, color: C.border), _lesson(l, lessons)],
          if (wa != null && reach != null)
            _Also(
              on: also,
              onChanged: (on) => setState(() => also = on),
              words: wa,
              person: {
                'name': _rows(reach['free']).where((f) => f['email'] == _who(reach)).firstOrNull?['name'],
                'sub': [for (final l in open) if (_who(l) == _who(reach)) '${l['title']}, period ${l['period']} (${l['subject']})'].join(' and '),
              },
            ),
          if (away.isNotEmpty && lessons.isEmpty) const Padding(padding: EdgeInsets.only(top: 10), child: Text('No lessons to cover today.', style: _hint)),
        ],
      ],
    );
  }
}
