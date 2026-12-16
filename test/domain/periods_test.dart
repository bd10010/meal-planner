import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/periods.dart';

/// Tuesday 15 December 2026.
final tue15 = Day(2026, 12, 15);

Day dec(int day) => Day(2026, 12, day);

ShoppingPeriod period(String id, int from, int to) =>
    ShoppingPeriod(id, dec(from), dec(to));

PlanPeriod span(int from, int to) => PlanPeriod(dec(from), dec(to));

void main() {
  test('a period: its days, length and shopping day (its first)', () {
    final p = period('a', 20, 26);
    expect(p.length, 7);
    expect(p.days.first, dec(20));
    expect(p.days.last, dec(26));
    expect(p.shoppingDay, dec(20));
    expect(p.contains(dec(20)), isTrue);
    expect(p.contains(dec(26)), isTrue);
    expect(p.contains(dec(27)), isFalse);
    expect(p.range, span(20, 26));
    expect(ShoppingPeriod('x', dec(3), dec(3)).length, 1);
  });

  test('overlapping: the first period sharing a day, except the one being '
      'changed', () {
    final periods = [period('b', 20, 26), period('a', 13, 19)];
    expect(overlapping(periods, dec(27), dec(30)), isNull);
    expect(overlapping(periods, dec(26), dec(30))?.id, 'b');
    expect(overlapping(periods, dec(10), dec(13))?.id, 'a');
    // Both: the earlier one is named.
    expect(overlapping(periods, dec(18), dec(21))?.id, 'a');
    // Inside one.
    expect(overlapping(periods, dec(22), dec(22))?.id, 'b');
    // Around one.
    expect(overlapping(periods, dec(1), dec(31))?.id, 'a');
    // Changing b's dates: b itself doesn't count.
    expect(overlapping(periods, dec(20), dec(28), exceptId: 'b'), isNull);
    expect(overlapping(periods, dec(19), dec(28), exceptId: 'b')?.id, 'a');
  });

  test('a new period starts after the last one, or today, for a week', () {
    expect(defaultNewPeriod(const [], tue15), span(15, 21));
    expect(defaultNewPeriod([period('a', 13, 19)], tue15), span(20, 26));
    expect(
      defaultNewPeriod([period('b', 20, 26), period('a', 13, 19)], tue15),
      PlanPeriod(dec(27), Day(2027, 1, 2)),
    );
    // The last one ended before today: start today.
    expect(defaultNewPeriod([period('a', 1, 10)], tue15), span(15, 21));
    // Ended yesterday: today.
    expect(defaultNewPeriod([period('a', 8, 14)], tue15), span(15, 21));
    // Ends today: tomorrow.
    expect(defaultNewPeriod([period('a', 9, 15)], tue15), span(16, 22));
  });

  test('around today: the period under way and the next one', () {
    final periods = [
      period('c', 27, 30),
      period('a', 13, 19),
      period('b', 20, 26),
    ];
    var around = periodsAround(periods, tue15);
    expect(around.current?.id, 'a');
    expect(around.next?.id, 'b');

    // On a period's first day it's the current one.
    around = periodsAround(periods, dec(20));
    expect(around.current?.id, 'b');
    expect(around.next?.id, 'c');

    // In a gap: none under way.
    around = periodsAround([period('a', 1, 10), period('b', 20, 26)], tue15);
    expect(around.current, isNull);
    expect(around.next?.id, 'b');

    around = periodsAround(periods, dec(31));
    expect(around.current, isNull);
    expect(around.next, isNull);
  });

  test('the period shown: today\'s, else the next, else the last', () {
    final periods = [period('a', 1, 5), period('b', 8, 12)];
    expect(periodShown(const [], tue15), isNull);
    expect(periodShown(periods, dec(3))?.id, 'a');
    expect(periodShown(periods, dec(6))?.id, 'b');
    expect(periodShown(periods, tue15)?.id, 'b');
    expect(
      periodShown([period('a', 1, 5), period('c', 20, 21)], tue15)?.id,
      'c',
    );
  });

  test('gaps: the days of a range no period covers', () {
    expect(gapsIn(const [], span(15, 20)), [span(15, 20)]);
    expect(gapsIn([period('a', 13, 22)], span(15, 20)), isEmpty);
    expect(gapsIn([period('a', 13, 16)], span(15, 20)), [span(17, 20)]);
    expect(gapsIn([period('a', 18, 25)], span(15, 20)), [span(15, 17)]);
    expect(gapsIn([period('a', 17, 18)], span(15, 20)), [
      span(15, 16),
      span(19, 20),
    ]);
  });

  group('periods from what was planned before (the v4 upgrade)', () {
    const sunday = DateTime.sunday;

    test('a saved plan is a period; overlapping plans merge, adjacent ones '
        'don\'t', () {
      expect(
        periodsFromHistory(
          plans: [span(15, 20), span(17, 20), span(21, 27), span(15, 20)],
          days: const [],
          shoppingWeekday: sunday,
        ),
        [span(15, 20), span(21, 27)],
      );
    });

    test('meals no plan covers get the weekly trip they were on (shop '
        'Sunday: Monday to Sunday)', () {
      expect(
        periodsFromHistory(
          plans: const [],
          days: [dec(15), dec(17), dec(21), dec(27)],
          shoppingWeekday: sunday,
        ),
        [span(14, 20), span(21, 27)],
      );
      // A Saturday shop: Sunday to Saturday.
      expect(
        periodsFromHistory(
          plans: const [],
          days: [dec(15)],
          shoppingWeekday: DateTime.saturday,
        ),
        [span(13, 19)],
      );
    });

    test('a weekly trip is cut short where it meets a plan', () {
      // The plan for the rest of the week starts Tuesday 15; a meal on
      // Monday 14 keeps the trip's Monday, and one on Monday 21 gets next
      // week.
      expect(
        periodsFromHistory(
          plans: [span(15, 20)],
          days: [dec(14), dec(16), dec(21)],
          shoppingWeekday: sunday,
        ),
        [span(14, 14), span(15, 20), span(21, 27)],
      );
      // A plan in the middle of a week splits its trip in two.
      expect(
        periodsFromHistory(
          plans: [span(23, 24)],
          days: [dec(21), dec(22), dec(26)],
          shoppingWeekday: sunday,
        ),
        [span(21, 22), span(23, 24), span(25, 27)],
      );
    });
  });
}
