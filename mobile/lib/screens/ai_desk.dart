part of 'ai_employee.dart';

// Same sources and stable selection keys as data/aiDesk.js on the web.
class _Decision {
  const _Decision(this.kind, this.row, this.title, this.tab, this.sub);
  final String kind, title, tab, sub;
  final DbRow row;
  String get key => '$kind:${row['id'] ?? row['job']}';
  String? get role => row['role'] as String?;
  IconData get icon => switch (kind) {
    'chat' => Icons.chat_bubble_outline_rounded,
    'auto' => Icons.bolt_outlined,
    'job' => switch (row['job']) {
      'fees' => Icons.currency_rupee,
      'papers' => Icons.directions_bus_outlined,
      _ => Icons.fact_check_outlined,
    },
    _ => Icons.mail_outline_rounded,
  };
}

final _deskNumber = NumberFormat.decimalPattern('en_IN');
List<_Decision> _decisions(DbRow? got, DbRow? talk, DbRow? box, List<DbRow> autos) {
  final chats = _rows(talk?['chats']), mails = _rows(box?['mails']);
  final result = [
    for (final c in chats)
      _Decision('chat', c, 'Reply to\n${c['name']}', chats.length == 1 ? '1 reply' : '${c['name']}', '${c['sub'] ?? 'WhatsApp'}'),
    for (final a in autos)
      if (a['on'] == true && a['problem'] == true && aiJobs.containsKey(a['job']))
        _Decision('auto', a, aiJobs[a['job']]!.title, aiJobs[a['job']]!.title, 'Automation failed'),
  ];
  for (final j in _rows(got?['jobs'])) {
    final words = aiJobs[j['job']], n = j['count'];
    if (words == null) continue;
    final tab = switch (j['job']) {
      'fees' => '$n reminder${n == 1 ? '' : 's'}',
      'papers' => '$n bus${n == 1 ? '' : 'es'}',
      'absent' => '$n absent',
      'enquiries' => '$n ${n == 1 ? 'enquiry' : 'enquiries'}',
      'upi' => '$n UPI',
      _ => words.title,
    };
    final fees = j['job'] == 'fees' && (j['rupees'] as num? ?? 0) > 0;
    result.add(_Decision('job', j, fees ? '₹${_deskNumber.format(j['rupees'])}\nin overdue fees' : words.title, tab, fees ? tab : words.line(j)));
  }
  for (final m in mails.where((m) => m['role'] != null)) {
    result.add(_Decision('mail', m, '${m['title']}', '${m['from'] ?? 'Email'}', '${m['from']}'));
  }
  final sort = mails.where((m) => m['role'] == null), loose = sort.where((m) => m['kind'] != 'junk').length;
  if (loose > 0 || (sort.isNotEmpty && box?['admin'] == true)) {
    result.add(
      _Decision('sort', const {}, loose > 0 ? 'Sort school email' : 'Review junk mail', 'Sort email', loose > 0 ? '$loose to sort' : 'Junk mail'),
    );
  }
  return result;
}

// Ratios are measured coverage for the school, not elapsed time.
const _measures = {
  'receptionist': ('answered', 'Replies within a day', 'messages'),
  'accountant': ('clear', 'Families paid up', 'families'),
  'transport': ('stops', 'Bus stops assigned', 'riders'),
  'academic': ('homework', 'Homework this week', 'classes'),
  'admissions': ('seats', 'Seats filled', 'seats'),
  'hr': ('records', 'Staff records complete', 'staff'),
  'office': ('documents', 'Documents complete', 'students'),
};

