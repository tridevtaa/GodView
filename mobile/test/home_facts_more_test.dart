import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/home_facts.dart';

// The same cases as frontend/test/homeFactsMore.test.js.
void main() {
  String money(num n) => '₹$n';
  const day = '2026-12-22'; // a Tuesday
  const names = {'a': 'Asha', 'b': 'Bir', 'c': 'Charu'};
  List<String> lines(Fact f) => [for (final r in f.rows) '${r.label}|${r.value}'];
  String says(Fact f) => '${f.value ?? 'none'}: ${f.text}';
  List<num> bars(Fact f) => (f.art as BarsArt).values;

  test('Fees: due soon, cancelled, transport, concessions, the month, receipts', () {
    final due = dueSoon([
      for (final (b, d) in [(5, '2026-12-22'), (10, '2026-12-29'), (20, '2026-12-30'), (40, '2027-01-21'), (80, '2027-01-22')]) {'balance': b, 'due_date': d},
    ], day, money);
    expect(says(due), '₹70: due in the next 30 days');
    expect(bars(due), [10, 20, 0, 40]);
    expect(lines(due), ['Next 7 days|₹10']);
    expect(says(cancelledPayments([{'amount': '50', 'cancel_reason': 'Twice', 'student': {'name': 'Asha'}}], money)), '₹50: in 1 cancelled payment, last 30 days');
    expect(cancelledPayments([], money).art, isA<DoneArt>());
    final bus = transportDues([{'student_id': 'a', 'balance': 5, 'due_date': day}, {'student_id': 'a', 'balance': 6}, {'student_id': 'b', 'balance': 9, 'due_date': '2027-01-01'}], day, money);
    expect(says(bus), '₹11: transport fees due from 1 student');
    expect(lines(bus), ['Due later|₹9']);
    final cut = concessions([
      {'student_id': 'a', 'concession': 10, 'head': {'name': 'Tuition'}},
      {'student_id': 'a', 'concession': 5, 'head': {'name': 'Bus'}},
      {'student_id': 'b', 'concession': 10, 'head': {'name': 'Tuition'}},
    ], money);
    expect(says(cut), '₹25: in concessions to 2 students');
    expect(lines(cut), ['Tuition|₹20', 'Bus|₹5']);
    final month = feeDays([0, 5, 0, 9], '2026-12-04', money);
    expect(says(month), '2: days with fees this month');
    expect((month.art as HeatArt).lead, 1); // 1 December 2026 is a Tuesday
    expect(lines(month), ['Best day: 4 Dec|₹9']);
    final paid = receipts([(amount: 3, on: '2026-12-01'), (amount: 2, on: '2026-11-01')], money);
    expect(says(paid), '₹3: paid on 1 Dec');
    expect(bars(paid), [2, 3]);
  });

  test('People and buses', () {
    final st = strength([(joined: '2026-05-01', active: true), (joined: '2026-06-01', active: true), (joined: '2020-01-01', active: true), (joined: '2026-05-01', active: false)], '2026-04-01');
    expect(says(st), '+1: students, net this session');
    expect(lines(st), ['Joined|2', 'Left or inactive|1']);
    final late = punctual([(day: day, name: 'Asha', late: true), (day: '2026-12-21', name: 'Asha', late: true), (day: day, name: 'Bir', late: false)], day);
    expect(says(late), '2: late arrivals in 7 days');
    expect(bars(late), [0, 0, 0, 0, 0, 1, 1]);
    expect(says(punctual([], day)), 'none: No check-ins in 7 days');
    final fl = fleet([{'id': 'x', 'seats': 2, 'puc_until': '2027-01-21'}, {'id': 'old', 'status': 'retired', 'puc_until': '2020-01-01'}], [{'name': 'R1', 'bus_id': 'x'}, {'name': 'R2', 'bus_id': 'old'}], {'R1': 3}, day);
    expect(says(fl), '3: things to fix in transport');
    expect(lines(fl), ['Routes with no bus|1', 'Over capacity|1', 'Papers ending in 30 days|1']);
    expect(says(fleet([{'id': 'x'}], [{'name': 'R1', 'bus_id': 'x'}], {}, day)), 'none: Buses and routes are in order');
  });

  test('Child’s bus and the next holiday', () {
    final bus = childBus({'uses_bus': true, 'route': 'R1', 'stop': 'Model Town', 'pickup_at': '07:05:00', 'drop_at': '14:40:00', 'bus': 'PB 1'});
    expect(says(bus), '7:05 am: pickup at Model Town');
    expect(lines(bus), ['Route|R1', 'Bus|PB 1', 'Back home|2:40 pm']);
    expect(says(childBus({'uses_bus': true, 'route': 'R1'})), 'R1: is the bus route');
    expect(childBus(null).value, isNull);
    final off = nextHoliday([(title: 'Break', start: '2026-12-24', end: '2026-12-26'), (title: 'Old', start: '2026-12-01', end: '2026-12-01')], day);
    expect(says(off), 'In 2 days: Break');
    expect(lines(off), ['From|24 Dec', 'School opens|28 Dec']);
  });

  test('Front office', () {
    final cert = certificates([
      {'student_id': 'a', 'kind': 'slc', 'issued_on': '2026-12-20'},
      {'student_id': 'z', 'kind': 'slc', 'issued_on': '2026-12-10', 'cancelled_at': 'x'},
      {'student_id': 'b', 'kind': 'slc', 'issued_on': '2026-10-10'},
    ], day, names, (_) => 'Leaving');
    expect(says(cert), '1: certificate issued in 30 days');
    expect(lines(cert), ['Asha|Leaving', 'Former student|Cancelled']);
    final adm = recentlyAdmitted([
      for (final (n, d) in [('Zoya', day), ('Old', '2026-11-01'), ('Ira', '2026-11-25')]) {'stage': 'admitted', 'name': n, 'admitted_on': d},
    ], day);
    expect(says(adm), '2: admitted in 4 weeks');
    expect(bars(adm), [1, 0, 0, 1]);
    final exam = admissionTests([{'stage': 'registered', 'name': 'Ira', 'test_on': '2026-12-23'}, {'stage': 'registered', 'name': 'Done', 'test_on': '2026-12-23', 'test_result': 'Pass'}], day);
    expect(says(exam), '1: admission test coming up');
    expect(lines(exam), ['Ira|Tomorrow']);
    expect(says(onCampus([{'name': 'Sethi', 'purpose': 'Fees'}, {'name': 'Gill', 'out_at': 'x'}])), '1: on campus, of 2 visitors');
    expect(says(onCampus([{'out_at': 'x'}])), 'none: The one visitor has left');
  });

  test('Classroom', () {
    final work = teaching(homework: (3, 4), attendance: (2, 4), marks: (0, 0));
    expect(says(work), '3 of 4: classes given homework this week');
    expect(lines(work), ['Attendance marked today|2/4']);
    expect(says(examsAhead([(exam: 'Annual', subject: 'Maths', on: '2026-12-24', klass: '4'), (exam: 'Half', subject: 'x', on: '2026-12-01', klass: '4')], day)), 'In 2 days: Annual, 1 paper ahead');
    DbRowLike r(String id, String exam, num marks, String at) => {'student_id': id, 'exam': exam, 'subject': 'Maths', 'marks': marks, 'max_marks': 100, 'updated_at': at};
    final results = [r('a', 'One', 50, '1'), r('b', 'One', 50, '1'), r('a', 'Two', 90, '2'), r('b', 'Two', 30, '2'), r('c', 'Two', 80, '2')];
    final spread = markSpread(results, names);
    expect(says(spread), '2: of 3 over 80% in Two');
    expect(bars(spread), [1, 0, 0, 2]);
    final up = improvement(results, names);
    expect(says(up), '+10%: since the last exam');
    expect(lines(up), ['Two|60%', 'One|50%']);
    expect(improvement(results.take(2).toList(), names).value, isNull);
    final week = weekPeriods([1, 2, 2], 2);
    expect(says(week), '3: periods a week');
    expect(bars(week), [1, 2, 0, 0, 0, 0]);
    expect((week.art as BarsArt).on, 1);
    expect(says(handedIn([(label: 'Maths', klass: '4', done: 3, late: 1, total: 5)])), '4 of 5: handed in, due this week');
    final syl = syllabusDone([{'class': '4', 'section': 'A', 'subject': 'Hindi', 'units': 4, 'done': 4}, {'class': '4', 'section': 'A', 'subject': 'Maths', 'units': 4, 'done': 1}], (c, s) => '$c$s');
    expect(says(syl), '63%: of the syllabus done');
    expect(lines(syl), ['Maths · 4A|1/4', 'Hindi · 4A|4/4']);
  });

  test('Awards and schools', () {
    final rows = [
      {'student_id': 'a', 'title': 'Relay', 'category': 'sports', 'won_on': '2026-12-01'},
      {'student_id': 'gone', 'title': 'Quiz', 'category': 'academic', 'won_on': '2026-11-01'},
    ];
    expect(lines(awards(rows, names)), ['Asha: Relay|1 Dec']);
    expect(says(awards(rows)), '2: awards this session');
    final both = schoolsBeside([
      {'name': 'A', 'students': 10, 'marked': 10, 'present': 9, 'billed': 100, 'collected': 60},
      {'name': 'B', 'students': 5, 'marked': 0, 'present': 0, 'billed': 0, 'collected': 0},
    ], (n) => '$n');
    expect(says(both), '15: students in 2 schools');
    expect(lines(both), ['A|90% in · 60% fees', 'B|5']);
  });
}

typedef DbRowLike = Map<String, dynamic>;
