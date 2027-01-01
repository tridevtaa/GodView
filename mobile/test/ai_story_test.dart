import 'package:flutter_test/flutter_test.dart';
import 'package:godview/data/ai_story.dart';
import 'package:godview/data/models.dart';
import 'package:godview/push.dart';
import 'package:intl/date_symbol_data_local.dart';

// The same checks as the web's frontend/test/aiStory.test.js
DbRow row(String role, Map<String, Object> figures, [DbRow rest = const {}]) => {
  'role': role,
  'figures': [for (final e in figures.entries) e.value is List ? {'k': e.key, 'n': (e.value as List)[0], 'of': (e.value as List)[1]} : {'k': e.key, 'n': e.value}],
  ...rest,
};
List<String> said(DbRow r) => [for (final s in slidesOf(r)) s.words];

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('nothing to see, nothing told', () {
    expect(slidesOf(null), isEmpty);
    expect(slidesOf({'role': 'hr', 'figures': []}), isEmpty);
    expect(slidesOf(row('someone-new', {'a': 1})), isEmpty);
    expect(slidesOf(row('accountant', {'collected': 0, 'overdue': 0, 'clear': [0, 0]}, {'week': []})), isEmpty);
    for (final r in const ['receptionist', 'hr', 'admissions', 'academic', 'transport', 'sales', 'office']) {
      expect(slidesOf(row(r, {'other': 1})), isEmpty, reason: r);
    }
  });

  test('yesterday’s money, else the week’s', () {
    DbRow week(List<num> n) => {'week': [for (final (i, x) in n.indexed) {'day': '2027-01-0${i + 1}', 'n': x}]};
    expect(said(row('accountant', {'clear': [1, 1]}, week([0, 0, 0, 0, 0, 42000, 500]))).first, '₹42,000 came in yesterday');
    expect(said(row('accountant', {'clear': [1, 1]}, week([1000, 0, 0, 0, 0, 0, 500]))).first, '₹1,500 came in this week');
  });

  test('one and many', () {
    final ends = [{'bus': '1', 'paper': 'Permit', 'until': '2027-01-09'}];
    expect(said(row('transport', {'riders': [41, 40], 'buses': [1, 1]}, {'ends': ends, 'ending': 1})).first, '1 bus paper needs renewing');
    expect(said(row('transport', {'riders': [41, 40]}, {'ends': [], 'ending': 0})).first, '41 children for 40 bus seats');
    expect(said(row('receptionist', {'answered': [9, 10]}, {'waiting': 1})).first, '1 parent is waiting for an answer');
    expect(said(row('receptionist', {'answered': [999, 1000]}, {'waiting': 0})).first, '99% of parents hear back within a day');
  });

  test('a figure wins over a count of the same name', () {
    final sales = slidesOf(row('sales', {'families': [248, 248], 'keen': [96, 248], 'registered': [41, 248], 'admitted': [28, 248]}, {'keen': 9, 'called': 24}));
    expect([for (final (_, n) in sales.first.data as List<(String, num)>) n], [248, 96, 41, 28]);
  });

  test('when', () {
    final now = DateTime(2027, 1, 1, 8);
    expect(whenOf('2027-01-01', now), 'today');
    expect(whenOf('2026-12-31', now), 'yesterday');
    expect(whenOf('2026-12-28', now), 'on Monday');
  });

  test('the morning notification asks for the brief', () {
    final to = PushTarget.fromUrl('/?go=ai-employee&brief=1')!;
    expect((to.go, to.brief), ('ai-employee', true));
    expect(PushTarget.fromUrl('/?go=ai-employee')!.brief, isFalse);
  });
}
