import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/home_api.dart';
import '../data/home_facts.dart';
import '../data/models.dart';
import '../widgets/customise_home.dart';
import '../widgets/fact_card.dart';
import '../widgets/upi_claims.dart';
import 'checkin.dart' show StaffAttendanceScreen, checkinIsOn, isLate;
import 'fees.dart' show short;
import 'account.dart' show AccountScreen;
import 'home_cards.dart';
import 'shell.dart';
import 'planner.dart' show openPlanner;
import 'staff_access.dart';
import 'visitors.dart';

// Home's cards about what's waiting, and the figures behind them. Home owns
// one, and draws again when a figure arrives.
class StaffDetails {
  StaffDetails(this.app, this.changed);
  final AppState app;
  final void Function(VoidCallback) changed;

  final counts = <String, int>{};
  // Null while loading; its name goes in [failed] when it couldn't.
  List<DbRow>? claims, exams, admissions, seats, absences, byClass, payments, soon, busDues, cuts, cancelled, schools, certs, visitors, units, won, handIns, checkins;
  (List<DbRow>, List<DbRow>)? buses; // and their routes
  DbRow? checkinSet;
  (({int marked, int away}), ({int marked, int away}))? share; // marks in the last 30 days, and the 30 before
  final failed = <String>{};
  int request = 0;

  // The cards only some roles get, the website's list too (HomeDetails.jsx).
  static const _for = {
    'fees-ageing': ['owner', 'accountant'],
    'class-fees': ['accountant'],
    'latest-payments': ['accountant'],
    'funnel': ['owner', 'admin'],
    'seats': ['owner', 'receptionist'],
    'absentees': ['admin', 'teacher'],
    'absent-today': ['teacher'],
    'attendance-trend': ['principal'],
    'subject-marks': ['academic_head'],
    'support': ['principal', 'academic_head'],
    'due-soon': ['accountant'],
    'transport-dues': ['accountant'],
    'concessions': ['accountant'],
    'cancelled': ['accountant'],
    'fee-days': ['accountant'],
    'schools': ['owner'],
    'strength': ['owner'],
    'punctual': ['owner', 'principal'],
    'fleet': ['owner', 'admin', 'receptionist'],
    'certs': ['admin', 'receptionist'],
    'visitors': ['admin', 'receptionist'],
    'admitted': ['receptionist'],
    'admission-tests': ['receptionist'],
    'teaching': ['principal'],
    'exams': ['principal', 'academic_head'],
    'spread': ['academic_head'],
    'improvement': ['academic_head'],
    'syllabus': ['principal', 'academic_head', 'teacher'],
    'awards': ['principal', 'teacher'],
    'week': ['teacher'],
    'handed-in': ['teacher'],
  };
  static const _area = {'fees-ageing': 'fees', 'class-fees': 'fees', 'latest-payments': 'fees', 'funnel': 'admissions', 'seats': 'admissions', 'subject-marks': 'results', 'support': 'results',
    'due-soon': 'fees', 'transport-dues': 'fees', 'concessions': 'fees', 'cancelled': 'fees', 'fee-days': 'fees',
    'punctual': 'staff', 'fleet': 'transport', 'certs': 'certificates', 'visitors': 'admissions', 'admitted': 'admissions', 'admission-tests': 'admissions',
    'exams': 'results', 'spread': 'results', 'improvement': 'results', 'awards': 'students',
  };
  // Whether Home has a card for staff check-in. Off: owners can turn it on,
  // and nobody else needs to know.
  bool get showsStaff => app.level('staff') >= 1 && (checkinSet == null ? failed.contains('checkinSet') : checkinIsOn(checkinSet) || app.role == 'owner');

  static const _open = {'schools', 'strength', 'teaching', 'week', 'handed-in', 'syllabus'}; // the role is enough

  bool _has(String key) {
    if (app.session == null || !_for[key]!.contains(app.role)) return false;
    if (_open.contains(key)) return key != 'syllabus' || app.role == 'teacher' || app.seesResults;
    if (key == 'awards' && app.role == 'teacher') return true;
    return switch (_area[key]) {
      'fees' => app.seesFees,
      'results' => app.seesResults,
      final area? => app.level(area) >= 1,
      null => app.seesAttendance,
    };
  }

