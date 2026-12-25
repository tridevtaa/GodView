part of 'ai_employee.dart';

String _ten(String phone) {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  return d.length > 10 ? d.substring(d.length - 10) : d;
}

String _date(Object? d) => DateFormat('d MMM yyyy', 'en_IN').format(DateTime.parse('$d'));

// Tap to phone them
class _Call extends StatelessWidget {
  const _Call(this.phone, this.name);
  final String phone, name;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => launchUrl(Uri.parse('tel:+91${_ten(phone)}')),
    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
    icon: Icon(Icons.call_outlined, size: 17, semanticLabel: 'Call $name'),
    label: Text(_ten(phone), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
  );
}

// Small round choices
class _Choice extends StatelessWidget {
  const _Choice(this.text, this.on, this.onTap);
  final String text;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    button: true,
    child: Material(
      color: on ? C.text : C.surface,
      shape: StadiumBorder(side: BorderSide(color: on ? C.text : C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          child: Text(text, style: TextStyle(fontSize: 13.5, color: on ? Colors.white : C.text2)),
        ),
      ),
    ),
  );
}

// Who to phone, what to say, and one tap for how each call went. A tap can be
// corrected until the list is closed.
class CallList extends StatefulWidget {
  const CallList({super.key, required this.app, required this.job});
  final AppState app;
  final DbRow job;

  @override
  State<CallList> createState() => _CallListState();
}

class _CallListState extends State<CallList> {
  late final words = aiJobs['${widget.job['job']}']!;
  final went = <String, String>{};
  String? error;

  Future<void> _mark(String id, String result) async {
    final before = went[id];
    if (before == result) return;
    setState(() {
      error = null;
      went[id] = result;
    });
    try {
      await callDone(widget.app.school.id, '${widget.job['job']}', id, result);
    } catch (e) {
      if (!mounted || '$e'.contains('done already')) return; // someone else called
      setState(() {
        before == null ? went.remove(id) : went[id] = before;
        error = 'Couldn’t save that. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: went.isEmpty,
    onPopInvokedWithResult: (did, _) {
      if (!did) Navigator.pop(context, true);
    },
    child: _SheetBody(
      title: words.title,
      error: error,
      foot: [FilledButton(onPressed: () => Navigator.pop(context, went.isNotEmpty), child: const Text('Done'))],
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(16)),
          child: Text('“${words.say!(widget.app.school.name)}”', style: const TextStyle(fontSize: 14.5, height: 1.45, color: C.text2)),
        ),
        for (final (i, p) in _rows(widget.job['people']).indexed) ...[
          if (i > 0) const Divider(height: 1, color: C.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: _Two('${p['name']}', [if (p['sub'] != null) '${p['sub']}', if ((p['rupees'] as num? ?? 0) > 0) rupees(p['rupees'] as num)].join(' · '))),
                const SizedBox(width: 10),
                if (p['phone'] != null) _Call('${p['phone']}', '${p['name']}') else const Text('No number', style: TextStyle(fontSize: 13, color: C.text3)),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final MapEntry(key: r, value: t) in words.results.entries) _Choice(t, went['${p['id']}'] == r, () => _mark('${p['id']}', r))]),
            ]),
          ),
        ],
      ],
    ),
  );
}

// A name, and something smaller under it
class _Two extends StatelessWidget {
  const _Two(this.first, this.second, {this.color = C.text2});
  final String first, second;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(first, style: const TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600)),
    if (second.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(second, style: TextStyle(fontSize: 13, height: 1.35, color: color))),
  ]);
}

// Names and numbers, pasted: they become enquiries.
class CanvassList extends StatefulWidget {
  const CanvassList({super.key, required this.app});
  final AppState app;

  @override
  State<CanvassList> createState() => _CanvassListState();
}

class _CanvassListState extends State<CanvassList> {
  final box = TextEditingController();
  bool busy = false;
  String? error;
  Map? done;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  static String _many(num n, String one, String more) => '${NumberFormat.decimalPattern('en_IN').format(n)} ${n == 1 ? one : more}';

