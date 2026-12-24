import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/access_api.dart';
import '../data/api.dart' show areas;
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/finish_request.dart' show documentsLeft;

// App access (owners): who can sign in, requests to join, and what each role
// or person can do. As the website's Staff > App access.

const accessRoles = ['admin', 'principal', 'accountant', 'academic_head', 'receptionist', 'teacher'];
const _roleHint = {
  'teacher': 'Their classes only',
  'admin': 'Everything except who can sign in',
  'principal': 'Sees everything, changes little',
  'accountant': 'Fees, and reads student details',
  'academic_head': 'Checks every class’s results',
  'receptionist': 'Admissions, certificates, the front desk',
};
const _areaName = {
  'fees': 'Fees',
  'admissions': 'Admissions',
  'certificates': 'Certificates',
  'transport': 'Transport',
  'staff': 'Staff',
  'students': 'Student details',
  'attendance': 'Attendance',
  'results': 'Results',
  'notices': 'Notices',
  'assistant': 'Demi',
};

// Teachers work inside their own classes: only these areas apply to them.
const _teacherAreas = ['attendance', 'results', 'students', 'notices', 'assistant'];
List<String> areasFor(String role) => role == 'teacher' ? [for (final a in areas) if (_teacherAreas.contains(a)) a] : areas;
List<(int, String)> _levels(String area) => area == 'assistant' ? const [(0, 'Off'), (2, 'On')] : const [(0, 'Off'), (1, 'View'), (2, 'Edit')];

// The role to offer, from the job they gave when asking to join.
String roleForJob(String? job) {
  bool has(String words) => RegExp(words, caseSensitive: false).hasMatch(job ?? '');
  if (has('admin')) return 'admin';
  if (has('principal')) return 'principal';
  if (has('academic|coordinator')) return 'academic_head';
  if (has('account|cashier|fee')) return 'accountant';
  if (has('recept|front desk|front office')) return 'receptionist';
  return 'teacher';
}

Future<void> openStaffAccess(BuildContext context, AppState app) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StaffAccessScreen(app: app)));

// Runs a change and says so if it didn't go through. True when it did.
Future<bool> _try(BuildContext context, Future<void> Function() change, {String failed = 'That didn’t go through. Check your connection and try again.'}) async {
  try {
    await change();
    return true;
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failed)));
    return false;
  }
}

Future<bool> _sure(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: C.danger), onPressed: () => Navigator.pop(d, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (c) => Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom), child: SingleChildScrollView(child: child)),
);

Future<String?> _pickRole(BuildContext context, String? now) => _sheet<String>(
  context,
  Builder(
    builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
      for (final r in accessRoles)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(roleLabel[r]!, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(_roleHint[r]!),
          trailing: r == now ? Icon(Icons.check_rounded, color: C.brand) : null,
          onTap: () => Navigator.pop(c, r),
        ),
    ]),
  ),
);

String _name(DbRow m) => '${m['full_name'] ?? ''}'.trim().isEmpty ? '${m['email']}' : '${m['full_name']}'.trim();
String _joined(List<Object?> parts) => parts.where((p) => '${p ?? ''}'.trim().isNotEmpty).join(' · ');

class _Face extends StatelessWidget {
  const _Face(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 20,
    backgroundColor: C.brandSoft,
    child: Text(initials(name), style: TextStyle(color: C.brand, fontWeight: FontWeight.w700, fontSize: 14)),
  );
}

class StaffAccessScreen extends StatefulWidget {
  const StaffAccessScreen({super.key, required this.app});
  final AppState app;

  @override
  State<StaffAccessScreen> createState() => _StaffAccessScreenState();
}

class _StaffAccessScreenState extends State<StaffAccessScreen> {
  AccessData? data;
  bool failed = false;
  bool roles = false; // the second tab
  String search = '';