  Future<void> load() async {
    final id = app.school.id, session = app.session?.id;
    final version = ++request;
    Future<void> read<T>(String name, Future<T> Function() source, void Function(T) apply) async {
      try {
        final result = await source();
        if (version == request) {
          changed(() {
            apply(result);
            failed.remove(name);
          });
        }
      } catch (_) {
        // The other cards can still load.
        if (version == request) changed(() => failed.add(name));
      }
    }

    final now = DateTime.now();
    String ago(int days) => localDay(DateTime(now.year, now.month, now.day - days));
    Future<int> pending(String table) => db.from(table).count(CountOption.exact).eq('school_id', id).eq('status', 'pending');
    await Future.wait([
      if (app.level('admissions') >= 1) read('admissions', () => homeAdmissions(id), (rows) => admissions = rows),
      if (_has('seats')) read('seats', () => homeSeats(id), (rows) => seats = rows),
      if (_has('absentees')) read('absences', () => homeAbsences(session!, ago(30)), (rows) => absences = rows),
      if (_has('attendance-trend'))
        read('share', () => Future.wait([homeShare(session!, ago(29), ago(0)), homeShare(session, ago(59), ago(30))]), (got) => share = (got[0], got[1])),
      if (_has('due-soon')) read('soon', () => homeUpcomingDues(session!, ago(0), ago(-30)), (rows) => soon = rows),
      if (_has('transport-dues')) read('busDues', () => homeTransportDues(id, session!), (rows) => busDues = rows),
      if (_has('concessions')) read('cuts', () => homeConcessions(session!), (rows) => cuts = rows),
      if (_has('cancelled')) read('cancelled', () => homeCancelled(id, ago(30)), (rows) => cancelled = rows),
      if (_has('schools')) read('schools', homeSchools, (rows) => schools = rows),
      if (_has('fleet')) read('buses', () => homeFleet(id), (got) => buses = got),
      if (_has('certs')) read('certs', () => homeCertificates(id, ago(30)), (rows) => certs = rows),
      if (_has('visitors')) read('visitors', () => listVisitors(id, DateTime(now.year, now.month, now.day)), (rows) => visitors = rows),
      if (_has('syllabus')) read('units', () => homeSyllabus(session!), (rows) => units = rows),
      if (_has('awards')) read('won', () => listAwards(schoolId: id, since: app.session?.startsOn), (rows) => won = rows),
      if (_has('punctual'))
        read('checkins', () => checkinRegister(id, ago(6), ago(0)), (rows) => checkins = rows),
      if (app.level('staff') >= 1) read('checkinSet', () => checkinSettings(id), (row) => checkinSet = row),
      if (_has('handed-in'))
        read('handIns', () async => listHandIns([for (final h in _dueLately(await listHomework(id, session!))) '${h['id']}']), (rows) => handIns = rows),
      if (_has('class-fees')) read('byClass', () => homeClassFees(session!), (rows) => byClass = rows),
      if (_has('latest-payments')) read('payments', () => homeLatestPayments(id), (rows) => payments = rows),
      if (app.level('fees') >= 2) read('claims', () => loadPendingUpi(id), (rows) => claims = rows),
      if (app.role == 'owner')
        for (final table in approvals.keys) read(table, () => pending(table), (value) => counts[table] = value),
      if (app.seesResults && session != null) read('exams', () => listDatesheet(id, session), (rows) => exams = rows),
    ]);
  }

  // Homework due in the last seven days.
  static List<DbRow> _dueLately(List<DbRow> homework) {
    final now = DateTime.now(), from = localDay(DateTime(now.year, now.month, now.day - 7));
    return [for (final h in homework) if (h['due_date'] != null && '${h['due_date']}'.compareTo(localDay()) <= 0 && '${h['due_date']}'.compareTo(from) > 0) h];
  }

  static const _certs = {'bonafide': 'Bona fide', 'slc': 'School leaving', 'no_dues': 'No dues', 'character': 'Character', 'fee_paid': 'Fee paid', 'dob': 'Date of birth'};

  int _held = 0; // every paper sat so far, as counted by [incomplete]
  List<(DbRow, int, int)> incomplete(List<Student> students, List<DbRow>? rows) {
    if (rows == null) return [];
    final entered = {for (final row in rows) (row['student_id'], row['exam'], row['subject'])};
    final seen = <(Object?, Object?, Object?, Object?)>{};
    final today = localDay();
    final papers = <(DbRow, int, int)>[];
    _held = 0;
    for (final exam in exams ?? const <DbRow>[]) {
      final date = exam['exam_date'] as String?;
      if (date == null || date.compareTo(today) >= 0) continue;
      final section = exam['section'] as String?;
      if (!seen.add((exam['class'], section, exam['exam_name'], exam['subject']))) continue;
      final expected = students.where((s) => s.klass == exam['class'] && (section == null || section.isEmpty || section == s.section));
      if (expected.isEmpty) continue;
      _held++;
      final got = expected.where((student) => entered.contains((student.id, exam['exam_name'], exam['subject']))).length;
      if (got < expected.length) papers.add((exam, got, expected.length));
    }
    return papers;
  }

