import 'package:flutter_test/flutter_test.dart';
import 'package:godview/parent/parent_home.dart';
import 'package:godview/data/models.dart';
import 'package:godview/push.dart';

void main() {
  test('Family agenda includes active events and only parent-visible updates', () {
    final opened = <String>[];
    final rows = parentAgenda(
      today: '2026-12-22',
      homework: [
        {'subject': 'Maths', 'due_date': '2026-12-23'},
        {'subject': 'Past', 'due_date': '2026-12-19'},
        {'subject': 'Undated'},
      ],
      exams: [
        {'subject': 'Science', 'exam_date': '2026-12-24'},
      ],
      events: [
        {'title': 'Sports', 'starts_on': '2026-12-20', 'ends_on': '2026-12-22'},
        {'title': 'Staff', 'starts_on': '2026-12-24', 'for_parents': false},
      ],
      notices: [
        Notice({'title': 'Break', 'event_on': '2026-12-25'}),
        Notice({'title': 'Private', 'event_on': '2026-12-25', 'for_parents': false}),
      ],
      open: opened.add,
    );
    expect(rows.map((r) => r.title), ['Sports', 'Maths', 'Science', 'Break']);
    for (final row in rows) {
      row.onTap!();
    }
    expect(opened, ['calendar', 'homework', 'datesheet', 'notices']);
    expect(PushTarget.fromUrl('/parent?notice=n&child=b')?.child, 'b');
  });
}
