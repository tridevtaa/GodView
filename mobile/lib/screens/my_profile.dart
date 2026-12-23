import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../data/profile_api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/date_field.dart';

String _text(Object? v) => '${v ?? ''}'.trim();

// A staff member's own profile, as on the website: photo and details they
// can change themselves, and for teachers the classes they teach, which the
// owner approves (classes decide which students they see).
class MyProfileScreen extends StatefulWidget {
  const MyProfileScreen({super.key, required this.app});
  final AppState app;

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  AppState get app => widget.app;
  MyStaffProfile? me;
  bool failed = false, photoBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => failed = false);
    try {
      final got = await loadMyProfile(app.school.id, app.email, app.session?.id);
      if (mounted) setState(() => me = got);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _photo() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 640, maxHeight: 640, imageQuality: 85, requestFullMetadata: false);
    if (file == null || !mounted) return;
    setState(() => photoBusy = true);
    try {
      final url = await saveMyStaffPhoto(app.school.id, '${me!.staff!['id']}', await file.readAsBytes());
      if (mounted) setState(() => me!.staff!['photo_src'] = url);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t change the photo. Try again.')));
    }
    if (mounted) setState(() => photoBusy = false);
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _EditProfile(app: app, me: me!)));
    if (saved == true && mounted) _load();
  }

  Future<void> _classes() async {
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _EditClasses(app: app, me: me!)));
    if (sent == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = me;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My profile'),
        actions: [if (p != null) TextButton(onPressed: _edit, child: const Text('Edit')), const SizedBox(width: 8)],
      ),
      body: failed && p == null
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorNote('Couldn’t load your profile. Check your internet and try again.', onRetry: _load))
          : p == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: _body(p)),
    );
  }

  List<Widget> _body(MyStaffProfile p) {
    final s = p.staff;
    final teacher = app.role == 'teacher';
    final name = _text(p.member['full_name']).isEmpty ? app.displayName : _text(p.member['full_name']);
    final photo = s?['photo_src'] as String?;
    final joined = DateTime.tryParse(_text(s?['joining_date']));
    final last4 = _text(s?['id_last4']);
    final facts = <(IconData, String, String)>[
      (Icons.phone_outlined, 'Contact number', _text(p.member['phone'] ?? s?['phone'])),
      if (teacher) (Icons.menu_book_outlined, 'Subjects', _text(s?['subjects'])),
      (Icons.school_outlined, 'Qualification', _text(s?['qualification'])),
      (Icons.credit_card_outlined, 'Aadhaar / PAN', last4.isEmpty ? '' : '${s?['id_type'] == 'pan' ? 'PAN' : 'Aadhaar'} ending $last4'),
      (Icons.emergency_outlined, 'Emergency contact', [_text(s?['emergency_name']), _text(s?['emergency_phone'])].where((x) => x.isNotEmpty).join(' · ')),
      (Icons.event_outlined, 'Joined the school', joined == null ? '' : DateFormat('d MMM yyyy').format(joined)),
    ];
    return [
      Row(children: [
        GestureDetector(
          onTap: s == null || photoBusy ? null : _photo,
          child: Stack(children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: C.brandSoft,
              foregroundImage: photo == null ? null : NetworkImage(photo),
              child: Text(initials(name), style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 22)),
            ),
            if (s != null)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(color: C.surface, shape: BoxShape.circle, border: Border.all(color: C.border)),
                  child: photoBusy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_camera_outlined, size: 14),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Text(
              [_text(p.member['designation']).isEmpty ? roleLabel[app.role] ?? app.role : _text(p.member['designation']), _text(s?['ref_no'])].where((x) => x.isNotEmpty).join(' · '),
              style: const TextStyle(color: C.text3),
            ),
          ]),
        ),
      ]),
      if (teacher && app.session != null) ...[
        SectionLabel('Your classes · ${app.session!.name}'),
        Tile(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (p.classes.isEmpty)
              const Text('No classes yet.', style: TextStyle(color: C.text3))
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in p.classes)
                  Pill(
                    '${app.classText('${c['class']}', c['section'] as String?)}${c['is_class_teacher'] == true ? ' · class teacher' : ''}',
                    color: C.brand,
                    soft: C.brandSoft,
                  ),
              ]),
            if (p.waiting case final asked?) ...[
              const SizedBox(height: 12),
              Text(
                'Waiting for the owner: ${asked.map((c) => app.classText('${c['class']}', c['section'] as String?)).join(', ')}',
                style: const TextStyle(fontSize: 13, color: C.warning, height: 1.35),
              ),
            ],
            const SizedBox(height: 14),
            OutlinedButton(onPressed: _classes, child: Text(p.waiting != null ? 'Edit request' : p.classes.isEmpty ? 'Add classes' : 'Change classes')),
          ]),
        ),
      ],
      const SectionLabel('Your details'),
      Tile(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          for (final (i, f) in facts.indexed) ...[
            if (i > 0) const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(children: [
                Icon(f.$1, size: 20, color: C.text3),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.$3.isEmpty ? 'Not added' : f.$3, style: TextStyle(fontWeight: FontWeight.w500, color: f.$3.isEmpty ? C.text3 : C.text)),
                    Text(f.$2, style: const TextStyle(color: C.text3, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ],
        ]),
      ),
    ];
  }
}

