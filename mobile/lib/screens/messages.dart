import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/student_picker.dart';
import 'student_profile.dart';

// Parent chats, as on the web: one conversation per child (parents, the
// child's teachers and the office), with leave and certificate requests as
// cards to approve or decline. The principal reads but doesn't write.

const _roles = {
  'owner': 'Office',
  'admin': 'Office',
  'principal': 'Principal',
  'accountant': 'Office',
  'academic_head': 'Academic head',
  'receptionist': 'Office',
  'teacher': 'Teacher',
  'father': 'Father',
  'mother': 'Mother',
  'guardian': 'Guardian',
};

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String _when(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  final same = d.year == now.year && d.month == now.month && d.day == now.day;
  return same ? DateFormat('h:mm a', 'en_IN').format(d) : DateFormat('d MMM', 'en_IN').format(d);
}

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List<DbRow>? threads;
  String? error;
  String filter = 'all';
  String? schoolId;
  Timer? timer;

  Future<void> _load(AppState app) async {
    try {
      final school = app.school.id;
      final rows = await staffInbox(school);
      if (!mounted || school != app.school.id) return;
      setState(() {
        threads = rows;
        error = null;
      });
      app.refreshInbox(rows);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load messages. Check your internet and try again.');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app.school.id != schoolId) {
      schoolId = app.school.id;
      threads = null;
      _load(app);
      timer?.cancel();
      // Every 30 seconds while this tab is on screen.
      timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted && TickerMode.valuesOf(context).enabled) _load(app);
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _open(AppState app, String studentId) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(app: app, studentId: studentId)));
    _load(app);
  }

  Future<void> _new(AppState app) async {
    final s = await pickStudent(context, app);
    if (s != null && mounted) _open(app, s.id);
  }

  Future<void> _bulk(AppState app) async {
    final sent = await Navigator.of(context).push<int>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => BulkMessage(app: app)));
    if (sent == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sent to ${plural(sent, 'family', 'families')}')));
    _load(app);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final byId = {for (final s in app.students ?? const <Student>[]) s.id: s};
    final all = threads ?? const <DbRow>[];
    final unread = all.where((t) => _int(t['unread']) > 0).length;
    final requests = all.where((t) => _int(t['open_requests']) > 0).length;
    final shown = all.where((t) => switch (filter) { 'unread' => _int(t['unread']) > 0, 'requests' => _int(t['open_requests']) > 0, _ => true }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        actions: [
          if (app.isAdmin) IconButton(tooltip: 'Message parents', onPressed: () => _bulk(app), icon: const Icon(Icons.campaign_outlined)),
          if (app.writesMessages)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(tooltip: 'New conversation', onPressed: () => _new(app), icon: const Icon(Icons.edit_square)),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              children: [
                PickChip(label: 'All', on: filter == 'all', onTap: () => setState(() => filter = 'all')),
                PickChip(label: unread > 0 ? 'Unread  $unread' : 'Unread', on: filter == 'unread', onTap: () => setState(() => filter = 'unread')),
                PickChip(label: requests > 0 ? 'Requests  $requests' : 'Requests', on: filter == 'requests', onTap: () => setState(() => filter = 'requests')),
              ],
            ),
          ),
        ),
      ),
      body: error != null && threads == null
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote(error!, onRetry: () => _load(app)))
          : threads == null
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
              : RefreshIndicator(
                  onRefresh: () => _load(app),
                  child: shown.isEmpty
                      ? ListView(children: [EmptyNote(filter == 'all' ? 'No conversations yet. Parents and staff write to each other here.' : 'Nothing here.')])
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 180),
                          itemCount: shown.length,
                          separatorBuilder: (_, _) => const Padding(padding: EdgeInsets.only(left: 76), child: Divider()),
                          itemBuilder: (_, i) {
                            final t = shown[i];
                            final s = byId['${t['student_id']}'];
                            final n = _int(t['unread']);
                            return InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _open(app, '${t['student_id']}'),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                child: Row(children: [
                                  s == null ? CircleAvatar(radius: 24, backgroundColor: C.brandSoft) : Photo(student: s, size: 48),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Row(children: [
                                        Expanded(
                                          child: Text(s?.name ?? 'Student',
                                              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: n > 0 ? FontWeight.w700 : FontWeight.w600, fontSize: 15.5)),
                                        ),
                                        Text(_when('${t['last_at']}'), style: TextStyle(fontSize: 12, color: n > 0 ? C.brand : C.text3, fontWeight: n > 0 ? FontWeight.w600 : FontWeight.w400)),
                                      ]),
                                      const SizedBox(height: 3),
                                      Row(children: [
                                        if (_int(t['open_requests']) > 0) ...[const Pill('Request', color: C.warning, soft: C.warningSoft), const SizedBox(width: 6)],
                                        Expanded(
                                          child: Text('${t['last_body'] ?? ''}'.replaceAll('\n', ' '),
                                              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: n > 0 ? C.text : C.text3, fontSize: 14)),
                                        ),
                                        if (n > 0)
                                          Container(
                                            margin: const EdgeInsets.only(left: 8),
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(999)),
                                            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                                          ),
                                      ]),
                                    ]),
                                  ),
                                ]),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}

