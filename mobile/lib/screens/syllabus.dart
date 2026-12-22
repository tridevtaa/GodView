import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/home_api.dart' show setSyllabusDone;
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'homework.dart' show ClassGroup;
import 'planner.dart' show ClassChips, subjects;

// The syllabus beside homework, as on the web: one unit at a time per
// subject (unit, chapter, a few topics), one class at a time. Teachers and
// admins post for their classes; parents see their child's.

List<String> topicsOf(DbRow y) => '${y['body'] ?? ''}'.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

class SyllabusView extends StatefulWidget {
  const SyllabusView({super.key, required this.app, required this.groups, required this.on, required this.onPick});
  final AppState app;
  final List<ClassGroup> groups;
  final String? on;
  final ValueChanged<String> onPick;

  @override
  State<SyllabusView> createState() => SyllabusViewState();
}

// The one person who posted every unit of a subject, if it was one person.
String? _oneAuthor(List<DbRow> units) {
  final who = {for (final y in units) '${y['author_name'] ?? ''}'};
  return who.length == 1 && who.first.isNotEmpty ? who.first : null;
}

class SyllabusViewState extends State<SyllabusView> {
  List<DbRow>? rows;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.app.session;
    if (s == null) return;
    try {
      final got = await listSyllabus(widget.app.school.id, s.id);
      if (mounted) {
        setState(() {
          rows = got;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load the syllabus. Check your internet and try again.');
    }
  }

  Future<void> post() async {
    final added = await Navigator.of(context).push<List<DbRow>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PostSyllabus(app: widget.app, groups: widget.groups, initial: _group?.key),
      ),
    );
    if (added != null && added.isNotEmpty && mounted) setState(() => rows = [...added, ...?rows]);
  }

  ClassGroup? get _group => widget.groups.where((g) => g.key == widget.on).firstOrNull ?? widget.groups.firstOrNull;

  Future<void> _done(DbRow y) async {
    try {
      final day = await setSyllabusDone('${y['id']}', y['done_on'] == null);
      if (mounted) setState(() => rows = [for (final x in rows ?? const <DbRow>[]) x['id'] == y['id'] ? {...x, 'done_on': day} : x]);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t save that. Check you teach this class and try again.')));
    }
  }