  AppState get app => widget.app;
  String get _school => app.school.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await loadAccess(_school, app.session?.id);
      if (mounted) {
        setState(() {
          data = got;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _act(Future<void> Function() change) async {
    if (await _try(context, change)) await _load();
  }

  Future<void> _add() async {
    final added = await _sheet<bool>(context, _AddStaff(school: _school, taken: {for (final m in data?.members ?? const <DbRow>[]) '${m['email']}'}));
    if (added == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('App access'),
        actions: [if (d != null) IconButton(onPressed: _add, icon: const Icon(Icons.person_add_alt_1_rounded), tooltip: 'Add someone')],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (failed) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorNote('Couldn’t load who has access.', onRetry: _load)),
            if (d == null && !failed) const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator(strokeWidth: 2.5))),
            if (d != null) ...[
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [ButtonSegment(value: false, label: Text('People')), ButtonSegment(value: true, label: Text('Roles'))],
                selected: {roles},
                onSelectionChanged: (s) => setState(() => roles = s.first),
              ),
              if (roles) _RoleLevels(app: app, data: d) else ..._people(d),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _people(AccessData d) {
    final q = search.trim().toLowerCase();
    bool found(DbRow m) => q.isEmpty || '${m['full_name'] ?? ''} ${m['email']} ${m['designation'] ?? ''}'.toLowerCase().contains(q);
    final code = '${app.school.raw['join_code'] ?? ''}';
    final names = {for (final m in d.members) '${m['email']}': _name(m)};
    return [
      if (d.waiting > 0) const SectionLabel('Waiting for you'),
      for (final r in d.requests) _JoinRequest(key: ValueKey(r['id']), app: app, request: r, onApprove: (role, classes) => _act(() => approveAccess('${r['id']}', role, classes)), onReject: () => _reject('access_requests', r, '${r['name'] ?? r['email']}')),
      for (final r in d.classRequests)
        _ClassRequest(
          key: ValueKey(r['id']),
          app: app,
          request: r,
          current: [for (final c in d.classes) if (c['email'] == r['email']) c],
          name: names['${r['email']}'] ?? '${r['email']}',
          onApprove: (classes) => _act(() => approveClasses('${r['id']}', classes)),
          onReject: () => _reject('class_allocation_requests', r, names['${r['email']}'] ?? '${r['email']}'),
        ),
      for (final r in d.exports)
        _RequestCard(
          title: names['${r['requested_by']}'] ?? '${r['requested_by']}',
          lines: ['Wants to export ${_exportOf(r)}', if ('${r['reason'] ?? ''}'.isNotEmpty) '“${r['reason']}”'],
          approve: 'Approve once',
          onApprove: () => _act(() => decideRequest('export_requests', '${r['id']}', 'approved', app.email)),
          onReject: () => _reject('export_requests', r, names['${r['requested_by']}'] ?? '${r['requested_by']}'),
        ),
      if (code.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Tile(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
            onTap: () => _share(code),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(code, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
                  const SizedBox(height: 2),
                  const Text('Staff sign in with this join code', style: TextStyle(fontSize: 13, color: C.text3)),
                ]),
              ),
              IconButton(onPressed: () => _share(code), icon: Icon(Icons.ios_share_rounded, color: C.brand), tooltip: 'Share the join code'),
            ]),
          ),
        ),
      if (d.members.length > 8)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: TextField(
            onChanged: (v) => setState(() => search = v),
            decoration: const InputDecoration(hintText: 'Search staff', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
      for (final role in ['owner', ...accessRoles])
        if (d.members.where((m) => m['role'] == role && found(m)).toList() case final list when list.isNotEmpty) ...[
          SectionLabel('${roleLabel[role]} · ${list.length}'),
          Tile(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final m in list..sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()))) _member(d, m),
            ]),
          ),
        ],
      if (q.isNotEmpty && !d.members.any(found)) const EmptyNote('No one by that name.'),
    ];
  }

  Widget _member(AccessData d, DbRow m) {
    final custom = d.exceptions['${m['email']}']?.length ?? 0;
    final mine = d.classes.where((c) => c['email'] == m['email']);
    final what = m['role'] == 'teacher'
        ? (mine.isEmpty ? 'No classes yet' : mine.map((c) => app.classText('${c['class']}', c['section'] as String?)).join(', '))
        : '${m['designation'] ?? ''}'.trim().isEmpty
        ? '${m['email']}'
        : '${m['designation']}';
    return ListTile(
      leading: _Face(_name(m)),
      title: Text(m['email'] == app.email ? '${_name(m)} (you)' : _name(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(what, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: m['role'] == 'owner'
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (custom > 0) Pill('Custom', color: C.brand, soft: C.brandSoft),
              const Icon(Icons.chevron_right_rounded, color: C.text3),
            ]),
      onTap: m['role'] == 'owner'
          ? null
          : () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MemberAccessScreen(app: app, data: d, member: m)));
              _load();
            },
    );
  }

  static String _exportOf(DbRow r) {
    final n = (r['student_ids'] as List?)?.length;
    return '${r['selection'] ?? r['scope'] ?? 'data'}${n == null ? '' : ' (${plural(n, 'student')})'}';
  }

  Future<void> _reject(String table, DbRow r, String who) async {
    if (!await _sure(context, 'Reject this request?', 'From $who.', 'Reject')) return;
    if (mounted) await _act(() => decideRequest(table, '${r['id']}', 'rejected', app.email));
  }

  void _share(String code) => SharePlus.instance.share(
    ShareParams(text: 'Join ${app.school.name} on Godview: open the Godview app or godview.in, sign in with Google and enter $code to request access.', sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)),
  );
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.title, required this.lines, required this.onApprove, required this.onReject, this.approve = 'Approve', this.extra, this.note});
  final String title, approve;
  final List<String> lines;
  final String? note; // what to know before approving
  final Widget? extra;
  final VoidCallback? onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Tile(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Face(title),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              for (final l in lines) Padding(padding: const EdgeInsets.only(top: 3), child: Text(l, style: const TextStyle(fontSize: 13, color: C.text2, height: 1.35))),
              if (note != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(note!, style: const TextStyle(fontSize: 13, color: C.warning, height: 1.35))),
            ]),
          ),
        ]),
        ?extra,
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: onReject, child: const Text('Reject'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(onPressed: onApprove, child: Text(approve))),
        ]),
      ]),
    ),
  );
}

