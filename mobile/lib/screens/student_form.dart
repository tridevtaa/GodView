import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

// Adding a student or changing one's details, in short steps as on the web
// (AddModal.jsx and ProfileEdit.jsx). Owners and admins only; the database
// checks it again.

Future<Student?> openStudentForm(BuildContext context, AppState app, [Student? student]) async {
  final saved = await Navigator.of(context).push<Student>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => StudentForm(app: app, student: student),
    ),
  );
  if (saved != null) app.putStudent(saved);
  return saved;
}

// Empty, or a 10-digit Indian mobile (an optional +91 or 0 in front is fine).
bool _tenDigits(String v) => v.trim().isEmpty || v.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^(91|0)(?=\d{10}$)'), '').length == 10;

// Next admission no. in the grade's own series, e.g. KG/0881 -> KG/0882.
String _suggestAdmissionNo(List<Student> students, String grade) {
  final ends = RegExp(r'\d+$');
  final inGrade = students.where((s) => s.klass == grade && ends.hasMatch(s.admissionNo ?? '')).toList();
  if (inGrade.isEmpty) return '';
  final prefixes = <String, int>{};
  for (final s in inGrade) {
    final p = s.admissionNo!.replaceFirst(ends, '');
    prefixes[p] = (prefixes[p] ?? 0) + 1;
  }
  final prefix = (prefixes.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  final series = [
    for (final s in students)
      if ((s.admissionNo ?? '').startsWith(prefix) && RegExp(r'^\d+$').hasMatch(s.admissionNo!.substring(prefix.length))) s.admissionNo!.substring(prefix.length),
  ];
  final width = series.map((n) => n.length).reduce(max);
  final next = series.map(int.parse).reduce(max) + 1;
  return prefix + '$next'.padLeft(width, '0');
}

String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

const _docs = {
  'aadhaar': ('Aadhaar card', 'aadhaar_doc_path'),
  'birth_certificate': ('Birth certificate', 'birth_cert_path'),
  'transfer_certificate': ('Transfer certificate (SLC)', 'transfer_cert_path'),
};

class StudentForm extends StatefulWidget {
  const StudentForm({super.key, required this.app, this.student});
  final AppState app;
  final Student? student; // null: a new student

  @override
  State<StudentForm> createState() => _StudentFormState();
}

class _StudentFormState extends State<StudentForm> {
  late final AppState app = widget.app;
  late final Student? s = widget.student;
  bool get _isNew => s == null;
  // Made now so papers can be uploaded before the student is saved.
  late final String id = s?.id ?? _uuid();

  static const _textCols = [
    'name', 'admission_no', 'section', 'stream', 'roll_no', 'remarks', 'father_name', 'mother_name', 'parent_phone', 'father_phone', 'mother_phone', 'email', //
    'admission_category', 'category', 'religion', 'srn', 'aadhaar_last4',
  ];
  late final Map<String, TextEditingController> c = {for (final k in _textCols) k: TextEditingController(text: _start[k])};
  // What the form started with, to save only what changed.
  late final Map<String, String> _start = {
    for (final k in _textCols) k: _initial(k),
    'class': s?.klass ?? '',
    'gender': switch (s?.genderText) {
      'Girl' => 'F',
      'Boy' => 'M',
      _ => '',
    },
    'dob': s?.dob ?? (_isNew ? _iso(DateTime(DateTime.now().year, DateTime.now().month - 42, DateTime.now().day)) : ''),
    'admission_date': s?.admissionDate ?? (_isNew ? localDay() : ''),
    'admission_type': s?.text('admission_type') ?? 'New',
    'status': s?.status ?? 'active',
    'uses_bus': '${s?.usesBus ?? false}',
    'bus_stop_id': s?.busStopId ?? '',
  };
  late final Map<String, String> v = {..._start}; // the non-text choices

  String _initial(String k) => switch (k) {
    'section' => s?.section ?? '',
    'stream' => s?.stream ?? '',
    'roll_no' => s?.rollNo ?? '',
    _ => s?.text(k) ?? '',
  };

  late final steps = _isNew ? const ['Student', 'Class', 'Family', 'Bus'] : const ['Student', 'Class', 'Family', 'More', 'Bus'];
  int step = 0;
  final docs = <String, ({bool busy, String? path, String? error})>{};
  bool slcLater = false;
  String suggested = '';
  List<DbRow>? routes;
  String? routeId; // the route being looked at, before a stop is picked
  bool saving = false;
  String? error;

  static String _uuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  @override
  void initState() {
    super.initState();
    listRoutes(app.school.id).then((r) => mounted ? setState(() => routes = r) : null, onError: (_) => mounted ? setState(() => routes = []) : null);
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  String t(String k) => c[k]?.text.trim() ?? v[k] ?? '';
  List<Student> get _all => app.students ?? const [];

  // ---------------------------------------------------------- the rules ---

  List<String> get _grades {
    final list = app.grades.isNotEmpty ? (app.grades.values.toList()..sort((a, b) => a.sort.compareTo(b.sort))).map((g) => g.code).toList() : <String>[];
    for (final x in _all) {
      if (x.klass.isNotEmpty && !list.contains(x.klass)) list.add(x.klass);
    }
    if (v['class']!.isNotEmpty && !list.contains(v['class'])) list.add(v['class']!);
    if (app.grades.isEmpty) list.sort((a, b) => app.gradeRank(a).compareTo(app.gradeRank(b)));
    return list;
  }

  List<String> get _sections {
    final g = v['class']!;
    return {
      ...?app.grades[g]?.sections,
      for (final x in _all)
        if (x.klass == g && (x.section ?? '').isNotEmpty) x.section!,
    }.toList()..sort();
  }

  List<String> get _streams => {
    for (final x in _all)
      if (x.klass == v['class'] && (x.stream ?? '').isNotEmpty) x.stream!,
  }.toList()..sort();

  bool get _taken {
    final no = t('admission_no').toLowerCase();
    return _isNew && no.isNotEmpty && _all.any((x) => x.admissionNo?.toLowerCase() == no);
  }

  // The lowest grade is the one nobody transfers into, so no SLC for it.
  bool get _needsSlc {
    final g = v['class']!;
    if (!_isNew || g.isEmpty) return false;
    final codes = app.grades.keys.toList();
    if (codes.isEmpty) return true;
    codes.sort((a, b) => app.gradeRank(a).compareTo(app.gradeRank(b)));
    return g != codes.first;
  }

  bool get _slcOk => !_needsSlc || slcLater || docs['transfer_certificate']?.path != null;

  bool _ok(int i) => switch (steps[i]) {
    'Student' => t('name').isNotEmpty,
    'Class' => v['class']!.isNotEmpty && (!_isNew || (t('admission_no').isNotEmpty && !_taken && _slcOk)),
    'Family' => ['parent_phone', 'father_phone', 'mother_phone'].every((k) => _tenDigits(t(k))),
    _ => true,
  };

  bool get _valid => [for (var i = 0; i < steps.length; i++) _ok(i)].every((x) => x);

  Map<String, Object?> get _changes {
    final out = <String, Object?>{};
    for (final k in [..._textCols, 'class', 'gender', 'dob', 'admission_date', 'admission_type', 'status']) {
      if (k == 'admission_no' && !_isNew) continue; // stays fixed, as on the web
      if (t(k) != (_start[k] ?? '').trim()) out[k] = t(k);
    }
    final bus = v['uses_bus'] == 'true';
    if (v['uses_bus'] != _start['uses_bus'] || v['bus_stop_id'] != _start['bus_stop_id']) {
      final route = (routes ?? []).where((r) => (r['stops'] as List).any((x) => x['id'] == v['bus_stop_id'])).firstOrNull;
      final stop = route == null ? null : (route['stops'] as List).firstWhere((x) => x['id'] == v['bus_stop_id']);
      out.addAll({
        'uses_bus': bus,
        'bus_stop_id': bus && v['bus_stop_id']!.isNotEmpty ? v['bus_stop_id'] : null,
        'transport_route': bus ? (route?['name'] ?? s?.text('transport_route') ?? '') : '',
        'pickup_point': bus ? (stop?['name'] ?? s?.pickupPoint ?? '') : '',
      });
    }
    return out;
  }

  // ------------------------------------------------------------ actions ---

  void _pickGrade(String g) {
    final next = _suggestAdmissionNo(_all, g);
    setState(() {
      v['class'] = g;
      c['section']!.text = '';
      c['stream']!.text = '';
      if (_isNew && (t('admission_no').isEmpty || t('admission_no') == suggested)) c['admission_no']!.text = next;
      suggested = next;
    });
  }

  Future<void> _pickDate(String k, {DateTime? first}) async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(v[k]!) ?? now, firstDate: first ?? DateTime(now.year - 25), lastDate: now);
    if (d != null) setState(() => v[k] = _iso(d));
  }

  Future<void> _addPaper(String kind) async {
    final source = await showModalBottomSheet<ImageSource>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from photos'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;
    final x = await ImagePicker().pickImage(source: source, maxWidth: 2200, maxHeight: 2200, imageQuality: 80);
    if (x == null) return;
    setState(() => docs[kind] = (busy: true, path: docs[kind]?.path, error: null));
    try {
      final type = x.mimeType ?? (x.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      final path = await uploadStudentDocument(app.school.id, id, kind, await x.readAsBytes(), type);
      if (!mounted) return;
      setState(() {
        docs[kind] = (busy: false, path: path, error: null);
        if (kind == 'transfer_certificate') slcLater = false;
      });
    } catch (_) {
      if (mounted) setState(() => docs[kind] = (busy: false, path: docs[kind]?.path, error: 'Couldn’t upload. Try again.'));
    }
  }

  Future<void> _save() async {
    final bad = [for (var i = 0; i < steps.length; i++) i].where((i) => !_ok(i)).firstOrNull;
    if (bad != null) return setState(() => step = bad);
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final Student saved;
      if (_isNew) {
        saved = await addStudent(app.school.id, app.session!.id, id, {
          for (final k in [..._textCols, 'class', 'gender', 'dob', 'admission_date', 'admission_type']) k: t(k),
          ..._changes,
          for (final d in _docs.entries)
            if (docs[d.key]?.path != null) d.value.$2: docs[d.key]!.path,
          'transfer_cert_pending': _needsSlc && slcLater && docs['transfer_certificate']?.path == null,
        });
      } else {
        final changes = _changes;
        saved = changes.isEmpty ? s! : await updateStudent(app.school.id, app.session!.id, s!, changes);
      }
      if (mounted) Navigator.of(context).pop(saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Couldn’t save. Check your connection and that you have access, then try again.';
        });
      }
    }
  }

  // --------------------------------------------------------------- view ---

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Text(
      text,
      style: const TextStyle(color: C.text3, fontWeight: FontWeight.w500),
    ),
  );

  Widget _field(String k, String label, {String? hint, TextInputType? type, String? errorText, String? helper, bool autofocus = false, int max = 80, bool words = true}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: c[k],
      keyboardType: type,
      autofocus: autofocus,
      maxLength: max,
      textCapitalization: words ? TextCapitalization.words : TextCapitalization.none,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: label, hintText: hint, errorText: errorText, helperText: helper, counterText: ''),
    ),
  );

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );

  Widget _phone(String k, String label, {String? helper}) =>
      _field(k, label, type: TextInputType.phone, max: 16, words: false, helper: helper, hint: '10-digit mobile', errorText: _tenDigits(t(k)) ? null : 'Enter a 10-digit mobile number');

  Widget _date(String k, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(backgroundColor: C.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusField)), alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
      onPressed: () => _pickDate(k),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: C.text3, fontWeight: FontWeight.w500),
            ),
            Text(
              v[k]!.isEmpty ? 'Not set' : longDate(v[k]),
              style: const TextStyle(color: C.text, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _chips(String k, Map<String, String> options, {bool toggle = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Wrap(
      runSpacing: 8,
      children: [for (final o in options.entries) PickChip(label: o.value, on: v[k] == o.key, onTap: () => setState(() => v[k] = toggle && v[k] == o.key ? '' : o.key))],
    ),
  );

  // Picks fill the field; anything else can be typed.
  Widget _suggest(String k, List<String> options) => options.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(
            runSpacing: 8,
            children: [for (final o in options) PickChip(label: o, on: t(k) == o, onTap: () => setState(() => c[k]!.text = t(k) == o ? '' : o))],
          ),
        );

  Widget _paper(String kind) {
    final d = docs[kind];
    final done = d?.path != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle_rounded : Icons.description_outlined, color: done ? C.success : C.text3, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_docs[kind]!.$1, style: const TextStyle(fontWeight: FontWeight.w500)),
                if (kind == 'transfer_certificate' && !done && !slcLater) const Text('Needed if joining from another school', style: TextStyle(color: C.text3, fontSize: 12.5)),
                if (d?.error != null) Text(d!.error!, style: const TextStyle(color: C.danger, fontSize: 12.5)),
              ],
            ),
          ),
          if (d?.busy == true)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            TextButton(onPressed: () => _addPaper(kind), child: Text(done ? 'Change' : 'Add')),
        ],
      ),
    );
  }

  List<Widget> _student() => [
    _field('name', 'Full name', hint: 'e.g. Harman Singh', autofocus: _isNew),
    _date('dob', 'Date of birth'),
    _label('Gender'),
    _chips('gender', const {'F': 'Girl', 'M': 'Boy'}, toggle: true),
    if (!_isNew) ...[
      _label('Status'),
      _chips('status', const {'active': 'Active', 'inactive': 'Inactive', 'left': 'Left the school'}),
      const SizedBox(height: 4),
      _field('remarks', 'Remarks (optional)', max: 500, words: false),
    ],
  ];

  List<Widget> _class() {
    final grade = v['class']!;
    return [
      _label('Grade'),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Wrap(
          runSpacing: 8,
          children: [for (final g in _grades) PickChip(label: app.gradeLabel(g), on: grade == g, onTap: () => _pickGrade(g))],
        ),
      ),
      if (grade.isNotEmpty) ...[
        if (_isNew)
          _pair(_field('section', 'Section', hint: 'e.g. A', max: 30), _field('admission_no', 'Admission no.', max: 30, words: false, errorText: _taken ? 'Already used' : null))
        else
          _pair(_field('section', 'Section', hint: 'e.g. A', max: 30), _field('roll_no', 'Roll no.', max: 10, type: TextInputType.number)),
        _suggest('section', _sections),
        if (_streams.isNotEmpty || t('stream').isNotEmpty) ...[_field('stream', 'Stream', max: 30), _suggest('stream', _streams)],
        if (_isNew) ...[
          _date('admission_date', 'Admission date'),
          _label('Papers'),
          Tile(
            padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
            child: Column(
              children: [
                _paper('aadhaar'),
                _paper('birth_certificate'),
                if (_needsSlc) ...[
                  _paper('transfer_certificate'),
                  if (docs['transfer_certificate']?.path == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(34, 0, 10, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: PickChip(label: 'Collect it later', on: slcLater, onTap: () => setState(() => slcLater = !slcLater)),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    ];
  }

  List<Widget> _family() => [
    _pair(_field('father_name', 'Father’s name'), _field('mother_name', 'Mother’s name')),
    _phone('parent_phone', 'Parent phone', helper: 'Parents sign in to the app with this'),
    if (!_isNew) _phone('father_phone', 'Father’s phone'),
    _phone('mother_phone', 'Mother’s phone'),
    _field('email', 'Email (optional)', type: TextInputType.emailAddress, max: 120, words: false),
  ];

  List<Widget> _admission() => [
    _date('admission_date', 'Admission date'),
    _label('Admission type'),
    _chips('admission_type', const {'New': 'New', 'Old': 'Old'}, toggle: true),
    const SizedBox(height: 4),
    _field('admission_category', 'Admission category'),
    _pair(_field('category', 'Category'), _field('religion', 'Religion')),
    _pair(_field('srn', 'House'), _field('aadhaar_last4', 'Aadhaar, last 4', type: TextInputType.number, max: 14, words: false)),
  ];

  List<Widget> _bus() {
    final bus = v['uses_bus'] == 'true';
    final list = routes ?? const <DbRow>[];
    final current = list.where((r) => (r['stops'] as List).any((x) => x['id'] == v['bus_stop_id'])).firstOrNull;
    final route = list.where((r) => r['id'] == (routeId ?? current?['id'])).firstOrNull;
    return [
      _chips('uses_bus', const {'false': 'Doesn’t use the bus', 'true': 'School bus'}),
      if (bus) ...[
        if (routes == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
          )
        else if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text('No bus routes yet. The office adds them in Transport on the website; pick the stop later.', style: TextStyle(color: C.text3)),
          )
        else ...[
          const SizedBox(height: 6),
          _label('Route'),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              runSpacing: 8,
              children: [for (final r in list) PickChip(label: '${r['name']}', on: route?['id'] == r['id'], onTap: () => setState(() => routeId = '${r['id']}'))],
            ),
          ),
          if (route != null) ...[
            _label('Stop'),
            Wrap(
              runSpacing: 8,
              children: [for (final x in route['stops'] as List) PickChip(label: '${x['name']}', on: v['bus_stop_id'] == x['id'], onTap: () => setState(() => v['bus_stop_id'] = '${x['id']}'))],
            ),
          ],
          if (!_isNew && current == null && s!.pickupPoint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
              child: Text('Now: ${s!.pickupPoint}', style: const TextStyle(color: C.text3)),
            ),
        ],
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final last = step == steps.length - 1;
    final body = switch (steps[step]) {
      'Student' => _student(),
      'Class' => _class(),
      'Family' => _family(),
      'More' => _admission(),
      _ => _bus(),
    };
    // Saving early is fine once the needed steps are done (the bus can wait).
    final canSave = _valid && (_isNew ? step >= 2 : _changes.isNotEmpty);
    return PopScope<Student>(
      canPop: !saving && _changes.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || saving) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Discard unsaved changes?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
            ],
          ),
        );
        if (discard == true && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? (t('name').isEmpty ? 'New student' : t('name')) : 'Edit details'),
        actions: [
          if (!last) TextButton(onPressed: canSave && !saving ? _save : null, child: Text(_isNew ? 'Add now' : 'Save')),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(40),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(
              children: [
                for (var i = 0; i < steps.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: i < step || [for (var j = 0; j < i; j++) _ok(j)].every((x) => x) ? () => setState(() => step = i) : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 3,
                              decoration: BoxDecoration(color: i <= step ? C.brand : C.border, borderRadius: BorderRadius.circular(2)),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              steps[i],
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: TextStyle(fontSize: 12, color: i == step ? C.brand : C.text3, fontWeight: i == step ? FontWeight.w600 : FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        children: [
          switch (steps[step]) {
            'Class' => const FormLead('Class and papers', 'graduation-cap'),
            'Family' => const FormLead('Their family', 'house'),
            'More' => const FormLead('A little more', 'id-card'),
            'Bus' => const FormLead('Getting to school', 'school-bus'),
            _ => FormLead(_isNew ? 'Who’s joining?' : 'About the student', 'student'),
          },
          ...body,
          if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: OutlinedButton(onPressed: saving ? null : () => step == 0 ? Navigator.of(context).maybePop() : setState(() => step--), child: Text(step == 0 ? 'Cancel' : 'Back')),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: FilledButton(
                onPressed: saving || !_ok(step) || (last && !_isNew && _changes.isEmpty) ? null : () => last ? _save() : setState(() => step++),
                child: Text(saving ? 'Saving…' : (last ? (_isNew ? 'Add student' : 'Save') : 'Next')),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
