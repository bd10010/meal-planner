import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/reminders/meal_reminders.dart';

void main() {
  final tue = Day(2026, 12, 22);
  final wed = tue.add(1);
  final morning = DateTime(2026, 12, 22, 9);

  MealTime usual(Day d, MealSlot s) =>
      MealTime(minutes: defaultMealMinutes[s]!);

  ReminderDish chili({
    Day? day,
    MealSlot slot = MealSlot.dinner,
    int? total = 45,
    int? prep,
    int? lead,
    String? notes,
    String? preheat,
    List<String> thaw = const [],
  }) => ReminderDish(
    mealId: 'm1',
    day: day ?? tue,
    slot: slot,
    title: 'Chili',
    recipeId: 'r1',
    totalMinutes: total,
    prepMinutes: prep,
    leadMinutes: lead,
    prepNotes: notes,
    preheat: preheat,
    thaw: thaw,
  );

  List<MealReminder> of(
    List<ReminderDish> dishes, {
    MealTime Function(Day, MealSlot)? time,
    DateTime? now,
  }) =>
      mealReminders(dishes: dishes, timeOf: time ?? usual, now: now ?? morning);

  test('clockText', () {
    expect(clockText(18 * 60 + 30), '6:30 pm');
    expect(clockText(8 * 60), '8:00 am');
    expect(clockText(12 * 60 + 5), '12:05 pm');
    expect(clockText(0), '12:00 am');
  });

  group('start cooking', () {
    test('eat at the usual 6:30 pm: 45 min → start 5:45, reminded 5:35', () {
      final r = of([chili()]).single;
      expect(r.kind, ReminderKind.start);
      expect(r.at, DateTime(2026, 12, 22, 17, 35));
      expect(r.title, 'Start Chili in 10 min');
      expect(r.body, '45 min, to eat at 6:30 pm.');
      expect(r.recipeId, 'r1');
    });

    test('a recipe with no time takes 30 min', () {
      expect(
        of([chili(total: null)]).single.at,
        DateTime(2026, 12, 22, 17, 50),
      );
    });

    test('start at a time of its own', () {
      final r = of(
        [chili()],
        time: (_, _) =>
            const MealTime(kind: MealTimeKind.startAt, minutes: 17 * 60),
      ).single;
      expect(r.at, DateTime(2026, 12, 22, 16, 50));
      expect(r.body, "You planned to start today's dinner at 5:00 pm.");
    });

    test('reminders off: none; already past: none', () {
      expect(
        of([
          chili(),
        ], time: (_, _) => const MealTime(minutes: 1110, remind: false)),
        isEmpty,
      );
      expect(of([chili()], now: DateTime(2026, 12, 22, 17, 40)), isEmpty);
    });

    test('the id stays the same for the same meal and kind', () {
      final a = of([chili()]).single, b = of([chili(total: 90)]).single;
      expect(a.notificationId, b.notificationId);
      expect(a.notificationId, greaterThanOrEqualTo(0x40000000));
    });
  });

  group('preheat', () {
    test('right at the start: said in the start reminder', () {
      final rs = of([chili(prep: 10, preheat: 'Preheat the oven to 425°F')]);
      expect(
        rs.single.body,
        '45 min, to eat at 6:30 pm. First: preheat the oven to 425°F.',
      );
    });

    test('after a long prep: its own reminder, 15 min before the oven', () {
      final rs = of([
        chili(total: 90, prep: 40, preheat: 'Preheat the oven to 400°F'),
      ]);
      expect(rs.map((r) => r.kind), [ReminderKind.start, ReminderKind.preheat]);
      // Start 5:00 pm; the oven at 5:40; preheat at 5:25.
      expect(rs.last.at, DateTime(2026, 12, 22, 17, 25));
      expect(rs.last.title, 'Preheat for Chili');
      expect(rs.last.body, 'Preheat the oven to 400°F.');
      expect(rs.first.body, '1 h 30 min, to eat at 6:30 pm.');
    });

    test('preheatIn finds the sentence', () {
      expect(
        preheatIn([
          'Chop the onions.',
          'preheat oven to 425°F, and line a tray. Then roast.',
        ]),
        'Preheat oven to 425°F',
      );
      expect(preheatIn(['Pre-heat the grill; oil it']), 'Pre-heat the grill');
      expect(preheatIn(['Heat oil in a pan.']), isNull);
    });
  });

  group('prep ahead', () {
    test('2 h before the start, with the recipe\'s note', () {
      final rs = of([chili(lead: 120, notes: 'Marinate the chicken.')]);
      final p = rs.firstWhere((r) => r.kind == ReminderKind.prepAhead);
      expect(p.at, DateTime(2026, 12, 22, 15, 45));
      expect(p.title, 'Prep ahead for Chili');
      expect(p.body, "Marinate the chicken. For today's dinner.");
    });

    test('at night it moves to 9 pm the evening before', () {
      // Wednesday's dinner starts 5:45 pm; 12 h before is 5:45 am.
      final p = of([
        chili(day: wed, lead: 12 * 60),
      ]).firstWhere((r) => r.kind == ReminderKind.prepAhead);
      expect(p.at, DateTime(2026, 12, 22, 21));
      expect(p.body, "It needs 12 h ahead. For tomorrow's dinner.");
      // 22:30 the same evening also moves to 9 pm that evening.
      final q = of([
        chili(day: wed, slot: MealSlot.breakfast, total: 10, lead: 9 * 60 + 20),
      ]).firstWhere((r) => r.kind == ReminderKind.prepAhead);
      // Start 7:50 am; 9 h 20 min before is 10:30 pm on Tuesday.
      expect(q.at, DateTime(2026, 12, 22, 21));
    });
  });

  test('thaw at 8 pm the evening before', () {
    final t = of([
      chili(day: wed, thaw: ['the chicken thighs', 'the bacon']),
    ]).firstWhere((r) => r.kind == ReminderKind.thaw);
    expect(t.at, DateTime(2026, 12, 22, 20));
    expect(t.title, "Thaw for tomorrow's dinner");
    expect(
      t.body,
      'Move the chicken thighs and the bacon from the freezer to the fridge '
      'for Chili.',
    );
  });

  test('in time order', () {
    final rs = of([
      chili(day: wed, thaw: ['the salmon']),
      chili(slot: MealSlot.lunch),
    ]);
    expect(
      [for (final r in rs) r.at],
      [
        DateTime(2026, 12, 22, 11, 35),
        DateTime(2026, 12, 22, 20),
        DateTime(2026, 12, 23, 17, 35),
      ],
    );
  });

  test('how long a meal takes: its longest dish, 30 min when unsaid', () {
    expect(cookMinutesOf([chili(total: 20)]), 20);
    expect(cookMinutesOf([chili(total: 20), chili(total: 45)]), 45);
    expect(
      cookMinutesOf([chili(total: 20), chili(total: null)]),
      usualCookMinutes,
    );
    expect(cookMinutesOf([chili(total: 5)]), 5);
    expect(cookMinutesOf(const []), usualCookMinutes);
  });
}