// ---------------------------------------------------------- conversation ---

// Staff: one child's conversation, from the inbox or the student's profile.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.app, required this.studentId});
  final AppState app;
  final String studentId;

  @override
  Widget build(BuildContext context) {
    final s = app.students?.where((s) => s.id == studentId).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: s == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentProfile(student: s, app: app))),
          child: Row(children: [
            if (s != null) Photo(student: s, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s?.name ?? 'Student', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
                if (s != null)
                  Text([app.classText(s.klass, s.section), if (s.fatherName != null) s.fatherName!].join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: C.text3, fontWeight: FontWeight.w400)),
              ]),
            ),
          ]),
        ),
      ),
      body: ChatThread(
        studentId: studentId,
        me: app.email,
        canSend: app.writesMessages,
        canAnswer: app.writesMessages,
        emptyText: 'No messages yet. Write to the parents below.',
        onRead: () => markThreadRead(studentId).then((_) => app.refreshInbox(), onError: (_) {}),
      ),
    );
  }
}

// The conversation itself, for staff and parents: messages by day, request
// cards, and the box to write in. me: the staff email or the parent's phone
// (+91…), to tell one's own messages. tools: the parent's Leave and
// Certificate buttons, above the box. Bump refresh to load again.
class ChatThread extends StatefulWidget {
  const ChatThread({
    super.key,
    required this.studentId,
    required this.me,
    this.parent = false,
    this.canSend = true,
    this.canAnswer = false,
    this.emptyText = 'No messages yet.',
    this.onRead,
    this.tools,
    this.refresh = 0,
  });
  final String studentId;
  final String me;
  final bool parent;
  final bool canSend;
  final bool canAnswer;
  final String emptyText;
  final VoidCallback? onRead;
  final Widget? tools;
  final int refresh;

  @override
  State<ChatThread> createState() => _ChatThreadState();
}

bool matchesParentMessage(DbRow row, String query, bool requestsOnly) {
  if (requestsOnly && row['type'] != 'request') return false;
  return query.isEmpty || ['author_name', 'subject', 'body', 'kind', 'status', 'certificate_type', 'response'].any((k) => '${row[k] ?? ''}'.toLowerCase().contains(query));
}

