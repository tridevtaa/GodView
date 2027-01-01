import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'format.dart';
import 'models.dart';

// What each of the AI staff tells about their work (ai_brief), as slides: a
// drawing of their own (widgets/ai_scenes.dart), one sentence with a figure in
// it, and a second line. The same words as the web's
// frontend/src/data/aiStory.js.
class AiSlide {
  const AiSlide(this.scene, this.n, this.say, this.data, {this.sub = '', this.unit = '', this.job});
  final String scene, say, sub, unit; // say has one {n}; unit: 'money' or '%'
  final num n;
  final Object data; // what the drawing shows
  final String? job; // what to offer with it, if it waits

  String figure(num at) => unit == 'money' ? rupees(at.round()) : '${count(at.round())}$unit';
  String get words => say.replaceFirst('{n}', figure(n));
}

typedef _Of = ({num n, num? of});

String _some(num n, String one, String many) => '${count(n)} ${n == 1 ? one : many}';
int _share(_Of f) => (100 * f.n / f.of!).floor();
bool _has(_Of? f) => (f?.of ?? 0) > 0;

// A date from the database next to today's: "today", "yesterday", "on Monday"
String whenOf(String day, [DateTime? now]) {
  final t = now ?? DateTime.now(), d = DateTime.parse(day);
  final gone = DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  return gone <= 0 ? 'today' : gone == 1 ? 'yesterday' : 'on ${DateFormat('EEEE', 'en_IN').format(d)}';
}

List<DbRow> _rows(Object? v) => [for (final x in v as List? ?? const []) DbRow.from(x as Map)];

// One of ai_brief's rows as slides. The first is the one they bring to
// everyone's brief.
List<AiSlide> slidesOf(DbRow? row) {
  final figures = <String, _Of>{for (final f in row?['figures'] as List? ?? const []) if (f is Map && f['n'] != null) '${f['k']}': (n: f['n'] as num, of: f['of'] as num?)};
  if (row == null || (row['figures'] as List? ?? const []).isEmpty) return const [];
  num at(String k) => row[k] as num? ?? 0;
  final f = figures;
  return [
    ...switch (row['role']) {
      'receptionist' => [
        if (at('waiting') > 0)
          AiSlide('chats', at('waiting'), at('waiting') == 1 ? '{n} parent is waiting for an answer' : '{n} parents are waiting for an answer', at('waiting'), sub: _has(f['answered']) ? '${_share(f['answered']!)}% hear back within a day' : '', job: 'replies')
        else if (_has(f['answered']))
          AiSlide('chats', _share(f['answered']!), '{n} of parents hear back within a day', 20 * (1 - f['answered']!.n / f['answered']!.of!), unit: '%', sub: at('wrote') > 0 ? '${_some(at('wrote'), 'family', 'families')} wrote yesterday' : 'Nobody is waiting'),
        if (at('away') > 0) AiSlide('desks', at('away'), at('away') == 1 ? '{n} child is away today' : '{n} children are away today', at('away')),
      ],
      'accountant' => _money(_rows(row['week']), f['clear'], f['overdue']),
      'hr' => _hr(row, f['records']),
      'admissions' => _admissions(row, f),
      'academic' => _academic(row, f['homework']),
      'transport' => [
        if (at('ending') > 0)
          AiSlide(
            'road',
            at('ending'),
            at('ending') == 1 ? '{n} bus paper needs renewing' : '{n} bus papers need renewing',
            [for (final e in _rows(row['ends'])) (on: '${e['until']}', name: 'Bus ${e['bus']}', what: '${e['paper']}' as String?)],
            sub: _has(f['buses']) ? '${f['buses']!.n} of ${_some(f['buses']!.of!, 'bus', 'buses')} in order today' : '',
          ),
        if (_has(f['riders']))
          AiSlide(
            'bus',
            f['riders']!.n,
            f['riders']!.n > f['riders']!.of! ? '{n} children for ${f['riders']!.of} bus seats' : '{n} of ${f['riders']!.of} bus seats are taken',
            f['riders']!.n / f['riders']!.of!,
            sub: _has(f['stops']) && f['stops']!.of! > f['stops']!.n ? '${_some(f['stops']!.of! - f['stops']!.n, 'child has', 'children have')} no stop yet' : '',
          ),
      ],
      'sales' => [
        if ((f['families']?.n ?? 0) > 0)
          AiSlide(
            'funnel',
            f['keen']!.n,
            '{n} of ${_some(f['families']!.n, 'family', 'families')} ${f['keen']!.n == 1 ? 'is' : 'are'} interested',
            [('Families', f['families']!.n), ('Interested', f['keen']!.n), ('Registered', f['registered']!.n), ('Admitted', f['admitted']!.n)],
            sub: at('called') > 0 ? '${_some(at('called'), 'call', 'calls')} this week' : _rows(row['leads']).isNotEmpty ? _some(_rows(row['leads']).length, 'positive lead', 'positive leads') : '',
          ),
      ],
      'office' => _office(row, f),
      _ => const <AiSlide>[],
    },
  ];
}

