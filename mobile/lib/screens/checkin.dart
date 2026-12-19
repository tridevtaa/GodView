import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

// Staff check-in by location, as on the web: staff check in on arrival and
// out when leaving, only within the school's radius. The database measures
// the distance and keeps the time; the phone only says where it is.

String clock(String? iso) => iso == null ? '' : DateFormat('h:mm a', 'en_IN').format(DateTime.parse(iso).toLocal());

String hoursBetween(String from, String to) {
  final m = DateTime.parse(to).difference(DateTime.parse(from)).inMinutes.clamp(0, 100000);
  return m < 60 ? '${m}m' : '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
}

// Checked in after the school's "late after" time (school time, India).
bool isLate(String? inAt, String? lateAfter) {
  if (inAt == null || lateAfter == null || lateAfter.isEmpty) return false;
  final ist = DateTime.parse(inAt).toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateFormat('HH:mm:ss').format(ist).compareTo(lateAfter.length == 5 ? '$lateAfter:00' : lateAfter) > 0;
}

class CheckFailed implements Exception {
  const CheckFailed(this.text, {this.settings = false});
  final String text;
  final bool settings; // offer to open the phone's settings
}

// The phone's best fix within a few seconds: GPS sharpens over the first
// readings, so keep listening until it's within 25 m or time is up.
Future<Position> locate() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const CheckFailed('Turn on location on your phone, then try again.', settings: true);
  }
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
    throw const CheckFailed('Allow location for Godview in your phone’s settings, then try again.', settings: true);
  }
  Position? best;
  final done = Completer<void>();
  final sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.best)).listen(
    (p) {
      if (best == null || p.accuracy < best!.accuracy) best = p;
      if (p.accuracy <= 25 && !done.isCompleted) done.complete();
    },
    onError: (_) {
      if (!done.isCompleted) done.complete();
    },
  );
  await done.future.timeout(const Duration(seconds: 12), onTimeout: () {});
  await sub.cancel();
  if (best == null) throw const CheckFailed('Couldn’t find your location. Turn on location and try again near a window.');
  return best!;
}

String explain(Object e, int? radius) {
  if (e is CheckFailed) return e.text;
  if (e is PostgrestException) {
    final d = '${e.details ?? ''}';
    switch (e.message) {
      case 'too-far':
        return 'You’re about ${count(int.tryParse(d) ?? 0)} m from school. Check in once you’re within ${radius ?? 100} m.';
      case 'rough':
        return 'Your location isn’t precise enough${d.isEmpty ? '' : ' (±$d m)'}. Move near a window or outside and try again.';
      case 'off':
        return 'Check-in has been turned off.';
      case 'already-in':
        return 'You’ve already checked in today.';
      case 'not-in':
        return 'Check in first.';
    }
  }
  return 'Couldn’t reach Godview. Check your connection and try again.';
}

// ------------------------------------------------------------- the card ---

// Home, for staff (not owners). Shows nothing until the owner turns it on.
class CheckInCard extends StatefulWidget {
  const CheckInCard({super.key, required this.schoolId});
  final String schoolId;

  @override
  State<CheckInCard> createState() => _CheckInCardState();
}