class _JoinRequest extends StatefulWidget {
  const _JoinRequest({super.key, required this.app, required this.request, required this.onApprove, required this.onReject});
  final AppState app;
  final DbRow request;
  final void Function(String role, List<DbRow>? classes) onApprove;
  final VoidCallback onReject;

  @override
  State<_JoinRequest> createState() => _JoinRequestState();
}

class _JoinRequestState extends State<_JoinRequest> {
  late String role = roleForJob(widget.request['designation'] as String?);
  // The classes they asked for: approved along with them, once checked here
  late final asked = [for (final c in (widget.request['requested_classes'] as List? ?? const [])) DbRow.from(c as Map)];
  late final picked = {for (var i = 0; i < asked.length; i++) i};

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    const docs = {'id_proof_path': 'ID proof', 'address_proof_path': 'Address proof', 'education_cert_path': 'Certificate'};
    // Teachers need all three before they can be approved (the database checks too).
    final sent = docs.keys.where((k) => r[k] != null).length;
    final waiting = documentsLeft(r) > 0 && (role == 'teacher' || roleForJob(r['designation'] as String?) == 'teacher');
    final teaches = role == 'teacher' && asked.isNotEmpty;
    return _RequestCard(
      title: '${r['name'] ?? ''}'.trim().isEmpty ? '${r['email']}' : '${r['name']}',
      lines: [
        '${r['email']}',
        if (_joined([r['designation'], r['phone'], if ('${r['subjects'] ?? ''}'.isNotEmpty) 'Teaches ${r['subjects']}']) case final facts when facts.isNotEmpty) facts,
        if ('${r['message'] ?? ''}'.isNotEmpty) '“${r['message']}”',
      ],
      note: waiting ? 'Waiting for their documents ($sent of 3)' : null,
      onReject: widget.onReject,
      onApprove: waiting ? null : () => widget.onApprove(role, teaches ? [for (final (i, c) in asked.indexed) if (picked.contains(i)) c] : null),
      extra: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (teaches) Padding(padding: const EdgeInsets.only(top: 12), child: _AskedClasses(app: widget.app, asked: asked, picked: picked, onChanged: () => setState(() {}))),
        if (docs.keys.any((k) => r[k] != null))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(spacing: 8, children: [
              for (final e in docs.entries)
                if (r[e.key] != null)
                  ActionChip(
                    avatar: const Icon(Icons.description_outlined, size: 17),
                    label: Text(e.value),
                    onPressed: () => _try(context, () async => launchUrl(Uri.parse(await staffDocumentUrl('${r[e.key]}')), mode: LaunchMode.externalApplication), failed: 'Couldn’t open that document.'),
                  ),
            ]),
          ),
        const SizedBox(height: 8),
        _RoleRow(
          role: role,
          onTap: () async {
            final got = await _pickRole(context, role);
            if (got != null && mounted) setState(() => role = got);
          },
        ),
      ]),
    );
  }
}