  static const approvals = {
    'access_requests': 'Staff access',
    'class_allocation_requests': 'Class allocation',
    'export_requests': 'Data exports',
    'fee_structure_requests': 'Fee changes',
  };

  // By key: every one of these cards this person can have.
  Map<String, HomeEntry> cards(BuildContext context, {List<DbRow>? results, bool resultsFailed = false, Map<String, String>? marksToday, List<DbRow>? classesToday, List<DbRow>? homework, List<DbRow>? timetable, List<num>? daily, bool dailyFailed = false}) {
    final loaded = app.students?.where((s) => s.active).toList();
    final students = loaded ?? const <Student>[];
    final names = {for (final s in students) s.id: s.name};
    final today = localDay();
    final opens = app.level('students') >= 1 || !app.leads;
    Future<void> website() async {
      final ok = await launchUrl(Uri.https('godview.in'), mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Open godview.in to continue.')));
    }

    VoidCallback to(String tab, [String? section]) => () => Shell.goTo(context, tab, section);
    final out = <String, HomeEntry>{};
    // source: what it reads, to say when that couldn't load. needs: null
    // while it's still loading.
    void add(String key, String label, bool allowed, Object? needs, Fact Function() say, VoidCallback onTap, {String? source, bool? failing}) {
      if (!allowed) return;
      final what = label.startsWith('UPI') ? label : '${label[0].toLowerCase()}${label.substring(1)}';
      final broke = needs == null && (failing ?? failed.contains(source));
      out[key] = (
        key: key,
        label: label,
        card: FactCard(needs == null || loaded == null ? null : say(), failed: broke ? what : null, onTap: onTap, onStudent: opens ? (id) => openStudentId(context, app, id) : null),
      );
    }

    add('attendance-trend', 'Attendance in 30 days', _has('attendance-trend'), share, () => attendanceTrend(marked: share!.$1.marked, away: share!.$1.away, lastMarked: share!.$2.marked, lastAway: share!.$2.away),
        to('academics', 'attendance'), source: 'share');
    add('absent-today', 'Absent today', _has('absent-today'), marksToday, () => absentToday(marksToday!, names), to('academics', 'attendance'));
    add('absentees', 'Often absent', _has('absentees'), absences, () => oftenAbsent(absences!, names), to('academics', 'attendance'), source: 'absences');
    add('class-marks', 'Class performance', app.seesResults, results, () => classMarks(results!, {for (final s in students) s.id: app.classText(s.klass, s.section)}), to('academics', 'results'), failing: resultsFailed);
    add('subject-marks', 'Subject performance', _has('subject-marks'), results, () => subjectMarks(results!), to('academics', 'results'), failing: resultsFailed);
    add('support', 'Students needing support', _has('support'), results, () => needSupport(results!, names), to('academics', 'results'), failing: resultsFailed);
    add('marks', 'Results pending', app.seesResults, exams == null ? null : results, () {
      final papers = incomplete(students, results);
      return papersPending([for (final (p, got, all) in papers) (label: '${p['subject']} · ${app.classText('${p['class']}', p['section'] as String?)}', entered: got, total: all)]);
    }, to('academics', 'results'), failing: resultsFailed || failed.contains('exams'));
    add('fees-ageing', 'Fees overdue by age', _has('fees-ageing'), loaded, () => feeAgeing([for (final s in students) (due: s.fees?.dueNow ?? 0, since: s.fees?.nextDue)], DateTime.now(), short), to('fees'));
    add('class-fees', 'Fees by class', _has('class-fees'), byClass, () => classFees(byClass!, app.classText), to('fees'), source: 'byClass');
    add('latest-payments', 'Latest payments', _has('latest-payments'), payments, () => latestPayments(payments!, rupees), to('fees'), source: 'payments');
    add('upi', 'UPI payments to confirm', app.level('fees') >= 2, claims, () {
      if (claims!.isEmpty) return const Fact.none('No UPI payments to confirm', [], DoneArt());
      // By how long they've waited
      final now = DateTime.now();
      int waited(DbRow r) => now.difference(DateTime.tryParse('${r['created_at']}')?.toLocal() ?? now).inDays;
      final ages = [
        ('Sent today', Tone.good, claims!.where((r) => waited(r) < 1).length),
        ('1 to 2 days ago', Tone.mid, claims!.where((r) => waited(r) >= 1 && waited(r) < 3).length),
        ('3 days or more', Tone.low, claims!.where((r) => waited(r) >= 3).length),
      ];
      return Fact(
        rupees(claims!.fold<num>(0, (total, r) => total + ((r['amount'] as num?) ?? 0))),
        'in ${claims!.length} UPI ${claims!.length == 1 ? 'payment' : 'payments'} to confirm',
        [for (final (label, tone, n) in ages) if (n > 0) row(label, n, tone: tone)],
        SplitArt([for (final (_, tone, n) in ages) (n, tone)]),
      );
    }, to('fees'), source: 'claims');
    List<DbRow> of(List<DbRow> rows) => [for (final r in rows) if (names.containsKey(r['student_id'])) r];
    void planner(String view) => openPlanner(context, app, view);
    add('due-soon', 'Dues coming up', _has('due-soon'), soon, () => dueSoon(of(soon!), today, short), to('fees'), source: 'soon');
    add('fee-days', 'Collection calendar', _has('fee-days'), daily, () => feeDays([for (final (i, v) in daily!.indexed) v - (i == 0 ? 0 : daily[i - 1])], today, rupees), to('fees'), failing: dailyFailed);
    add('transport-dues', 'Transport dues', _has('transport-dues'), busDues, () => transportDues(of(busDues!), today, short), to('fees'), source: 'busDues');
    add('concessions', 'Concessions', _has('concessions'), cuts, () => concessions(cuts!, short), to('fees'), source: 'cuts');
    add('cancelled', 'Cancelled payments', _has('cancelled'), cancelled, () => cancelledPayments(cancelled!, rupees), to('fees'), source: 'cancelled');
    add('schools', 'Your schools', _has('schools') && (schools?.length ?? 0) > 1, schools, () => schoolsBeside(schools!, count), () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const AccountScreen()))));
    add('strength', 'Student strength', _has('strength'), loaded, () => strength([for (final s in app.students!) (joined: s.admissionDate ?? '', active: s.active)], app.session?.startsOn ?? today), to('students'));
    add('punctual', 'Late arrivals', _has('punctual') && checkinIsOn(checkinSet), checkins, () {
      return punctual([for (final r in checkins!) if (r['in_at'] != null) (day: '${r['day']}', name: '${r['name'] ?? r['email']}', late: isLate('${r['in_at']}', checkinSet?['checkin_late_after'] as String?))], today);
    }, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppScope(state: app, child: const StaffAttendanceScreen()))), source: 'checkins');
    add('fleet', 'Transport health', _has('fleet'), buses, () {
      final riders = <String, int>{};
      for (final s in students) {
        if (s.usesBus) riders[s.text('transport_route')] = (riders[s.text('transport_route')] ?? 0) + 1;
      }
      return fleet(buses!.$1, buses!.$2, riders, today);
    }, website, source: 'buses');
    add('certs', 'Certificates', _has('certs'), certs, () => certificates(certs!, today, names, (k) => _certs[k] ?? k), website, source: 'certs');
    add('visitors', 'Visitors', _has('visitors'), visitors, () => onCampus(visitors!), () => openVisitors(context, app).then((_) => load()), source: 'visitors');
    add('admitted', 'New admissions', _has('admitted'), admissions, () => recentlyAdmitted(admissions!, today), website, source: 'admissions');
    add('admission-tests', 'Admission tests', _has('admission-tests'), admissions, () => admissionTests(admissions!, today), website, source: 'admissions');
    add('teaching', 'Class work', _has('teaching'), classesToday == null ? null : homework, () {
      final now = DateTime.now(), week = localDay(DateTime(now.year, now.month, now.day - 7));
      final given = [for (final h in homework!) if (localDay(DateTime.tryParse('${h['created_at']}')?.toLocal()).compareTo(week) > 0) h];
      final all = {for (final s in students) (s.klass, s.section ?? '')};
      final rows = classesToday!.where((r) => ((r['students'] as num?) ?? 0) > 0);
      final ready = exams != null && results != null, left = ready ? incomplete(students, results).length : 0;
      return teaching(
        homework: (all.where((c) => given.any((h) => h['class'] == c.$1 && (h['section'] == null || h['section'] == c.$2))).length, all.length),
        attendance: (rows.where((r) => ((r['unmarked'] as num?) ?? 0) == 0).length, rows.length),
        marks: ready ? (_held - left, _held) : (0, 0),
      );
    }, to('academics', 'homework'), failing: false);
    add('exams', 'Exams ahead', _has('exams'), exams, () => examsAhead([for (final e in exams!) (exam: '${e['exam_name']}', subject: '${e['subject']}', on: '${e['exam_date']}', klass: app.classText('${e['class']}', e['section'] as String?))], today),
        () => planner('datesheet'), source: 'exams');
    add('spread', 'Spread of marks', _has('spread'), results, () => markSpread(results!, names), to('academics', 'results'), failing: resultsFailed);
    add('improvement', 'Change since last exam', _has('improvement'), results, () => improvement(results!, names), to('academics', 'results'), failing: resultsFailed);
    add('syllabus', 'Syllabus done', _has('syllabus'), units, () => syllabusDone(units!, app.classText), app.classroom ? to('academics', 'syllabus') : to('academics', 'results'), source: 'units');
    add('awards', 'Students’ awards', _has('awards'), won, () => awards(won!, names), to('students'), source: 'won');
    add('week', 'Periods this week', _has('week'), timetable, () => weekPeriods([for (final r in timetable!) if ('${r['teacher_email'] ?? ''}'.toLowerCase() == app.email) (r['day_of_week'] as num).toInt()], DateTime.now().weekday), () => planner('timetable'));
    add('handed-in', 'Homework handed in', _has('handed-in'), homework == null ? null : handIns, () => handedIn([
      for (final h in _dueLately(homework!))
        () {
          final some = {for (final x in (h['students'] as List?) ?? const []) (x as Map)['student_id']};
          final kids = {for (final s in students) if (s.klass == h['class'] && (h['section'] == null || h['section'] == s.section) && (some.isEmpty || some.contains(s.id))) s.id};
          final got = handIns!.where((r) => r['homework_id'] == h['id'] && kids.contains(r['student_id']));
          final late = got.where((r) => r['late'] == true).length;
          return (label: '${h['subject'] ?? 'Homework'}', klass: app.classText('${h['class']}', h['section'] as String?), done: got.length - late, late: late, total: kids.length);
        }(),
    ]), to('academics', 'homework'), source: 'handIns');
    add('followups', 'Callbacks', app.level('admissions') >= 1, admissions, () => callbacks(admissions!, today), website, source: 'admissions');
    add('funnel', 'Admissions', _has('funnel'), admissions, () => funnel(admissions!), website, source: 'admissions');
    add('seats', 'Seats open', _has('seats'), seats, () {
      final taken = <String, int>{};
      for (final s in students) {
        taken[s.klass] = (taken[s.klass] ?? 0) + 1;
      }
      return seatsLeft(seats!, taken, app.classText);
    }, website, source: 'seats');
    add('approvals', 'Pending approvals', app.role == 'owner', counts.length < approvals.length ? null : counts, () {
      final total = counts.values.fold(0, (t, n) => t + n);
      if (total == 0) return const Fact.none('No approvals waiting', [], DoneArt());
      const tones = [Tone.brand, Tone.good, Tone.mid, Tone.soft];
      final waiting = [for (final (i, k) in approvals.keys.indexed) if (counts[k]! > 0) (approvals[k]!, counts[k]!, tones[i])];
      return Fact('$total', '${total == 1 ? 'approval' : 'approvals'} waiting', [for (final (l, n, t) in waiting) row(l, n, tone: t)], SplitArt([for (final (_, n, t) in waiting) (n, t)]));
    }, () {
      // Fee changes are decided on the website; the rest here.
      final here = counts.entries.any((e) => e.key != 'fee_structure_requests' && e.value > 0);
      if (!here && (counts['fee_structure_requests'] ?? 0) > 0) {
        website();
      } else {
        openStaffAccess(context, app).then((_) => load());
      }
    }, failing: approvals.keys.any(failed.contains));
    add('records', 'Student record gaps', app.leads && app.level('students') >= 1, loaded, () {
      final gaps = {
        'Date of birth': students.where((s) => s.dob == null).length,
        'Parent phone': students.where((s) => s.parentPhone == null).length,
        'Photo': students.where((s) => s.photoPath == null && s.photoUrl == null).length,
      };
      return missing(gaps, students.length, 'missing in student records', 'Student records are complete');
    }, to('students'));
    return out;
  }
}
