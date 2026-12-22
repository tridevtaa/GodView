import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/home_facts.dart';

// The same cases as frontend/test/homeFacts.test.js: both must say the same.
void main() {
  String money(num n) => '₹$n';
  const names = {'a': 'Asha', 'b': 'Bir', 'c': 'Charu'};
  List<String> lines(Fact f) => [for (final r in f.rows) '${r.label}|${r.value}'];

  test('Fees by how long they have waited', () {
    final x = feeAgeing(const [(due: 100, since: '2026-12-10'), (due: 200, since: '2026-11-10'), (due: 300, since: '2026-10-01'), (due: 400, since: '2026-06-01'), (due: 9, since: null)], DateTime(2026, 12, 22), money);
    expect(x.value, '₹900');
    expect(lines(x), ['30 to 60 days|₹200', '60 to 90 days|₹300', 'Over 90 days|₹400']);
    expect(feeAgeing(const [], DateTime(2026, 12, 22), money).value, isNull);
  });

  test('Admissions: stages, callbacks and seats', () {
    final rows = [
      {'id': 1, 'stage': 'enquiry', 'name': 'X', 'follow_up': '2026-12-22', 'parent_phone': '98'},
      {'id': 2, 'stage': 'registered', 'name': 'Y', 'follow_up': '2026-12-01'},
      {'id': 3, 'stage': 'enquiry', 'name': 'Z', 'follow_up': '2026-12-23'},
      {'id': 4, 'stage': 'lost', 'name': 'L', 'follow_up': '2026-12-01'},
    ];
    expect(lines(funnel(rows)), ['Still enquiring|2', 'Registered|1', 'Admitted|0']);
    final due = callbacks(rows, '2026-12-22');
    expect(due.value, '2');
    expect([for (final r in due.rows) (r.label, r.phone)], [('Y', null), ('X', '98')]);
    final seats = seatsLeft([{'code': '4', 'seats': 10}, {'code': '5', 'seats': 5}, {'code': '6'}], {'4': 7, '5': 6}, (c) => 'Grade $c');
    expect(seats.value, '3');
    expect(lines(seats), ['Grade 5|Full', 'Grade 4|3 left']);
  });

  test('Attendance cards', () {
    expect(lines(oftenAbsent([for (final id in ['a', 'a', 'a', 'b', 'z', 'z', 'z']) {'student_id': id}], names)), ['Asha|3 days']);
    expect(absentToday({}, names).text, 'No absences marked yet');
    expect(absentToday({'a': 'present'}, names).text, 'No one absent today');
    expect(absentToday({'a': 'absent'}, names).value, '1');
    expect(attendanceTrend(marked: 100, away: 8, lastMarked: 50, lastAway: 5).value, '92%');
    expect(attendanceTrend(marked: 0, away: 0).value, isNull);
  });

  test('Results cards use the exam marked last', () {
    Map<String, dynamic> r(String id, String exam, String subject, num? marks, String at) => {'student_id': id, 'exam': exam, 'subject': subject, 'marks': marks, 'max_marks': 100, 'updated_at': at};
    final rows = [r('a', 'UT1', 'Hindi', 80, '1'), r('a', 'SA1', 'Hindi', 60, '2'), r('b', 'SA1', 'Maths', 30, '2'), r('c', 'SA1', 'Maths', 90, '2'), r('c', 'SA1', 'Hindi', null, '3')];
    final c = classMarks(rows, const {'a': '4', 'b': '5', 'c': '4'});
    expect('${c.value} ${c.text}', '60% average in SA1');
    expect(lines(c), ['Highest: 4|75%', 'Lowest: 5|30%']);
    expect(subjectMarks(rows).value, '60%');
    expect(lines(needSupport(rows, names)), ['Bir|30%', 'Asha|60%']);
    expect(needSupport([], names).value, isNull);
  });

  test('Class fees and latest payments', () {
    final x = classFees([{'class': '4', 'billed': 100, 'collected': 90}, {'class': '5', 'billed': 100, 'collected': 20}, {'class': '6', 'billed': 0, 'collected': 0}], (c) => 'Grade $c');
    expect('${x.value} ${x.text}', '20% collected in Grade 5, the lowest class');
    expect(latestPayments([{'id': 1, 'amount': 5, 'student': {'name': 'Asha'}}], money).text, 'from Asha, the latest payment');
  });

  test('Parent cards', () {
    expect(lines(tomorrow(periods: 6, homework: ['Maths', 'Maths'])), ['Homework due|Maths']);
    expect(tomorrow(periods: 6, closed: 'Sunday').text, 'No school tomorrow: Sunday');
    expect(tomorrow(periods: 0).text, 'Nothing set for tomorrow');
    final q = requestStatus([{'kind': 'leave', 'subject': 'Leave', 'status': 'open'}, {'kind': 'certificate', 'subject': 'TC', 'status': 'rejected'}, {'kind': 'leave', 'subject': 'x', 'status': 'cancelled'}]);
    expect(q.value, '1');
    expect(lines(q), ['Leave|Waiting', 'TC|Declined']);
    expect(requestStatus([{'kind': 'leave', 'subject': 'Leave', 'status': 'approved'}]).text, 'No requests waiting');
    expect(familyFees([(id: 'a', name: 'Asha'), (id: 'b', name: 'Bir')], [{'student_id': 'a', 'balance': 5, 'due_date': '2026-12-01'}, {'student_id': 'b', 'balance': 7, 'due_date': '2027-01-01'}], '2026-12-22', money).value, '₹5');
  });

  test('The charts', () {
    final day = DateTime(2026, 12, 22); // a Tuesday
    final born = birthdays(const [(id: 'a', name: 'Asha', dob: '2016-12-22'), (id: 'b', name: 'Bir', dob: '2015-12-24')], day);
    expect((born.today, born.text), (true, 'Birthday today'));
    expect(born.lead, ['a']);
    expect(born.soon, [(id: 'b', day: 'Thu')]);
    final next = birthdays(const [(id: 'c', name: 'Cyrus', dob: '2016-12-24'), (id: 'b', name: 'Bir', dob: '2015-12-24')], day);
    expect((next.today, next.text), (false, '2 birthdays on Thursday'));
    expect(next.lead, ['b', 'c']);
    expect(birthdays(const [(id: 'n', name: 'No date', dob: null)], day).text, 'No birthdays in the next 7 days');
    final hw = homeworkDue(const [(due: '2026-12-23', label: 'Maths', klass: '4')], day);
    expect(hw.value, '1');
    expect((hw.art as BarsArt).values[1], 1);
    final papers = papersPending(const [(label: 'Maths', entered: 5, total: 20), (label: 'Hindi', entered: 15, total: 20)]);
    expect((papers.art as RingArt).share, 0.5);
    expect(papers.rows.first.share, 0.25);
    expect(papersPending(const []).art, isA<DoneArt>());
    final gone = missing({'Photo': 5, 'Phone': 10, 'Birth': 0}, 10, 'missing', 'Complete');
    expect(gone.value, '15');
    expect(gone.rows.first.label, 'Phone');
    expect((gone.art as RingArt).share, 0.5);
    expect(lines(paidToday([('UPI', 300), ('Cash', 100)], money)), ['Cash|₹100']);
    expect((staffIn(2, 4).art as RingArt).tone, Tone.mid);
    expect(absentToday({'a': 'absent', 'b': 'present'}, names).text, 'absent of 2 marked today');
  });
}