class _CheckInCardState extends State<CheckInCard> {
  DbRow? state;
  String busy = '';
  String? error;
  bool offerSettings = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await checkinToday(widget.schoolId);
      if (mounted) setState(() => state = s);
    } catch (_) {
      // No card if it can't load: check-in is an extra, not a blocker.
    }
  }

  Future<void> _check(String action) async {
    setState(() {
      busy = 'Finding you…';
      error = null;
      offerSettings = false;
    });
    try {
      final at = await locate();
      if (!mounted) return;
      setState(() => busy = action == 'in' ? 'Checking in…' : 'Checking out…');
      final r = await staffCheck(widget.schoolId, action, at.latitude, at.longitude, at.accuracy);
      if (mounted) setState(() => state = {...state!, 'in_at': r['in_at'], 'out_at': r['out_at']});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = explain(e, (state?['radius'] as num?)?.toInt());
        offerSettings = e is CheckFailed && e.settings;
      });
      // Checked in on another device: show it.
      if (e is PostgrestException && e.message == 'already-in') _load();
    }
    if (mounted) setState(() => busy = '');
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s == null || s['enabled'] != true) return const SizedBox.shrink();
    final inAt = s['in_at'] as String?, outAt = s['out_at'] as String?;
    final late = isLate(inAt, s['late_after'] as String?);
    final title = inAt == null ? 'Not checked in' : (outAt != null ? '${clock(inAt)} to ${clock(outAt)}' : 'In at ${clock(inAt)}');
    final sub = inAt == null ? 'Within ${s['radius']} m of school' : (outAt != null ? '${hoursBetween(inAt, outAt)} at school' : (late ? 'Late today' : 'Tap when you leave'));
    final color = inAt == null ? C.brand : C.success;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tile(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: inAt == null ? C.brandSoft : C.successSoft, shape: BoxShape.circle),
                  child: Icon(outAt != null ? Icons.check_rounded : Icons.location_on_outlined, color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: TextStyle(color: late && outAt == null ? C.warning : C.text3, fontSize: 13, fontWeight: late && outAt == null ? FontWeight.w600 : null),
                      ),
                    ],
                  ),
                ),
                if (outAt == null) ...[
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
                    onPressed: busy.isEmpty ? () => _check(inAt == null ? 'in' : 'out') : null,
                    child: Text(busy.isEmpty ? (inAt == null ? 'Check in' : 'Check out') : busy),
                  ),
                ],
              ],
            ),
            // Left the wrong time by mistake: check out again later.
            if (outAt != null)
              Padding(
                padding: const EdgeInsets.only(left: 52),
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  onPressed: busy.isEmpty ? () => _check('out') : null,
                  child: Text(busy.isEmpty ? 'Check out again' : busy),
                ),
              ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: C.danger, fontSize: 13, height: 1.35)),
              if (offerSettings)
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  onPressed: () => error!.startsWith('Turn on') ? Geolocator.openLocationSettings() : Geolocator.openAppSettings(),
                  child: const Text('Open settings'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------- staff attendance ---

const _roleNames = {'admin': 'Admin', 'principal': 'Principal', 'accountant': 'Accountant', 'academic_head': 'Academic head', 'teacher': 'Teacher'};

class _Person {
  _Person(this.email, this.name, this.designation);
  final String email, name, designation;
  final days = <DbRow>[];
}

List<_Person> _people(List<DbRow> rows) {
  final map = <String, _Person>{};
  for (final r in rows) {
    final p = map.putIfAbsent('${r['email']}', () => _Person('${r['email']}', '${r['name'] ?? r['email']}', '${r['designation'] ?? _roleNames[r['role']] ?? ''}'));
    if (r['day'] != null) p.days.add(r);
  }
  return map.values.toList();
}

// Home, for whoever can see Staff: how many are in today.
class StaffTodayTile extends StatefulWidget {
  const StaffTodayTile({super.key, required this.app});
  final AppState app;

  @override
  State<StaffTodayTile> createState() => _StaffTodayTileState();
}

class _StaffTodayTileState extends State<StaffTodayTile> {
  List<_Person>? people;
  DbRow? settings;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.app.school.id, today = localDay();
    try {
      final got = await Future.wait([checkinSettings(id), checkinRegister(id, today, today)]);
      if (mounted) {
        setState(() {
          settings = got[0] as DbRow;
          people = _people(got[1] as List<DbRow>);
        });
      }
    } catch (_) {
      if (mounted) setState(() => people = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = settings?['checkin_enabled'] == true && settings?['lat'] != null;
    final list = people;
    final inToday = list?.where((p) => p.days.isNotEmpty).length ?? 0;
    final late = list?.where((p) => p.days.isNotEmpty && isLate(p.days.first['in_at'] as String?, settings?['checkin_late_after'] as String?)).length ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Tile(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AppScope(state: widget.app, child: const StaffAttendanceScreen()),
            ),
          );
          _load();
        },
        child: Row(
          children: [
            const IconChip(Icons.badge_outlined, color: C.success, soft: C.successSoft),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Staff today',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2),
                  ),
                  const SizedBox(height: 6),
                  if (list == null)
                    const Text('…', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))
                  else if (!on)
                    const Text(
                      'Check-in is off',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.text3),
                    )
                  else
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$inToday',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text: ' of ${list.length} checked in',
                            style: const TextStyle(color: C.text2),
                          ),
                          if (late > 0)
                            TextSpan(
                              text: ' · $late late',
                              style: const TextStyle(color: C.warning, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: C.text3),
          ],
        ),
      ),
    );
  }
}