class _ChatThreadState extends State<ChatThread> {
  final search = TextEditingController();
  bool requestsOnly = false;
  List<DbRow>? items;
  String? error;
  final box = TextEditingController();
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _load();
    // Every 15 seconds while on screen.
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && TickerMode.valuesOf(context).enabled) _load();
    });
  }

  @override
  void didUpdateWidget(ChatThread old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh || old.studentId != widget.studentId) {
      search.clear();
      requestsOnly = false;
      _load();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    box.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await loadThread(widget.studentId);
      if (!mounted) return;
      // Keep messages still being sent at the end.
      setState(() {
        items = [...rows, ...?items?.where((m) => m['pending'] == true)];
        error = null;
      });
      widget.onRead?.call();
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the conversation. Check your internet.');
    }
  }

  // Shown at once, marked as sending; replaced by the saved message.
  Future<void> _send() async {
    final body = box.text.trim();
    if (body.isEmpty) return;
    final temp = {
      'id': 'sending-${DateTime.now().microsecondsSinceEpoch}',
      'type': 'message',
      'pending': true,
      'body': body,
      'author': widget.me,
      'from_parent': widget.parent,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    setState(() {
      search.clear();
      requestsOnly = false;
      items = [...?items, temp];
      error = null;
    });
    box.clear();
    try {
      final saved = await sendMessage(widget.studentId, body);
      HapticFeedback.lightImpact();
      if (!mounted) return;
      setState(() {
        final list = items ?? [];
        items = list.any((m) => m['id'] == saved['id']) ? list.where((m) => m['id'] != temp['id']).toList() : [for (final m in list) m['id'] == temp['id'] ? saved : m];
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        items = items?.where((m) => m['id'] != temp['id']).toList();
        if (box.text.isEmpty) box.text = body;
        error = 'Couldn’t send. Try again.';
      });
    }
  }

  Future<void> _answer(DbRow r, String status) async {
    try {
      await answerRequest('${r['id']}', status, widget.me);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t update the request. Try again.');
    }
    await _load();
  }

  Future<void> _withdraw(DbRow r) async {
    try {
      await cancelRequest('${r['id']}');
    } catch (_) {
      // Already answered; the reload shows it.
    }
    await _load();
  }

  bool _mine(DbRow m) => widget.parent ? m['from_parent'] == true && '${m['author']}' == widget.me : m['from_parent'] != true && '${m['author']}'.toLowerCase() == widget.me;

  String _dayLabel(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Yesterday';
    return DateFormat(d.year == now.year ? 'EEE, d MMM' : 'EEE, d MMM yyyy', 'en_IN').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final all = items ?? const <DbRow>[];
    final list = widget.parent ? all.where((r) => matchesParentMessage(r, query, requestsOnly)).toList() : all;
    // Built oldest first (for day labels and grouping), shown from the bottom.
    final rows = <Widget>[];
    for (var i = 0; i < list.length; i++) {
      final m = list[i];
      final prev = i > 0 ? list[i - 1] : null;
      final day = _dayLabel('${m['created_at']}');
      final newDay = prev == null || _dayLabel('${prev['created_at']}') != day;
      final same = prev != null && !newDay && prev['type'] == 'message' && m['type'] == 'message' && prev['author'] == m['author'];
      if (newDay) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: Pill(day, color: C.text3, soft: C.surface2),
            ),
          ),
        );
      }
      rows.add(
        m['type'] == 'request'
            ? _RequestCard(
                r: m,
                canAnswer: widget.canAnswer,
                onAnswer: (st) => _answer(m, st),
                onWithdraw: widget.parent && m['from_parent'] != false ? () => _withdraw(m) : null,
              )
            : _Bubble(m: m, mine: _mine(m), showWho: !same),
      );
    }

    return Column(
      children: [
        if (widget.parent && (all.isNotEmpty || query.isNotEmpty || requestsOnly))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Search messages',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: search.text.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => setState(search.clear)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(label: const Text('Requests'), selected: requestsOnly, onSelected: (v) => setState(() => requestsOnly = v)),
              ],
            ),
          ),
        Expanded(
          child: items == null && error == null
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
              : list.isEmpty
              ? EmptyNote(query.isNotEmpty || requestsOnly ? 'No matching messages or requests.' : widget.emptyText)
              : ListView(reverse: true, padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), children: rows.reversed.toList()),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(error!, style: const TextStyle(color: C.danger)),
          ),
        if (widget.tools != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
            child: Align(alignment: Alignment.centerLeft, child: widget.tools),
          ),
        if (widget.canSend)
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: box,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Message', counterText: ''),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  onPressed: box.text.trim().isEmpty ? null : _send,
                  style: IconButton.styleFrom(backgroundColor: C.brand, fixedSize: const Size(50, 50)),
                  icon: const Icon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.mine, required this.showWho});
  final DbRow m;
  final bool mine;
  final bool showWho;

  @override
  Widget build(BuildContext context) {
    final parent = m['from_parent'] == true;
    final role = _roles[m['author_role']];
    final pending = m['pending'] == true;
    final at = DateTime.tryParse('${m['created_at']}')?.toLocal();
    return Padding(
      padding: EdgeInsets.only(top: showWho ? 8 : 2),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          child: Opacity(
            opacity: pending ? 0.6 : 1,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 7),
              decoration: BoxDecoration(
                color: mine ? C.brand : (parent ? C.surface : C.brandSoft),
                border: mine || !parent ? null : Border.all(color: C.border),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(mine ? 18 : 6),
                  bottomRight: Radius.circular(mine ? 6 : 18),
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (!mine && showWho)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${m['author_name'] ?? (parent ? 'Parent' : 'School')}${role == null ? '' : ' · $role'}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: parent ? C.brand : C.text2),
                    ),
                  ),
                Text('${m['body']}', style: TextStyle(color: mine ? Colors.white : C.text, fontSize: 15, height: 1.35)),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    pending ? 'Sending…' : (at == null ? '' : DateFormat('h:mm a', 'en_IN').format(at)),
                    style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : C.text3),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.r, required this.canAnswer, required this.onAnswer, this.onWithdraw});
  final DbRow r;
  final bool canAnswer;
  final ValueChanged<String> onAnswer;
  final VoidCallback? onWithdraw; // the parent who asked, while it's open

  static const _status = {
    'open': ('Waiting', C.warning, C.warningSoft),
    'approved': ('Approved', C.success, C.successSoft),
    'rejected': ('Declined', C.danger, C.dangerSoft),
    'resolved': ('Done', C.success, C.successSoft),
    'cancelled': ('Withdrawn', C.text3, C.surface2),
  };

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = _status[r['status']] ?? ('${r['status']}', C.text3, C.surface2);
    final leave = r['kind'] == 'leave';
    final title = r['kind'] == 'certificate' && r['certificate_type'] != null ? '${r['certificate_type']}' : (leave ? 'Leave' : 'Certificate');
    final subject = r['subject'] as String?;
    final from = DateTime.tryParse('${r['leave_from'] ?? ''}');
    final to = DateTime.tryParse('${r['leave_to'] ?? ''}');
    final short = DateFormat('d MMM', 'en_IN');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Tile(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(leave ? Icons.event_busy_outlined : Icons.description_outlined, size: 20, color: C.text2),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
            Pill(label, color: fg, soft: bg),
          ]),
          if (leave && from != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(to == null || to == from ? short.format(from) : '${short.format(from)} to ${short.format(to)}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          if (subject != null && !RegExp(r'^(leave|.*certificate) for ', caseSensitive: false).hasMatch(subject))
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(subject, style: const TextStyle(fontWeight: FontWeight.w500))),
          if ((r['body'] as String?)?.trim().isNotEmpty ?? false) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${r['body']}', style: const TextStyle(height: 1.4))),
          if (r['response'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('School: ${r['response']}', style: const TextStyle(color: C.text3))),
          if (onWithdraw != null && r['status'] == 'open')
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton(
                  onPressed: onWithdraw,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap, foregroundColor: C.text3),
                  child: const Text('Withdraw'),
                ),
              ),
            ),
          if (canAnswer && r['status'] == 'open') ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => onAnswer('rejected'), child: const Text('Decline'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () => onAnswer('approved'), child: const Text('Approve'))),
            ]),
          ],
        ]),
      ),
    );
  }
}