List<AiSlide> _money(List<DbRow> week, _Of? clear, _Of? overdue) {
  final all = week.fold<num>(0, (a, d) => a + (d['n'] as num)), last = week.length > 5 ? week[5]['n'] as num : 0;
  return [
    if (all > 0) AiSlide('coins', last > 0 ? last : all, last > 0 ? '{n} came in yesterday' : '{n} came in this week', week, unit: 'money', sub: last > 0 ? '${rupees(all)} in seven days' : ''),
    if (_has(clear)) AiSlide('windows', _share(clear!), '{n} of families have nothing overdue', clear.n / clear.of!, unit: '%', sub: (overdue?.n ?? 0) > 0 ? '${rupees(overdue!.n)} is still to come' : ''),
  ];
}

List<AiSlide> _hr(DbRow row, _Of? records) {
  final came = [for (final m in row['in'] as List? ?? const []) (m as num).toInt()], late = (row['late'] as num? ?? 0).toInt(), of = row['of'] as num? ?? 0;
  return [
    if (came.isNotEmpty)
      AiSlide('arrivals', came.where((m) => m <= late).length, '{n} of ${came.length} checked in on time ${whenOf('${row['day']}')}', (came: came, late: late), sub: of > came.length ? '${_some(of - came.length, 'person', 'people')} didn’t check in' : ''),
    if (_has(records)) AiSlide('shelf', records!.n, '{n} of ${records.of} staff records are complete', records.n / records.of!),
  ];
}

List<AiSlide> _admissions(DbRow row, Map<String, _Of> f) {
  final seats = f['seats'], classes = _rows(row['classes']), fresh = row['new'] as num? ?? 0, asked = f['asked']?.n ?? 0, joined = f['joined']?.n ?? 0;
  final full = [for (final c in classes) if ((c['n'] as num) >= (c['of'] as num)) '${c['name']}'];
  final free = _has(seats) ? (seats!.of! - seats.n).clamp(0, double.infinity) : 0;
  return [
    if (fresh > 0) AiSlide('door', fresh, fresh == 1 ? '{n} new family asked about admission this week' : '{n} new families asked about admission this week', fresh, sub: joined > 0 ? '${_some(joined, 'child', 'children')} joined this month' : ''),
    if (_has(seats))
      AiSlide(
        'seats',
        free,
        free == 1 ? '{n} seat is still free' : '{n} seats are still free',
        classes,
        sub: full.isEmpty ? '' : '${full.take(2).join(' and ')} ${full.length > 2 ? 'and ${full.length - 2} more are' : full.length > 1 ? 'are' : 'is'} full',
      ),
    if (fresh == 0 && asked > 0) AiSlide('door', asked, asked == 1 ? '{n} family asked about admission this month' : '{n} families asked about admission this month', asked),
  ];
}

List<AiSlide> _academic(DbRow row, _Of? homework) {
  final days = _rows(row['days']), fell = row['fell'] as num? ?? 0, last = days.lastOrNull;
  final _Of? came = last == null ? null : (n: last['n'] as num, of: last['of'] as num);
  return [
    if (fell > 0) AiSlide('falls', fell, fell == 1 ? '{n} child’s marks fell since the last exam' : '{n} children’s marks fell since the last exam', _rows(row['falls'])),
    if (_has(came)) AiSlide('register', _share(came!), '{n} came to school ${whenOf('${last!['day']}')}', days, unit: '%', sub: came.of! > came.n ? '${_some(came.of! - came.n, 'child', 'children')} missed it' : 'Everyone came'),
    if (_has(homework)) AiSlide('shelf', homework!.n, '{n} of ${homework.of} classes had homework this week', homework.n / homework.of!),
  ];
}

List<AiSlide> _office(DbRow row, Map<String, _Of> f) {
  final papers = _rows(row['papers']), documents = f['documents'], order = f['papers'], fresh = row['fresh'] as num? ?? 0;
  return [
    if (papers.isNotEmpty && _has(order))
      AiSlide(
        'road',
        order!.n,
        '{n} of ${_some(order.of!, 'school paper is', 'school papers are')} in order',
        [for (final p in papers.take(4)) (on: '${p['until']}', name: '${p['name']}', what: null as String?)],
        sub: fresh > 0 ? '${_some(fresh, 'new circular', 'new circulars')} from CBSE this week' : _rows(row['circulars']).isNotEmpty ? 'Nothing new from CBSE this week' : '',
      ),
    if (_has(documents))
      AiSlide('shelf', _share(documents!), '{n} of students have their documents in', documents.n / documents.of!, unit: '%', sub: documents.of! > documents.n ? '${_some(documents.of! - documents.n, 'student has', 'students have')} something missing' : ''),
  ];
}

// Who has been played today on this device: a role each, or 'all'
String _key(String school, String who) => 'godview.brief:$school:$who';
Future<Set<String>> playedToday(String school, Iterable<String> who) async {
  try {
    final p = await SharedPreferences.getInstance();
    return {for (final w in who) if (p.getString(_key(school, w)) == localDay()) w};
  } catch (_) {
    return who.toSet();
  }
}

Future<void> setPlayed(String school, String who) async {
  try {
    await (await SharedPreferences.getInstance()).setString(_key(school, who), localDay());
  } catch (_) {
    // The ring stays
  }
}