  Future<void> _add(List<Map<String, String>> rows) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      done = await addCanvassList(widget.app.school.id, rows.take(2000).toList());
    } catch (_) {
      error = 'Couldn’t add the list. Try again.';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final (:rows, :bad) = canvassRows(box.text);
    final d = done;
    return _SheetBody(
      title: d == null ? 'Canvassing list' : '${_many(d['added'] as num, 'family', 'families')} added',
      error: error,
      foot: [
        if (d != null)
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done'))
        else
          FilledButton(onPressed: busy || rows.isEmpty ? null : () => _add(rows), child: Text(busy ? 'Adding…' : rows.isEmpty ? 'Add' : 'Add ${_many(math.min(rows.length, 2000), 'family', 'families')}')),
      ],
      children: [
        if (d != null) ...[
          if ((d['skipped'] as num) > 0) Text('${_many(d['skipped'] as num, 'was', 'were')} left out: already in Admissions, or studying here.', style: const TextStyle(fontSize: 14.5, height: 1.45, color: C.text2)),
        ] else ...[
          TextField(
            controller: box,
            minLines: 6,
            maxLines: 10,
            decoration: const InputDecoration(hintText: 'Sunita Rani, 98765 43210, Nursery\nRakesh Kumar, 98123 45678', hintMaxLines: 3),
            style: const TextStyle(fontSize: 15, height: 1.45),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Text(
            rows.isEmpty && bad == 0 ? 'One family on each line. For an Excel file, use godview.in.' : '${_many(rows.length, 'number', 'numbers')} found${bad > 0 ? ', ${_many(bad, 'line', 'lines')} without one' : ''}',
            style: const TextStyle(fontSize: 13.5, color: C.text2),
          ),
        ],
      ],
    );
  }
}

// One paper the school must keep valid: a new one, a new date, or gone.
class SchoolPaper extends StatefulWidget {
  const SchoolPaper({super.key, required this.app, required this.taken, this.paper});
  final AppState app;
  final List<String> taken;
  final DbRow? paper;

  @override
  State<SchoolPaper> createState() => _SchoolPaperState();
}

class _SchoolPaperState extends State<SchoolPaper> {
  static const common = ['Affiliation', 'Fire safety', 'Building safety', 'Water testing', 'Health and sanitation', 'Society registration'];
  late final box = TextEditingController(text: widget.paper == null ? null : '${widget.paper!['name']}');
  late DateTime? until = widget.paper == null ? null : DateTime.parse('${widget.paper!['until']}');
  bool busy = false;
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
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save that. Try again.';
        });
      }
    }
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: until ?? now, firstDate: DateTime(now.year - 10), lastDate: DateTime(now.year + 30));
    if (d != null && mounted) setState(() => until = d);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.paper == null ? null : '${widget.paper!['id']}', name = box.text.trim(), u = until;
    final ideas = id != null ? const <String>[] : [for (final c in common) if (!widget.taken.contains(c) && c != name) c];
    return _SheetBody(
      title: id == null ? 'Add a paper' : '${widget.paper!['name']}',
      error: error,
      foot: [
        FilledButton(onPressed: busy || name.isEmpty || u == null ? null : () => _run(() => saveSchoolPaper(widget.app.school.id, id, name, DateFormat('yyyy-MM-dd').format(u))), child: Text(busy ? 'Saving…' : 'Save')),
        if (id != null) TextButton(onPressed: busy ? null : () => _run(() => removeSchoolPaper(id)), child: const Text('Remove', style: TextStyle(color: C.danger))),
      ],
      children: [
        const SizedBox(height: 6),
        TextField(controller: box, maxLength: 60, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Paper', counterText: ''), onChanged: (_) => setState(() {})),
        if (ideas.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final c in ideas) _Choice(c, false, () => setState(() => box.text = c))])),
        const SizedBox(height: 14),
        OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.event_outlined, size: 19), label: Text(u == null ? 'Valid until' : 'Valid until ${_date(u)}')),
      ],
    );
  }
}