class _Activity {
  _Activity(DbRow p, List<DbRow>? reports, List<DbRow> autos, List<DbRow> recent) : role = '${p['role']}', name = '${p['name']}' {
    final report = reports?.where((r) => r['role'] == role).firstOrNull;
    final measure = _measures[role];
    if (measure != null) {
      final f = (report?['figures'] as List? ?? [])
          .whereType<Map>()
          .where((f) => f['k'] == measure.$1 && f['n'] != null && (f['of'] as num? ?? 0) > 0)
          .firstOrNull;
      if (f != null) {
        caption = measure.$2;
        unit = measure.$3;
        ratio = (f['n'] as num) / (f['of'] as num);
        tally = '${_deskNumber.format(f['n'])} / ${_deskNumber.format(f['of'])}';
      }
    }
    rules = autos.where((a) => a['role'] == role && a['on'] == true && aiJobs.containsKey(a['job'])).toList();
    scheduled = rules.where((a) => a['problem'] != true).firstOrNull;
    sending = recent.where((c) => c['role'] == role && c['ours'] == true && ['queued', 'sending'].contains(c['state'])).length;
  }
  final String role, name;
  late final List<DbRow> rules;
  late final DbRow? scheduled;
  late final int sending;
  double? ratio;
  String caption = '', unit = '', tally = '';
  String get title => sending > 0
      ? 'Sending on WhatsApp'
      : scheduled != null
      ? aiRoles[role]!.does[scheduled!['job']] ?? aiJobs[scheduled!['job']]!.title
      : ratio != null
      ? caption
      : aiRoles[role]!.about;
  String get sub => sending > 0
      ? '$sending pending'
      : scheduled != null
      ? autoRule(scheduled!)
      : ratio == null
      ? ''
      : aiRoles[role]!.title;
}

class _TeamButton extends StatelessWidget {
  const _TeamButton(this.people, this.open);
  final List<DbRow> people;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final faces = people.take(3);
    return OutlinedButton(
      onPressed: open,
      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 38)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 26,
            width: 26 + (faces.length - 1) * 19.0,
            child: Stack(
              children: [
                for (final (i, p) in faces.indexed)
                  Positioned(
                    left: 19.0 * i,
                    child: Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: C.surface),
                      child: _StillFace('${p['role']}', size: 23),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          const Text('Team', style: TextStyle(fontSize: 12)),
          const Icon(Icons.expand_more, size: 16),
        ],
      ),
    );
  }
}

const _deskBold = TextStyle(fontWeight: FontWeight.w600, fontSize: 13, height: 1.4);
const _deskSmall = TextStyle(fontSize: 11.5, height: 1.4, color: C.text3);
const _deskText = TextStyle(fontSize: 13.5, height: 1.45, fontWeight: FontWeight.w500);
const _green = Color(0xff009775);

class _Panorama extends StatelessWidget {
  const _Panorama(this.role, this.children);
  final String? role;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final wide = ['receptionist', 'accountant', 'transport'].contains(role);
    final pic = aiRoles[role]?.pic;
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: const Color(0xff201d18),
            child: Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: wide ? 1 : .58,
                heightFactor: 1,
                child: role == null || pic != null
                    ? Center(child: Pic(pic ?? 'email', size: 92))
                    : Image.asset(
                        'assets/employee/$role${wide ? '-desk.webp' : '.jpg'}',
                        fit: BoxFit.cover,
                        alignment: wide ? const Alignment(.42, -.25) : const Alignment(0, -.65),
                        excludeFromSemantics: true,
                      ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xad06070a), wide ? const Color(0x6706070a) : const Color(0xff201d18), Colors.transparent],
                stops: const [0, .43, .78],
              ),
            ),
          ),
        ),
        Container(
          alignment: Alignment.bottomLeft,
          constraints: const BoxConstraints(minHeight: 145),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: FractionallySizedBox(
            widthFactor: .63,
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: 'Montserrat', color: Colors.white, fontWeight: FontWeight.w500, fontSize: 11.5, height: 1.35),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
        ),
      ],
    );
  }
}

class _Desk extends StatelessWidget {
  const _Desk({
    required this.queue,
    required this.activities,
    required this.school,
    required this.picked,
    required this.expanded,
    required this.onPick,
    required this.onExpand,
    required this.onTeam,
    required this.onReview,
    required this.onSent,
    required this.onInspect,
    this.onBrief,
    this.briefSeen = true,
  });
  final List<_Decision> queue;
  final List<_Activity> activities;
  final String school;
  final String? picked;
  final bool expanded;
  final ValueChanged<String> onPick;
  final VoidCallback onExpand, onTeam;
  final ValueChanged<_Decision> onReview;
  final ValueChanged<DbRow> onSent;
  final ValueChanged<_Activity> onInspect;
  final VoidCallback? onBrief; // everyone's day as a story; null while there is none
  final bool briefSeen;