// Their details in short steps: the basics, ID and emergency contact, and
// (teachers) what they teach.
class _EditProfile extends StatefulWidget {
  const _EditProfile({required this.app, required this.me});
  final AppState app;
  final MyStaffProfile me;

  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final DbRow m = widget.me.member, s = widget.me.staff ?? {};
  late final fields = {
    'name': TextEditingController(text: _text(m['full_name']).isEmpty ? widget.app.displayName : _text(m['full_name'])),
    'designation': TextEditingController(text: _text(m['designation'] ?? s['designation'])),
    'phone': TextEditingController(text: _text(m['phone'] ?? s['phone'])),
    for (final k in ['id_last4', 'emergency_name', 'emergency_phone', 'qualification', 'subjects']) k: TextEditingController(text: _text(s[k])),
  };
  late String idType = _text(s['id_type']) == 'pan' ? 'pan' : 'aadhaar';
  late String? joined = s['joining_date'] as String?;
  int step = 0;
  bool busy = false;
  String error = '';

  bool get record => widget.me.staff != null; // ID, emergency and teaching live on it
  int get steps => record ? 3 : 1;

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  String _of(String k) => fields[k]!.text.trim();

  Future<void> _next() async {
    final last4 = _of('id_last4').toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    final wrong = step == 0 && (_of('name').isEmpty || _of('designation').isEmpty)
        ? 'Add your name and job title.'
        : step == 1 && last4.isNotEmpty && last4.length != 4
        ? 'Enter only the last 4 characters of the ID.'
        : '';
    if (wrong.isNotEmpty) return setState(() => error = wrong);
    FocusScope.of(context).unfocus();
    if (step < steps - 1) {
      return setState(() {
        error = '';
        step++;
      });
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await saveMyProfile(widget.app.school.id, {for (final k in fields.keys) k: _of(k), 'id_last4': last4, 'id_type': idType, 'joining_date': joined ?? ''});
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save. Check your internet and try again.';
        });
      }
    }
  }

  Widget _field(String key, String label, {TextInputType? keyboard, int max = 120, TextCapitalization caps = TextCapitalization.words}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      key: ValueKey(key),
      controller: fields[key],
      keyboardType: keyboard,
      maxLength: max,
      textCapitalization: caps,
      decoration: InputDecoration(labelText: label, counterText: ''),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return PopScope(
      canPop: step == 0 && !busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy && step > 0) setState(() => step--);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (steps > 1) ...[
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: (step + 1) / steps, minHeight: 4, color: C.brand, backgroundColor: C.brandSoft)),
            const SizedBox(height: 22),
          ],
          switch (step) {
            0 => const FormLead('Your details', 'pencil'),
            1 => const FormLead('ID and emergency', 'id-card'),
            _ => FormLead(widget.app.role == 'teacher' ? 'What you teach' : 'Qualification', widget.app.role == 'teacher' ? 'teacher' : 'certificate'),
          },
          if (step == 0) ...[
            _field('name', 'Full name'),
            _field('designation', 'Job title', max: 80),
            _field('phone', 'Contact number', keyboard: TextInputType.phone, max: 20),
            if (record) DateField(label: 'Joined the school on', value: joined, first: DateTime(1950), last: DateTime(now.year + 1), onChanged: (d) => setState(() => joined = d)),
          ],
          if (step == 1) ...[
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'aadhaar', label: Text('Aadhaar')), ButtonSegment(value: 'pan', label: Text('PAN'))],
              selected: {idType},
              onSelectionChanged: (v) => setState(() => idType = v.first),
            ),
            const SizedBox(height: 14),
            _field('id_last4', 'Last 4 characters only', max: 4, caps: TextCapitalization.characters),
            _field('emergency_name', 'Emergency contact'),
            _field('emergency_phone', 'Their phone', keyboard: TextInputType.phone, max: 20),
          ],
          if (step == 2) ...[
            if (widget.app.role == 'teacher') _field('subjects', 'Subjects', max: 200),
            _field('qualification', 'Qualification', max: 200),
          ],
          if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: ErrorNote(error)),
          const SizedBox(height: 22),
          FilledButton(onPressed: busy ? null : _next, child: Text(busy ? 'Saving…' : step < steps - 1 ? 'Next' : 'Save')),
        ]),
      ),
    );
  }
}