  Future<void> _remove(DbRow y) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${y['unit'] ?? 'this unit'}?'),
        content: const Text('Parents stop seeing it too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove', style: TextStyle(color: C.danger)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await deleteSyllabusEntry('${y['id']}');
      if (mounted) setState(() => rows = rows?.where((x) => x['id'] != y['id']).toList());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t remove that unit.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app, g = _group;
    if (g == null) return const EmptyNote('You don’t have any classes this session yet. Ask the school’s owner to assign your classes.');
    final shown = (rows ?? const <DbRow>[]).where((y) => y['class'] == g.klass && (y['section'] == null || g.section.isEmpty || y['section'] == g.section)).toList()
      ..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    final bySubject = <String, List<DbRow>>{};
    for (final y in shown) {
      bySubject.putIfAbsent('${y['subject']}', () => []).add(y);
    }
    final names = bySubject.keys.toList()..sort();
    return Column(
      children: [
        if (widget.groups.length > 1) ClassChips(app: app, groups: widget.groups, on: g.key, onPick: widget.onPick),
        Expanded(
          child: rows == null
              ? (error != null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: ErrorNote(error!, onRetry: _load),
                      )
                    : const Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      if (names.isEmpty)
                        EmptyNote(
                          app.writesPlanner
                              ? 'No syllabus for ${app.classText(g.klass, g.section)} yet. Post it unit by unit; parents see it in their app.'
                              : 'No syllabus for ${app.classText(g.klass, g.section)} yet.',
                        )
                      else
                        for (final name in names)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Tile(
                              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                        ),
                                        if (_oneAuthor(bySubject[name]!) case final who?) Text(who, style: const TextStyle(color: C.text3, fontSize: 12.5)),
                                      ],
                                    ),
                                  ),
                                  for (final y in bySubject[name]!) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  Pill('${y['unit'] ?? ''}'.trim().isEmpty ? 'General' : '${y['unit']}', color: C.brand, soft: C.brandSoft),
                                                  if ('${y['chapter'] ?? ''}'.trim().isNotEmpty) Text('${y['chapter']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  for (final t in topicsOf(y))
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
                                                      child: Text(t, style: const TextStyle(fontSize: 13)),
                                                    ),
                                                ],
                                              ),
                                              if (y['author_name'] != null && _oneAuthor(bySubject[name]!) == null)
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 6),
                                                  child: Text('${y['author_name']}', style: const TextStyle(color: C.text3, fontSize: 12.5)),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (app.writesPlanner || y['done_on'] != null)
                                          IconButton(
                                            tooltip: y['done_on'] == null ? 'Mark as done' : 'Done',
                                            visualDensity: VisualDensity.compact,
                                            onPressed: app.writesPlanner ? () => _done(y) : null,
                                            icon: Icon(y['done_on'] == null ? Icons.check_circle_outline_rounded : Icons.check_circle_rounded, size: 22, color: y['done_on'] == null ? C.text3 : C.success),
                                          ),
                                        if (app.writesPlanner && ('${y['created_by']}'.toLowerCase() == app.email || app.isAdmin))
                                          IconButton(
                                            tooltip: 'Remove',
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _remove(y),
                                            icon: const Icon(Icons.close_rounded, size: 18, color: C.text3),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

// One unit at a time; the class and subject stay for the next unit. Pops the
// units added.
class _PostSyllabus extends StatefulWidget {
  const _PostSyllabus({required this.app, required this.groups, this.initial});
  final AppState app;
  final List<ClassGroup> groups;
  final String? initial;

  @override
  State<_PostSyllabus> createState() => _PostSyllabusState();
}

class _PostSyllabusState extends State<_PostSyllabus> {
  late String target = widget.initial ?? widget.groups.first.key;
  bool whole = false, busy = false;
  final unit = TextEditingController();
  final chapter = TextEditingController();
  final subject = TextEditingController();
  final topics = TextEditingController();
  final unitFocus = FocusNode();
  String? error;
  final added = <DbRow>[];

  @override
  void dispose() {
    for (final c in [unit, chapter, subject, topics]) {
      c.dispose();
    }
    unitFocus.dispose();
    super.dispose();
  }

  bool get _ok => [unit, chapter, subject, topics].every((c) => c.text.trim().isNotEmpty);

  Future<void> _save() async {
    if (!_ok) return setState(() => error = 'Fill in the unit, chapter, subject and topics.');
    final g = widget.groups.firstWhere((g) => g.key == target);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await addSyllabusEntry(
        widget.app.school.id,
        widget.app.session!.id,
        klass: g.klass,
        section: whole ? null : g.section,
        subject: subject.text,
        unit: unit.text,
        chapter: chapter.text,
        body: topics.text,
      );
      setState(() {
        added.add(saved);
        unit.clear();
        chapter.clear();
        topics.clear();
        busy = false;
      });
      unitFocus.requestFocus();
    } catch (_) {
      setState(() {
        busy = false;
        error = 'Couldn’t save the syllabus. Check you teach this class and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final g = widget.groups.firstWhere((g) => g.key == target);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) Navigator.of(context).pop(added);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Post syllabus')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
          children: [
            if (widget.groups.length > 1) ClassChips(app: app, groups: widget.groups, on: target, onPick: (k) => setState(() => target = k)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (app.isAdmin && g.section.isNotEmpty)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: whole,
                      onChanged: (v) => setState(() => whole = v ?? false),
                      title: Text('All sections of ${app.classText(g.klass)}'),
                    ),
                  if (added.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Added ${added.map((y) => '${y['unit']}').join(', ')}. Keep going, or Done.',
                        style: const TextStyle(color: C.success, fontWeight: FontWeight.w500),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: subject,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Subject', counterText: ''),
                    onChanged: (_) => setState(() {}),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [for (final o in subjects) PickChip(label: o, on: subject.text == o, onTap: () => setState(() => subject.text = o))],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: unit,
                          focusNode: unitFocus,
                          maxLength: 60,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Unit', hintText: 'Unit 1', counterText: ''),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: chapter,
                          maxLength: 100,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Chapter', hintText: 'e.g. Our Environment', counterText: ''),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: topics,
                    maxLength: 1000,
                    minLines: 3,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Topics',
                      hintText: 'Short, with commas: Crop production, Soil, Irrigation',
                      counterText: '',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(radiusField),
                        borderSide: const BorderSide(color: C.border),
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => Navigator.of(context).pop(added), child: Text(added.isEmpty ? 'Cancel' : 'Done')),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(onPressed: busy || !_ok ? null : _save, child: Text(busy ? 'Saving…' : (added.isEmpty ? 'Post syllabus' : 'Add next unit'))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