// Their report: a few figures, and what goes with them (positive leads for
// Sales; school papers and CBSE's circulars for the Admin head).
class _Report extends StatefulWidget {
  const _Report({required this.app, required this.role, required this.report, required this.then});
  final AppState app;
  final String role;
  final DbRow report;
  final Future<void> Function(Widget sheet) then;

  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  bool all = false;

  Widget _part(String title, List<Widget> children, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Tile(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(title, style: _title)), ?action]),
        const SizedBox(height: 8),
        ...children,
      ]),
    ),
  );

  Widget _line(Widget child, {VoidCallback? onTap}) => InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 11), child: child));

  List<Widget> _lines(List<Widget> rows) => [
    for (final (i, r) in rows.indexed) ...[if (i > 0) const Divider(height: 1, color: C.border), r],
  ];

  Widget _figure(DbRow f) {
    final n = f['n'] as num, of = f['of'] as num?, over = f['k'] == 'riders' && of != null && n > of;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(aiReportWords[f['k']]!.$1, style: const TextStyle(fontSize: 14, color: C.text2))),
          const SizedBox(width: 12),
          Text(figureText(f), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ]),
        if (of != null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(value: math.min(1, n / of), minHeight: 8, color: over ? C.danger : const Color(0xFF3D7FD6), backgroundColor: const Color(0xFFF3F4F6)),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report, today = localDay();
    final figures = [for (final f in _rows(r['figures'])) if (f['n'] != null && f['of'] != 0 && aiReportWords.containsKey(f['k'])) f];
    final leads = _rows(r['leads']), papers = _rows(r['papers']), news = _rows(r['circulars']);
    Widget paper(DbRow p) {
      final days = DateTime.parse('${p['until']}').difference(DateTime.parse(today)).inDays;
      return _line(
        _Two('${p['name']}', '${days < 0 ? 'Ended' : 'Valid until'} ${_date(p['until'])}', color: days < 0 ? C.danger : days <= 30 ? const Color(0xFFA35B00) : C.text2),
        onTap: () => widget.then(SchoolPaper(app: widget.app, taken: const [], paper: p)),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (figures.isNotEmpty || leads.isNotEmpty)
        _part(widget.role == 'sales' ? 'Admissions funnel' : 'Report', [
          for (final f in figures) _figure(f),
          if (leads.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.only(top: 16), child: Text('Positive leads', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
            ..._lines([
              for (final l in leads)
                _line(Row(children: [
                  Expanded(child: _Two('${l['name']}', [if (l['sub'] != null) '${l['sub']}', _date(l['on'])].join(' · '))),
                  if (l['phone'] != null) _Call('${l['phone']}', '${l['name']}'),
                ])),
            ]),
          ],
        ]),
      if (r['papers'] != null)
        _part(
          'School papers',
          papers.isEmpty ? [const Text('Add affiliation, fire safety and the others with their dates.', style: TextStyle(fontSize: 14.5, height: 1.4, color: C.text2))] : _lines([for (final p in papers) paper(p)]),
          action: IconButton(tooltip: 'Add a paper', visualDensity: VisualDensity.compact, onPressed: () => widget.then(SchoolPaper(app: widget.app, taken: [for (final p in papers) '${p['name']}'])), icon: const Icon(Icons.add_rounded)),
        ),
      if (news.isNotEmpty)
        _part('New from CBSE', [
          ..._lines([
            for (final c in all ? news : news.take(4)) _line(_Two('${c['title']}', _date(c['on'])), onTap: () => launchUrl(Uri.parse('${c['url']}'), mode: LaunchMode.externalApplication)),
          ]),
          if (news.length > 4 && !all) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => setState(() => all = true), child: Text('Show all ${news.length}'))),
        ]),
    ]);
  }
}