class StaffAttendanceScreen extends StatefulWidget {
  const StaffAttendanceScreen({super.key});

  @override
  State<StaffAttendanceScreen> createState() => _StaffAttendanceScreenState();
}

class _StaffAttendanceScreenState extends State<StaffAttendanceScreen> {
  String view = 'today';
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<DbRow>? rows;
  DbRow? settings;
  String? error;
  String? open;

  late String _schoolId;
  String? _shown; // the school loaded, to reload if it changes

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = AppScope.of(context).school.id;
    if (id != _shown) {
      _shown = _schoolId = id;
      _settings();
      _load();
    }
  }

  Future<void> _settings() async {
    try {
      final s = await checkinSettings(_schoolId);
      if (mounted) setState(() => settings = s);
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() {
      rows = null;
      error = null;
    });
    final today = localDay();
    final from = view == 'today' ? today : localDay(month);
    final to = view == 'today' ? today : localDay(DateTime(month.year, month.month + 1, 0));
    try {
      final got = await checkinRegister(_schoolId, from, to);
      if (mounted) setState(() => rows = got);
    } catch (_) {
      if (mounted) {
        setState(() {
          rows = const [];
          error = 'Couldn’t load staff attendance. Check your connection.';
        });
      }
    }
  }

  Future<void> _openSettings(AppState app) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _Settings(schoolId: app.school.id, settings: settings!, canLocate: app.isAdmin),
      ),
    );
    if (saved == true) _settings();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final canEdit = app.level('staff') >= 2;
    final s = settings;
    final on = s?['checkin_enabled'] == true && s?['lat'] != null;
    final lateAfter = s?['checkin_late_after'] as String?;
    final people = _people(rows ?? const []);
    final thisMonth = DateTime(DateTime.now().year, DateTime.now().month);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff attendance'),
        actions: [
          if (canEdit && s != null) IconButton(tooltip: 'Settings', onPressed: () => _openSettings(app), icon: const Icon(Icons.tune_rounded)),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 8, 8),
            child: Row(
              children: [
                for (final (k, l) in const [('today', 'Today'), ('month', 'Month')])
                  PickChip(
                    label: l,
                    on: view == k,
                    onTap: () {
                      if (view == k) return;
                      setState(() => view = k);
                      _load();
                    },
                  ),
                const Spacer(),
                if (view == 'month') ...[
                  IconButton(
                    tooltip: 'Previous month',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() => month = DateTime(month.year, month.month - 1));
                      _load();
                    },
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text(DateFormat('MMM yyyy', 'en_IN').format(month), style: const TextStyle(fontWeight: FontWeight.w600)),
                  IconButton(
                    tooltip: 'Next month',
                    visualDensity: VisualDensity.compact,
                    onPressed: month.isBefore(thisMonth)
                        ? () {
                            setState(() => month = DateTime(month.year, month.month + 1));
                            _load();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            if (s != null && !on)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                  decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(radiusField)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(s['lat'] == null ? 'Pin the school’s location to start check-in.' : 'Check-in is off, so staff don’t see the button yet.', style: const TextStyle(color: C.text2)),
                      ),
                      if (canEdit) TextButton(onPressed: () => _openSettings(app), child: const Text('Set it up')),
                    ],
                  ),
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ErrorNote(error!, onRetry: _load),
              ),
            if (rows == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
              )
            else if (people.isEmpty && error == null)
              const EmptyNote('No staff sign in to Godview yet. Add them in App access on the website.')
            else if (view == 'today')
              ..._today(people, lateAfter)
            else
              for (final p in people) Padding(padding: const EdgeInsets.only(bottom: 10), child: _monthRow(p, lateAfter)),
          ],
        ),
      ),
    );
  }

  List<Widget> _today(List<_Person> people, String? lateAfter) {
    final sorted = [...people]
      ..sort((a, b) {
        final x = '${a.days.firstOrNull?['in_at'] ?? '~'}'.compareTo('${b.days.firstOrNull?['in_at'] ?? '~'}');
        return x != 0 ? x : a.name.compareTo(b.name);
      });
    final inCount = people.where((p) => p.days.isNotEmpty).length;
    final lateCount = people.where((p) => isLate(p.days.firstOrNull?['in_at'] as String?, lateAfter)).length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$inCount',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: ' of ${people.length} checked in'),
              if (lateCount > 0)
                TextSpan(
                  text: ' · $lateCount late',
                  style: const TextStyle(color: C.warning, fontWeight: FontWeight.w600),
                ),
            ],
          ),
          style: const TextStyle(color: C.text2, fontSize: 14),
        ),
      ),
      Tile(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            for (final (i, p) in sorted.indexed) ...[
              if (i > 0) const Divider(),
              Opacity(
                opacity: p.days.isEmpty ? 0.6 : 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            if (p.designation.isNotEmpty) Text(p.designation, style: const TextStyle(color: C.text3, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      if (p.days.isEmpty)
                        const Pill('Not in', color: C.text2, soft: C.surface2)
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            isLate(p.days.first['in_at'] as String?, lateAfter)
                                ? Pill('Late ${clock(p.days.first['in_at'] as String?)}', color: C.warning, soft: C.warningSoft)
                                : Pill('In ${clock(p.days.first['in_at'] as String?)}', color: C.success, soft: C.successSoft),
                            const SizedBox(height: 4),
                            Text(
                              p.days.first['out_at'] == null
                                  ? 'Not checked out'
                                  : 'Out ${clock(p.days.first['out_at'] as String?)} · ${hoursBetween('${p.days.first['in_at']}', '${p.days.first['out_at']}')}',
                              style: const TextStyle(color: C.text3, fontSize: 12.5),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _monthRow(_Person p, String? lateAfter) {
    final late = p.days.where((d) => isLate(d['in_at'] as String?, lateAfter)).length;
    final done = p.days.where((d) => d['out_at'] != null).toList();
    final avg = done.isEmpty
        ? ''
        : hoursBetween(
            '2000-01-01T00:00:00Z',
            DateTime.utc(2000)
                .add(Duration(minutes: done.map((d) => DateTime.parse('${d['out_at']}').difference(DateTime.parse('${d['in_at']}')).inMinutes).reduce((a, b) => a + b) ~/ done.length))
                .toIso8601String(),
          );
    final isOpen = open == p.email;
    return Tile(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      onTap: p.days.isEmpty ? null : () => setState(() => open = isOpen ? null : p.email),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: p.days.isEmpty ? 'No check-ins' : plural(p.days.length, 'day')),
                          if (late > 0)
                            TextSpan(
                              text: ' · $late late',
                              style: const TextStyle(color: C.warning, fontWeight: FontWeight.w600),
                            ),
                          if (avg.isNotEmpty) TextSpan(text: ' · $avg a day'),
                        ],
                      ),
                      style: const TextStyle(color: C.text3, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (p.days.isNotEmpty) Icon(isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: C.text3),
            ],
          ),
          if (isOpen) ...[
            const SizedBox(height: 8),
            for (final d in p.days)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(DateFormat('EEE, d MMM', 'en_IN').format(DateTime.parse('${d['day']}')), style: const TextStyle(color: C.text2, fontSize: 13)),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: clock(d['in_at'] as String?),
                              style: TextStyle(color: isLate(d['in_at'] as String?, lateAfter) ? C.warning : C.text, fontWeight: FontWeight.w600),
                            ),
                            TextSpan(text: d['out_at'] == null ? '  to  -' : '  to  ${clock(d['out_at'] as String?)}'),
                          ],
                        ),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    if (d['out_at'] != null) Text(hoursBetween('${d['in_at']}', '${d['out_at']}'), style: const TextStyle(color: C.text3, fontSize: 13)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// On or off, the school's location (owners and admins pin it standing at
// school), how near counts, and when a check-in counts as late.
class _Settings extends StatefulWidget {
  const _Settings({required this.schoolId, required this.settings, required this.canLocate});
  final String schoolId;
  final DbRow settings;
  final bool canLocate;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late bool enabled = widget.settings['checkin_enabled'] == true;
  late int radius = (widget.settings['checkin_radius_m'] as num?)?.toInt() ?? 100;
  late String late = '${widget.settings['checkin_late_after'] ?? ''}'.padRight(5).substring(0, 5).trim();
  late bool located = widget.settings['lat'] != null;
  String busy = '';
  String? error;

  Future<void> _pin() async {
    setState(() {
      busy = 'locating';
      error = null;
    });
    try {
      final at = await locate();
      if (at.accuracy > 75) throw CheckFailed('Your location is only accurate to ±${at.accuracy.round()} m. Try again outside or near a window.');
      await setSchoolLocation(widget.schoolId, at.latitude, at.longitude);
      if (mounted) setState(() => located = true);
    } catch (e) {
      if (mounted) setState(() => error = e is CheckFailed ? e.text : 'Couldn’t save the location.');
    }
    if (mounted) setState(() => busy = '');
  }

  Future<void> _pickLate() async {
    final parts = late.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: late.isEmpty ? const TimeOfDay(hour: 8, minute: 0) : TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      helpText: 'Late after',
    );
    if (t != null) setState(() => late = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }

  Future<void> _save() async {
    setState(() {
      busy = 'saving';
      error = null;
    });
    try {
      await setCheckinSettings(widget.schoolId, enabled: enabled, radius: radius, lateAfter: late);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = '';
          error = 'Couldn’t save. Check your connection.';
        });
      }
    }
  }

  Widget _field(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final lateText = late.isEmpty ? 'Not set' : DateFormat('h:mm a', 'en_IN').format(DateTime.parse('2000-01-01T$late:00'));
    return Scaffold(
      appBar: AppBar(title: const Text('Check-in settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _field(
            'Check-in',
            Row(
              children: [
                PickChip(label: 'On', on: enabled, onTap: () => setState(() => enabled = true)),
                PickChip(label: 'Off', on: !enabled, onTap: () => setState(() => enabled = false)),
              ],
            ),
          ),
          _field(
            'School location',
            Row(
              children: [
                Icon(located ? Icons.check_circle_rounded : Icons.location_off_outlined, size: 18, color: located ? C.success : C.text3),
                const SizedBox(width: 6),
                Text(located ? 'Pinned' : 'Not pinned', style: const TextStyle(color: C.text2)),
                const Spacer(),
                if (widget.canLocate) TextButton(onPressed: busy.isEmpty ? _pin : null, child: Text(busy == 'locating' ? 'Finding you…' : (located ? 'Move it to where I am' : 'Use where I am now'))),
              ],
            ),
          ),
          _field(
            'Radius',
            Row(
              children: [
                for (final r in const [50, 100, 200, 300]) PickChip(label: '$r m', on: radius == r, onTap: () => setState(() => radius = r)),
              ],
            ),
          ),
          _field(
            'Late after',
            Row(
              children: [
                OutlinedButton.icon(onPressed: _pickLate, icon: const Icon(Icons.schedule_rounded, size: 18), label: Text(lateText)),
                if (late.isNotEmpty) TextButton(onPressed: () => setState(() => late = ''), child: const Text('Clear')),
              ],
            ),
          ),
          if (error != null) ErrorNote(error!),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (enabled && !located)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Pin the school’s location first.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: C.text3),
                ),
              ),
            FilledButton(onPressed: busy.isNotEmpty || (enabled && !located) ? null : _save, child: Text(busy == 'saving' ? 'Saving…' : 'Save')),
          ],
        ),
      ),
    );
  }
}