// "Role: Teacher", opening the list of roles.
class _RoleRow extends StatelessWidget {
  const _RoleRow({required this.role, required this.onTap});
  final String role;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(roleLabel[role] ?? role, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(_roleHint[role] ?? ''),
    trailing: const Icon(Icons.unfold_more_rounded, color: C.text3),
    onTap: onTap,
  );
}

// The classes a teacher asked for; the owner can untick any.
class _AskedClasses extends StatelessWidget {
  const _AskedClasses({required this.app, required this.asked, required this.picked, required this.onChanged});
  final AppState app;
  final List<DbRow> asked;
  final Set<int> picked; // places in asked
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
    for (final (i, c) in asked.indexed)
      FilterChip(
        label: Text('${app.classText('${c['class']}', c['section'] as String?)}${c['in_charge'] == true ? ' · class teacher' : ''}'),
        selected: picked.contains(i),
        onSelected: (on) {
          on ? picked.add(i) : picked.remove(i);
          onChanged();
        },
      ),
  ]);
}

class _ClassRequest extends StatefulWidget {
  const _ClassRequest({super.key, required this.app, required this.request, required this.current, required this.name, required this.onApprove, required this.onReject});
  final AppState app;
  final DbRow request;
  final List<DbRow> current; // what they teach now
  final String name;
  final void Function(List<DbRow> classes) onApprove;
  final VoidCallback onReject;

  @override
  State<_ClassRequest> createState() => _ClassRequestState();
}

class _ClassRequestState extends State<_ClassRequest> {
  late final asked = [for (final c in (widget.request['classes'] as List? ?? const [])) DbRow.from(c as Map)];
  late final picked = {for (var i = 0; i < asked.length; i++) i};

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    // What they teach now but isn't picked goes when this is approved.
    String keyOf(DbRow c) => '${c['class']}|${c['section'] ?? ''}';
    final kept = {for (final i in picked) keyOf(asked[i])};
    final dropped = [for (final c in widget.current) if (!kept.contains(keyOf(c))) widget.app.classText('${c['class']}', c['section'] as String?)];
    return _RequestCard(
      title: widget.name,
      note: dropped.isEmpty ? null : 'Removes ${dropped.join(', ')}',
      lines: ['Asks for these classes', if ('${r['subjects'] ?? ''}'.isNotEmpty) 'Teaches ${r['subjects']}', if ('${r['note'] ?? ''}'.isNotEmpty) '“${r['note']}”'],
      onReject: widget.onReject,
      onApprove: picked.isEmpty ? null : () => widget.onApprove([for (final (i, c) in asked.indexed) if (picked.contains(i)) {...c, 'in_charge': c['in_charge'] == true}]),
      extra: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _AskedClasses(app: widget.app, asked: asked, picked: picked, onChanged: () => setState(() {})),
      ),
    );
  }
}

class _AddStaff extends StatefulWidget {
  const _AddStaff({required this.school, required this.taken});
  final String school;
  final Set<String> taken;

  @override
  State<_AddStaff> createState() => _AddStaffState();
}

class _AddStaffState extends State<_AddStaff> {
  final email = TextEditingController(), name = TextEditingController(), job = TextEditingController();
  String role = 'teacher';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    email.dispose();
    name.dispose();
    job.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final to = email.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(to)) return setState(() => error = 'Enter their Google email.');
    if (widget.taken.contains(to)) return setState(() => error = 'They already have access.');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await addStaffAccess(widget.school, to, role, name.text, job.text);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t add them. Check your connection and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
    const Text('Add someone', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
    const SizedBox(height: 16),
    TextField(controller: email, autofocus: true, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: const InputDecoration(labelText: 'Google email')),
    const SizedBox(height: 12),
    TextField(controller: name, maxLength: 120, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name', counterText: '')),
    const SizedBox(height: 12),
    TextField(controller: job, maxLength: 80, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Job title', counterText: '')),
    const SizedBox(height: 8),
    _RoleRow(
      role: role,
      onTap: () async {
        final got = await _pickRole(context, role);
        if (got != null && mounted) setState(() => role = got);
      },
    ),
    if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: C.danger))),
    const SizedBox(height: 8),
    FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Adding…' : 'Give access')),
  ]);
}