  @override
  Widget build(BuildContext context) {
    final i = math.max(0, queue.indexWhere((r) => r.key == picked));
    final item = queue.elementAtOrNull(i);
    final full = expanded || item == null;
    final person = activities.where((a) => a.role == item?.role).firstOrNull;
    void cycle(int by) => onPick(queue[(i + by) % queue.length].key);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 630),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!full) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final d in queue) Padding(padding: const EdgeInsets.only(right: 6), child: _DecisionTab(d, d == item, () => onPick(d.key))),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onHorizontalDragEnd: queue.length <= 1
                    ? null
                    : (e) {
                        if (e.velocity.pixelsPerSecond.dx.abs() > 100) cycle(e.velocity.pixelsPerSecond.dx < 0 ? 1 : -1);
                      },
                child: Material(
                  key: ValueKey(item.key),
                  borderRadius: BorderRadius.circular(22),
                  color: C.surface,
                  clipBehavior: Clip.antiAlias,
                  shadowColor: const Color(0x2315151a),
                  elevation: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Panorama(person?.role, [
                        Text(person == null ? 'School inbox' : '${person.name}  ·  ${aiRoles[person.role]!.title}'),
                        const SizedBox(height: 8),
                        Text(
                          item.title,
                          style: const TextStyle(fontSize: 24, height: 1.08, letterSpacing: -.65, fontWeight: FontWeight.w700),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 7),
                        Text(item.sub),
                      ]),
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: _DecisionBody(
                          key: ValueKey((item.key, item.row['at'])),
                          item: item,
                          school: school,
                          person: person,
                          onReview: () => onReview(item),
                          onSent: onSent,
                          skip: queue.length > 1 ? () => cycle(1) : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else
              Tile(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    Icon(item == null ? Icons.check_circle_outline : Icons.fact_check_outlined, color: item == null ? _green : C.brand),
                    const SizedBox(width: 9),
                    Expanded(child: Text(item == null ? 'All caught up' : '${queue.length} to review', style: _deskBold)),
                    if (item != null)
                      FilledButton(onPressed: onExpand, child: const Text('Review'))
                    else
                      TextButton(onPressed: onTeam, child: const Text('My team')),
                  ],
                ),
              ),
            if (activities.isNotEmpty) ...[
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: full ? null : onExpand,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          full ? 'Team activity' : 'Team activity ↗',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -.35),
                        ),
                      ),
                    ),
                  ),
                  if (onBrief != null) _BriefButton(seen: briefSeen, onPlay: onBrief!),
                ],
              ),
              for (final a in activities) _ActivityTile(a, full, () => onInspect(a)),
            ],
          ],
        ),
      ),
    );
  }
}

class _DecisionTab extends StatefulWidget {
  const _DecisionTab(this.item, this.selected, this.onTap);
  final _Decision item;
  final bool selected;
  final VoidCallback onTap;
  @override
  State<_DecisionTab> createState() => _DecisionTabState();
}

class _DecisionTabState extends State<_DecisionTab> {
  @override
  void didUpdateWidget(_DecisionTab old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.of(context).position.ensureVisible(context.findRenderObject()!, alignment: .5);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    selected: widget.selected,
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        backgroundColor: widget.selected ? C.action : C.surface,
        foregroundColor: widget.selected ? Colors.white : C.text,
        side: BorderSide(color: widget.selected ? C.action : C.border),
      ),
      onPressed: widget.onTap,
      icon: Icon(widget.item.icon, size: 15),
      label: Text(widget.item.tab, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}

class _DecisionBody extends StatefulWidget {
  const _DecisionBody({
    super.key,
    required this.item,
    required this.school,
    required this.person,
    required this.onReview,
    required this.onSent,
    this.skip,
  });
  final _Decision item;
  final String school;
  final _Activity? person;
  final VoidCallback onReview;
  final ValueChanged<DbRow> onSent;
  final VoidCallback? skip;
  @override
  State<_DecisionBody> createState() => _DecisionBodyState();
}

class _DecisionBodyState extends State<_DecisionBody> {
  final text = TextEditingController();
  DbRow? thread;
  bool editing = false, busy = false;
  String? error;
  DbRow get row => widget.item.row;
  @override
  void initState() {
    super.initState();
    if (widget.item.kind == 'chat') unawaited(_read());
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final r = await readChat('${row['id']}');
      if (!mounted) return;
      text.text = '${r['draft'] ?? ''}';
      setState(() => thread = r);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the reply. Open the chat to retry.');
    }
  }

