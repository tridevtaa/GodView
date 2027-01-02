part of 'ai_employee.dart';

// What the AI staff do by themselves, as on the web (Automations.jsx): each
// with its switch. On asks when and with which words first; off is at once.

class AutoScreen extends StatefulWidget {
  const AutoScreen({super.key, required this.app, required this.staff, required this.first, this.talk});
  final AppState app;
  final List<DbRow> staff, first; // who works here; the automations as they were
  final DbRow? talk; // the school's WhatsApp

  @override
  State<AutoScreen> createState() => _AutoScreenState();
}

class _AutoScreenState extends State<AutoScreen> {
  late List<DbRow> autos = widget.first;
  String? busy; // the job being turned off

  Future<void> _load() async {
    try {
      final r = await aiAutos(widget.app.school.id);
      if (mounted) setState(() => autos = r);
    } catch (_) {
      // What was there stays
    }
  }

  Future<void> _edit(DbRow a) async {
    if (await _sheet(context, AutoSheet(app: widget.app, auto: a, talk: widget.talk))) await _load();
  }

  Future<void> _off(DbRow a) async {
    setState(() => busy = '${a['job']}');
    try {
      await setAuto(widget.app.school.id, {...a, 'on': false});
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t turn that off. Try again.')));
    }
    if (mounted) setState(() => busy = null);
  }

  Widget _row(DbRow a, String what) => InkWell(
    onTap: () => _edit(a),
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(what, style: const TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w500)),
            if (a['problem'] == true)
              const Text('The last one didn’t go out', style: TextStyle(fontSize: 13.5, height: 1.5, color: C.danger))
            else if (a['on'] == true)
              Text(autoRule(a), style: const TextStyle(fontSize: 13.5, height: 1.5, color: C.text2)),
          ]),
        ),
        const SizedBox(width: 12),
        Semantics(label: what, child: Switch(value: a['on'] == true, onChanged: busy == a['job'] ? null : (on) => on ? _edit(a) : _off(a))),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.appBg,
    appBar: AppBar(title: const Text('Automations')),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        for (final p in widget.staff)
          if ([for (final a in autos) if (a['role'] == p['role'] && aiRoles[p['role']]?.does[a['job']] != null && aiJobs.containsKey(a['job'])) a] case final mine when mine.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Tile(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    _Face('${p['role']}', size: 40),
                    const SizedBox(width: 12),
                    Text('${p['name']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(aiRoles[p['role']]!.title, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: C.text2))),
                  ]),
                  const SizedBox(height: 6),
                  for (final a in mine) _row(a, aiRoles[p['role']]!.does[a['job']]!),
                ]),
              ),
            ),
      ]),
    ),
  );
}

// One of them: when, who hears about it now, and the words
class AutoSheet extends StatefulWidget {
  const AutoSheet({super.key, required this.app, required this.auto, this.talk});
  final AppState app;
  final DbRow auto;
  final DbRow? talk;

  @override
  State<AutoSheet> createState() => _AutoSheetState();
}

class _AutoSheetState extends State<AutoSheet> {
  late final job = aiJobs['${widget.auto['job']}']!;
  late final families = widget.auto['kind'] == 'families', parents = widget.auto['kind'] == 'parents'; // families aren't in the app
  late final DbRow a = {...widget.auto, if (families) 'whatsapp': true};
  late final box = TextEditingController(text: parents ? '${a['body'] ?? job.body?.call(widget.app.school.name) ?? ''}' : '');
  late final words = _waOf(widget.talk, '${a['job']}');
  bool busy = false;
  String? error;
  static const _bold = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const DbRow _example = {'name': 'Aarav Sharma', 'sub': 'Class 5 A', 'rupees': 4500};

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  Future<void> _save(bool on) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await setAuto(widget.app.school.id, {...a, 'on': on, 'body': parents ? box.text.trim() : null});
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Couldn’t save that. Try again.';
      });
    }
  }

  Widget _pick(String label, String unit, String key, List list) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: _bold),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final n in list)
          Semantics(
            button: true,
            selected: a[key] == n,
            label: '$n $unit',
            excludeSemantics: true,
            child: Material(
              color: a[key] == n ? C.text : const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => a[key] = n),
                child: SizedBox(width: 46, height: 44, child: Center(child: Text('$n', style: _bold.copyWith(color: a[key] == n ? Colors.white : C.text)))),
              ),
            ),
          ),
        Text(unit, style: const TextStyle(fontSize: 14.5, color: C.text2)),
      ]),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final now = autoNow(a), on = widget.auto['on'] == true, afters = a['afters'] as List?, everys = a['everys'] as List?, also = a['whatsapp'] == true;
    return _SheetBody(
      title: job.title,
      error: error,
      foot: [
        FilledButton(onPressed: busy || (parents && box.text.trim().isEmpty) ? null : () => _save(true), child: Text(busy ? 'Saving…' : on ? 'Save' : 'Turn on')),
        if (on) TextButton(onPressed: busy ? null : () => _save(false), style: TextButton.styleFrom(foregroundColor: C.text), child: const Text('Turn off')),
      ],
      children: [
        if (afters != null) _pick(everys != null ? 'First reminder' : 'Remind them', everys != null ? 'days late' : 'days before', 'after', afters),
        if (everys != null) _pick('Then every', 'days', 'every', everys),
        Row(children: [
          const Expanded(child: Text('Time', style: _bold)),
          DropdownButton<String>(
            value: '${a['at']}',
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(16),
            menuMaxHeight: 360,
            style: _bold.copyWith(fontFamily: 'Montserrat', color: C.text),
            items: [for (final t in autoTimes('${a['early']}', '${a['late']}')) DropdownMenuItem(value: t, child: Text(autoClock(t)))],
            onChanged: (t) => setState(() => a['at'] = t),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          const Text('If sent now', style: _bold),
          const SizedBox(width: 16),
          Expanded(child: Text((now['count'] as num) > 0 ? job.line(now) : 'Nobody', textAlign: TextAlign.right, style: const TextStyle(fontSize: 14.5, height: 1.35, color: C.text2))),
        ]),
        const SizedBox(height: 14),
        if (a['wa'] != null && !families)
          SwitchListTile(value: also, onChanged: (v) => setState(() => a['whatsapp'] = v), contentPadding: EdgeInsets.zero, secondary: const WaIcon(), title: const Text('On WhatsApp too', style: _bold)),
        if (also && a['wa'] == 'waiting')
          Padding(padding: const EdgeInsets.only(bottom: 14), child: Text('${families ? 'Starts' : 'WhatsApp starts'} once Meta approves the words.', style: const TextStyle(fontSize: 14, color: C.text2)))
        else if (also && words != null)
          _Words(waWords(words!, _example)),
        if (parents) ...[
          Text(also ? 'Message in the app' : 'Message', style: _bold),
          const SizedBox(height: 8),
          TextField(controller: box, minLines: 5, maxLines: 9, maxLength: 2000, decoration: const InputDecoration(counterText: ''), style: const TextStyle(fontSize: 15, height: 1.45), onChanged: (_) => setState(() {})),
        ],
      ],
    );
  }
}