// Every class of the school, to pick the ones they teach and the one they're
// class teacher of. Goes to the owner.
class _EditClasses extends StatefulWidget {
  const _EditClasses({required this.app, required this.me});
  final AppState app;
  final MyStaffProfile me;

  @override
  State<_EditClasses> createState() => _EditClassesState();
}

class _EditClassesState extends State<_EditClasses> {
  late final List<Grade> grades = widget.app.grades.values.toList()..sort((a, b) => widget.app.gradeRank(a.code).compareTo(widget.app.gradeRank(b.code)));
  late final Set<(String, String)> picked;
  (String, String)? inCharge;
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    final from = widget.me.waiting ?? widget.me.classes;
    // A class with one section is picked whole, as on the website.
    (String, String) of(DbRow c) => ('${c['class']}', (widget.app.grades['${c['class']}']?.sections.length ?? 0) == 1 ? '' : _text(c['section']));
    picked = {for (final c in from) of(c)};
    for (final c in from) {
      if (c['in_charge'] == true || c['is_class_teacher'] == true) inCharge = of(c);
    }
  }

  // "" is the whole class: every section. It replaces them, and they it.
  void _toggle(String klass, String section) => setState(() {
    error = '';
    final it = (klass, section);
    if (!picked.remove(it)) {
      picked.removeWhere((p) => p.$1 == klass && (section.isEmpty || p.$2.isEmpty));
      picked.add(it);
    }
    if (!picked.contains(inCharge)) inCharge = null;
  });

  Future<void> _send() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await requestMyClasses(widget.app.school.id, [for (final p in picked) {'class': p.$1, 'section': p.$2, 'in_charge': p == inCharge}]);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t send that. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final mine = picked.toList()..sort((a, b) => app.gradeRank(a.$1) != app.gradeRank(b.$1) ? app.gradeRank(a.$1).compareTo(app.gradeRank(b.$1)) : a.$2.compareTo(b.$2));
    return Scaffold(
      appBar: AppBar(title: const Text('Your classes')),
      body: grades.isEmpty
          ? const EmptyNote('This school hasn’t added any classes yet.')
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
              Tile(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  for (final (i, g) in grades.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        SizedBox(width: 84, child: Text(g.label, style: const TextStyle(fontWeight: FontWeight.w600))),
                        Expanded(
                          child: Wrap(runSpacing: 4, children: [
                            PickChip(label: g.sections.length > 1 ? 'All' : g.sections.firstOrNull ?? 'Whole class', on: picked.contains((g.code, '')), onTap: () => _toggle(g.code, '')),
                            if (g.sections.length > 1)
                              for (final s in g.sections) PickChip(label: s, on: picked.contains((g.code, s)), onTap: () => _toggle(g.code, s)),
                          ]),
                        ),
                      ]),
                    ),
                  ],
                ]),
              ),
              if (mine.isNotEmpty) ...[
                const SizedBox(height: 18),
                DropdownButtonFormField<(String, String)?>(
                  key: ValueKey((inCharge, mine.length)),
                  initialValue: inCharge,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Class teacher of'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('None')),
                    for (final p in mine) DropdownMenuItem(value: p, child: Text(app.classText(p.$1, p.$2))),
                  ],
                  onChanged: (v) => setState(() => inCharge = v),
                ),
              ],
              const SizedBox(height: 14),
              const Text('The owner approves changes, because classes decide which students you see.', style: TextStyle(fontSize: 13, color: C.text3, height: 1.4)),
              if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: ErrorNote(error)),
              const SizedBox(height: 18),
              FilledButton(onPressed: busy || picked.isEmpty ? null : _send, child: Text(busy ? 'Sending…' : 'Send to the owner')),
            ]),
    );
  }
}