  Future<void> _send() async {
    if (busy || text.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await replyChat('${row['id']}', '${thread!['last']}', text.text.trim());
      if (mounted) widget.onSent(row);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = '$e'.contains('something new')
              ? 'A new message arrived. Check the chat before replying.'
              : 'Couldn’t send this reply. Check the chat before retrying.';
        });
      }
    }
  }

  Widget _draft(String title, String message, {bool editable = false}) => Container(
    margin: const EdgeInsets.only(top: 11),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(15)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: _deskBold)),
            if (editable)
              InkWell(
                onTap: busy ? null : () => setState(() => editing = !editing),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 5),
                  child: Row(
                    children: [
                      Icon(editing ? Icons.check : Icons.edit_outlined, size: 15),
                      const SizedBox(width: 5),
                      Text(editing ? 'Done' : 'Edit', style: _deskBold),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (editable && (editing || text.text.isEmpty))
          TextField(
            controller: text,
            enabled: !busy,
            minLines: 2,
            maxLines: 7,
            maxLength: 2000,
            onChanged: (_) => setState(() => editing = true),
            decoration: const InputDecoration(hintText: 'Write a reply', counterText: ''),
            style: _deskText,
          )
        else
          Text(message, style: _deskText),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final item = widget.item, chat = item.kind == 'chat', job = item.kind == 'job' ? aiJobs[row['job']] : null;
    final message = _rows(thread?['messages']).lastOrNull;
    final canSend =
        chat &&
        error == null &&
        thread?['waiting'] == true &&
        thread?['last'] != null &&
        message != null &&
        message['out'] != true &&
        message['file'] == null &&
        '${message['body'] ?? ''}'.isNotEmpty &&
        thread?['offer'] == null &&
        row['failed'] != true &&
        thread?['role'] == item.role &&
        (DateTime.tryParse('${thread?['until']}')?.isAfter(DateTime.now()) ?? false);
    final preview = row['kind'] == 'parents' ? job?.body?.call(widget.school) : null;
    final label = switch (item.kind) {
      'chat' => canSend ? 'Approve & send' : 'Open chat',
      'auto' => 'Check automation',
      'mail' => 'Read email',
      'sort' => 'Review email',
      _ => switch (row['kind']) {
        'upi' => 'Check payments',
        'calls' => 'Open call list',
        'cover' => 'Find cover',
        'parents' => 'Review & send',
        'visitors' => 'Review sign-outs',
        _ => 'Review list',
      },
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chat) ...[
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: widget.onReview,
                  child: const Row(
                    children: [
                      WaIcon(size: 18),
                      SizedBox(width: 6),
                      Text('WhatsApp', style: _deskBold),
                    ],
                  ),
                ),
              ),
              if (DateTime.tryParse('${row['at']}') != null) Text('${_dayOf(row['at'])} · ${_clock(row['at'])}', style: _deskSmall),
            ],
          ),
          const SizedBox(height: 5),
          Text(canSend ? '${message['body']}' : '${row['says'] ?? ''}', style: _deskText),
          if (canSend) _draft(thread?['draft'] != null ? '${widget.person?.name ?? 'School'}’s reply' : 'Your reply', text.text, editable: true),
          if (error != null) Text(error!, style: const TextStyle(color: C.danger)),
        ] else if (job != null) ...[
          Row(
            children: [
              Expanded(child: Text(item.title == job.title ? '${row['count']} to review' : job.title, style: _deskBold)),
              if ((row['count'] as num? ?? 0) > 2)
                InkWell(
                  onTap: widget.onReview,
                  child: const Text('View all ›', style: _deskBold),
                ),
            ],
          ),
          for (final p in _rows(row['people']).take(preview != null ? 2 : 4))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(child: Text([p['name'], p['sub']].whereType<String>().join(' · '), style: _deskText)),
                  if ((p['rupees'] as num? ?? 0) > 0) Text('₹${_deskNumber.format(p['rupees'])}', style: _deskBold),
                ],
              ),
            ),
          if (preview != null) _draft('Message in the app', preview),
        ] else if (item.kind == 'auto')
          _draft('Last run failed', autoRule(row))
        else
          _draft('School email', item.kind == 'sort' ? 'Choose the right person for each message.' : '${row['todo'] ?? row['title']}'),
        const SizedBox(height: 12),
        Row(
          children: [
            if (widget.skip != null) ...[OutlinedButton(onPressed: busy ? null : widget.skip, child: const Text('Skip')), const SizedBox(width: 10)],
            Expanded(
              child: FilledButton.icon(
                onPressed: busy || (canSend && text.text.trim().isEmpty)
                    ? null
                    : canSend
                    ? _send
                    : widget.onReview,
                iconAlignment: IconAlignment.end,
                icon: Icon(canSend ? Icons.send_outlined : Icons.arrow_forward_rounded, size: 17),
                label: Text(busy ? 'Sending…' : label, style: _deskBold),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// A dot until it has been played today
class _BriefButton extends StatelessWidget {
  const _BriefButton({required this.seen, required this.onPlay});
  final bool seen;
  final VoidCallback onPlay;
  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: !seen,
    smallSize: 9,
    backgroundColor: const Color(0xff3d7fd6),
    alignment: const Alignment(.84, -.84),
    child: OutlinedButton.icon(
      onPressed: onPlay,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.only(left: 10, right: 14),
        backgroundColor: C.surface,
        foregroundColor: C.text,
      ),
      icon: const Icon(Icons.play_arrow_rounded, size: 19),
      label: const Text('Today’s brief', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}

class _StatePill extends StatelessWidget {
  const _StatePill(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: const Color(0xffe7f8ef), borderRadius: BorderRadius.circular(50)),
    child: Text(
      text,
      style: const TextStyle(color: Color(0xff05765a), fontSize: 11, fontWeight: FontWeight.w600),
    ),
  );
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile(this.row, this.full, this.open);
  final _Activity row;
  final bool full;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final showMetric = row.ratio != null && row.title == row.caption;
    if (full) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: GestureDetector(
            onTap: open,
            child: Semantics(
              button: true,
              child: _Panorama(row.role, [
                _StatePill(aiRoles[row.role]!.title),
                const SizedBox(height: 15),
                Text(row.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                Text(row.title, style: const TextStyle(fontSize: 13)),
                if (row.sub.isNotEmpty && !showMetric) Text(row.sub),
                if (showMetric) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: row.ratio, color: Colors.white, backgroundColor: Colors.white30, minHeight: 3),
                  const SizedBox(height: 5),
                  Text('${row.tally} ${row.unit}  ·  ${(row.ratio! * 100).round()}%'),
                ],
              ]),
            ),
          ),
        ),
      );
    }
    return InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 39,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (showMetric)
                    Positioned.fill(
                      child: CircularProgressIndicator(value: row.ratio, strokeWidth: 2, color: _green, backgroundColor: C.border),
                    ),
                  _StillFace(row.role, size: showMetric ? 33 : 38),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.title, style: _deskBold),
                  Text(row.sub.isEmpty ? row.name : '${row.name} · ${row.sub}', style: _deskSmall),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (showMetric)
              Text(row.tally, style: _deskSmall)
            else if (row.scheduled != null && row.sending == 0)
              const Icon(Icons.bolt_outlined, size: 18, color: C.text3),
            const SizedBox(width: 7),
            const Icon(Icons.chevron_right, size: 17, color: C.text3),
          ],
        ),
      ),
    );
  }
}