// Off, View or Edit for one area. role: what the person's role gives, for
// an exception that can go back to it.
class _LevelRow extends StatelessWidget {
  const _LevelRow({required this.area, required this.level, required this.onChanged, this.custom = false, this.onReset});
  final String area;
  final int level;
  final bool custom;
  final ValueChanged<int> onChanged;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_areaName[area] ?? area, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          if (custom)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onReset,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('Use role’s setting', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: C.brand))),
            ),
        ]),
      ),
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (l, name) in _levels(area))
            Semantics(
              button: true,
              selected: level == l,
              label: '${_areaName[area]}: $name',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(l),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 54,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: level == l ? (l == 0 ? C.text3 : C.brand) : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                  child: Text(name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: level == l ? Colors.white : C.text2)),
                ),
              ),
            ),
        ]),
      ),
    ]),
  );
}

// What each role can do, for everyone with it.
class _RoleLevels extends StatefulWidget {
  const _RoleLevels({required this.app, required this.data});
  final AppState app;
  final AccessData data;

  @override
  State<_RoleLevels> createState() => _RoleLevelsState();
}

class _RoleLevelsState extends State<_RoleLevels> {
  String role = 'admin';

  Future<void> _set(String area, int level) async {
    final d = widget.data, r = role, before = d.roles[r]?[area];
    if (d.roleLevel(r, area) == level) return;
    setState(() => (d.roles[r] ??= {})[area] = level);
    if (await _try(context, () => saveRoleLevel(widget.app.school.id, r, area, level)) || !mounted) return;
    setState(() => before == null ? d.roles[r]!.remove(area) : d.roles[r]![area] = before);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const SizedBox(height: 14),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [for (final r in accessRoles) PickChip(label: roleLabel[r]!, on: r == role, onTap: () => setState(() => role = r))]),
    ),
    const SizedBox(height: 10),
    Tile(
      padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
      child: Column(children: [for (final a in areasFor(role)) _LevelRow(area: a, level: widget.data.roleLevel(role, a), onChanged: (l) => _set(a, l))]),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
      child: Text(role == 'teacher' ? 'Teachers only ever see their own classes.' : 'Open a person to set something different for them.', style: const TextStyle(fontSize: 13, color: C.text3)),
    ),
  ]);
}

// One person: their role, classes (teachers), what they can do, and removing
// their access.
class MemberAccessScreen extends StatefulWidget {
  const MemberAccessScreen({super.key, required this.app, required this.data, required this.member});
  final AppState app;
  final AccessData data;
  final DbRow member;

  @override
  State<MemberAccessScreen> createState() => _MemberAccessScreenState();
}

class _MemberAccessScreenState extends State<MemberAccessScreen> {
  late String role = '${widget.member['role']}';
  late Map<String, int> own = {...?widget.data.exceptions[email]};
  late List<DbRow> classes = [for (final c in widget.data.classes) if (c['email'] == email) c];
  bool busy = false;

  AppState get app => widget.app;
  String get email => '${widget.member['email']}';
  String get _school => app.school.id;

  Future<void> _change(Future<void> Function() change, VoidCallback done, {String? failed}) async {
    if (busy) return;
    setState(() => busy = true);
    final ok = failed == null ? await _try(context, change) : await _try(context, change, failed: failed);
    if (mounted) {
      setState(() {
        busy = false;
        if (ok) done();
      });
    }
  }

  Future<void> _role() async {
    final got = await _pickRole(context, role);
    if (got == null || got == role || !mounted) return;
    await _change(() => setStaffRole(_school, email, got), () => role = got);
  }

  Future<void> _level(String area, int? level) async {
    final before = own[area];
    if (before == level) return;
    void put(int? l) => setState(() => l == null ? own.remove(area) : own[area] = l);
    put(level);
    if (await _try(context, () => saveMemberLevel(_school, email, area, level)) || !mounted) return;
    put(before);
  }