// -------------------------------------------------------- many parents ---

// Owners and admins: one message into many children's conversations, each
// family told once. Pick classes (or everyone), write, send.
class BulkMessage extends StatefulWidget {
  const BulkMessage({super.key, required this.app});
  final AppState app;

  @override
  State<BulkMessage> createState() => _BulkMessageState();
}

class _BulkMessageState extends State<BulkMessage> {
  final picked = <String>{}; // class keys; empty: everyone
  final box = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    // Inactive students' parents don't get the school's everyday messages.
    final people = (app.students ?? const <Student>[]).where((s) => s.status == 'active').toList();
    final classes = <String, (String, String?)>{};
    for (final s in people) {
      classes.putIfAbsent('${s.klass}|${s.section ?? ''}', () => (s.klass, s.section));
    }
    final keys = classes.keys.toList()
      ..sort((a, b) {
        final r = app.gradeRank(classes[a]!.$1).compareTo(app.gradeRank(classes[b]!.$1));
        return r != 0 ? r : (classes[a]!.$2 ?? '').compareTo(classes[b]!.$2 ?? '');
      });
    final to = picked.isEmpty ? people : people.where((s) => picked.contains('${s.klass}|${s.section ?? ''}')).toList();

    Future<void> send() async {
      setState(() {
        busy = true;
        error = null;
      });
      try {
        await sendBulkMessage(app.school.id, [for (final s in to) s.id], box.text.trim());
        HapticFeedback.mediumImpact();
        if (context.mounted) Navigator.of(context).pop(to.length);
      } catch (_) {
        if (mounted) {
          setState(() {
            busy = false;
            error = 'Couldn’t send. Check your internet and try again.';
          });
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Message parents')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 8), child: Text('Who', style: TextStyle(fontWeight: FontWeight.w600))),
          Wrap(runSpacing: 8, children: [
            PickChip(label: 'Everyone', on: picked.isEmpty, onTap: () => setState(picked.clear)),
            for (final k in keys)
              PickChip(
                label: app.classText(classes[k]!.$1, classes[k]!.$2),
                on: picked.contains(k),
                onTap: () => setState(() => picked.contains(k) ? picked.remove(k) : picked.add(k)),
              ),
          ]),
          const SizedBox(height: 18),
          TextField(
            controller: box,
            minLines: 5,
            maxLines: 12,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Your message',
              counterText: '',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField), borderSide: const BorderSide(color: C.border)),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: Text('It goes into each child’s conversation, and parents get a notification.', style: TextStyle(fontSize: 12.5, color: C.text3)),
          ),
          if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: busy || to.isEmpty || box.text.trim().isEmpty ? null : send,
          icon: const Icon(Icons.send_rounded, size: 18),
          label: Text(busy ? 'Sending…' : 'Send to the parents of ${plural(to.length, 'student')}'),
        ),
      ),
    );
  }
}