class _ActivitySheet extends StatelessWidget {
  const _ActivitySheet(this.row);
  final _Activity row;
  @override
  Widget build(BuildContext context) => _SheetBody(
    title: '${row.name} · ${aiRoles[row.role]!.title}',
    foot: [FilledButton(onPressed: () => Navigator.pop(context, 'profile'), child: const Text('View work & history'))],
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: _Panorama(row.role, const [SizedBox(height: 120)]),
      ),
      const SizedBox(height: 16),
      if (row.sending > 0) Text('${row.sending} pending on WhatsApp', style: _hint),
      if (row.ratio != null) ...[
        Row(
          children: [
            Expanded(child: Text(row.caption, style: _deskBold)),
            Text(row.tally),
          ],
        ),
        const SizedBox(height: 9),
        LinearProgressIndicator(value: row.ratio, color: _green, backgroundColor: C.border),
      ] else if (row.rules.isEmpty)
        Text(aiRoles[row.role]!.about, style: _hint),
      for (final a in row.rules)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.bolt_outlined),
          trailing: const Icon(Icons.chevron_right),
          title: Text(aiJobs[a['job']]!.title),
          subtitle: Text(
            [
              a['problem'] == true ? 'Last run failed' : autoRule(a),
              if (a['ran_at'] != null) 'Last sent · ${_dayOf(a['ran_at'])} · ${_clock(a['ran_at'])} · ${a['ran_count']}',
            ].join('\n'),
          ),
          onTap: () => Navigator.pop(context, a['job']),
        ),
    ],
  );
}