  Future<void> _reload() async {
    final got = await loadAccess(_school, app.session?.id);
    if (mounted) setState(() => classes = [for (final c in got.classes) if (c['email'] == email) c]);
  }

  Future<void> _addClass() async {
    final taken = {for (final c in classes) '${c['class']}|${c['section'] ?? ''}'};
    final grades = app.grades.values.toList()..sort((a, b) => a.sort.compareTo(b.sort));
    // The school's sections, and any students are already in
    final options = <(String, String?)>[];
    for (final g in grades) {
      final sections = {...g.sections, for (final s in app.students ?? const <Student>[]) if (s.active && s.klass == g.code && (s.section ?? '').isNotEmpty) s.section!}.toList()..sort();
      for (final (String, String?) o in [(g.code, null), for (final s in sections) (g.code, s)]) {
        if (!taken.contains('${o.$1}|${o.$2 ?? ''}')) options.add(o);
      }
    }
    final pick = await _sheet<(String, String?)>(
      context,
      Builder(
        builder: (c) => Wrap(spacing: 8, runSpacing: 4, children: [
          for (final o in options) ActionChip(label: Text(o.$2 == null ? '${app.classText(o.$1)}, all sections' : app.classText(o.$1, o.$2)), onPressed: () => Navigator.pop(c, o)),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    await _change(() async {
      await addTeacherClass(_school, app.session!.id, email, pick.$1, pick.$2);
      await _reload();
    }, () {});
  }

  Future<void> _remove() async {
    final name = _name(widget.member);
    if (!await _sure(context, 'Remove $name’s access?', 'They won’t be able to sign in. Their staff profile stays.', 'Remove access') || !mounted) return;
    if (await _try(context, () => removeStaffAccess(_school, email)) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    return Scaffold(
      appBar: AppBar(title: Text(_name(m))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(_joined([email, m['designation'], m['phone']]), style: const TextStyle(color: C.text3, fontSize: 13)),
        ),
        Tile(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4), child: _RoleRow(role: role, onTap: busy ? () {} : _role)),
        if (role == 'teacher') ...[
          const SectionLabel('Classes'),
          Tile(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final c in classes)
                ListTile(
                  title: Text(app.classText('${c['class']}', c['section'] as String?), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: c['is_class_teacher'] == true ? const Text('Class teacher, takes attendance') : null,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: c['is_class_teacher'] == true ? 'Stop being class teacher' : 'Make class teacher',
                      icon: Icon(c['is_class_teacher'] == true ? Icons.star_rounded : Icons.star_border_rounded, color: c['is_class_teacher'] == true ? C.warning : C.text3),
                      onPressed: () => _change(
                        () => setClassTeacher('${c['id']}', c['is_class_teacher'] != true),
                        () => c['is_class_teacher'] = c['is_class_teacher'] != true,
                        failed: 'That didn’t go through. If the class already has a class teacher, remove their star first.',
                      ),
                    ),
                    IconButton(tooltip: 'Remove class', icon: const Icon(Icons.close_rounded, color: C.text3), onPressed: () => _change(() => removeTeacherClass('${c['id']}'), () => classes.remove(c))),
                  ]),
                ),
              if (app.session != null)
                ListTile(
                  leading: Icon(Icons.add_rounded, color: C.brand),
                  title: Text('Add a class', style: TextStyle(color: C.brand, fontWeight: FontWeight.w600)),
                  onTap: busy ? null : _addClass,
                ),
            ]),
          ),
        ],
        const SectionLabel('Can use'),
        Tile(
          padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
          child: Column(children: [
            for (final a in areasFor(role))
              _LevelRow(area: a, level: own[a] ?? widget.data.roleLevel(role, a), custom: own.containsKey(a), onChanged: (l) => _level(a, l == widget.data.roleLevel(role, a) ? null : l), onReset: () => _level(a, null)),
          ]),
        ),
        const SizedBox(height: 20),
        TextButton(onPressed: _remove, style: TextButton.styleFrom(foregroundColor: C.danger), child: const Text('Remove access')),
      ]),
    );
  }
}
