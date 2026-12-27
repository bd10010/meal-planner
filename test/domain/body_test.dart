import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/body/series.dart';
import 'package:meal_planner/domain/body/targets.dart';
import 'package:meal_planner/domain/body/trend.dart';
import 'package:meal_planner/domain/body/weight.dart';
import 'package:meal_planner/domain/planner/day.dart';

void main() {
  group('typed weights (D-102)', () {
    test('a number in the unit set, or with its own unit', () {
      const lb = WeightUnit.lb;
      expect(parseWeight('172.4', lb), 78199);
      expect(parseWeight(' 172,4 ', lb), 78199);
      expect(parseWeight('172.4 lbs', lb), 78199);
      expect(parseWeight('172.4lb', WeightUnit.kg), 78199);
      expect(parseWeight('78 kg', lb), 78000);
      expect(parseWeight('78.2', WeightUnit.kg), 78200);
      expect(parseWeight('78 KILOS', lb), 78000);
    });

    test('anything else is not a weight', () {
      for (final t in ['', 'abc', '1724', '172.4.5', '172 4', 'kg', '-80']) {
        expect(parseWeight(t, WeightUnit.lb), isNull, reason: t);
      }
      // Too light or too heavy to be a person: a typo.
      expect(parseWeight('12', WeightUnit.lb), isNull);
      expect(parseWeight('800', WeightUnit.lb), isNull);
      expect(parseWeight('25', WeightUnit.kg), 25000);
      expect(parseWeight('24.9', WeightUnit.kg), isNull);
      expect(parseWeight('350', WeightUnit.kg), 350000);
      expect(parseWeight('351', WeightUnit.kg), isNull);
    });

    test('shown to one decimal in the unit', () {
      expect(weightText(78199, WeightUnit.lb), '172.4 lb');
      expect(weightText(78199, WeightUnit.kg), '78.2 kg');
      expect(weightNumber(80000, WeightUnit.kg), '80.0');
      expect(WeightUnit.byName('kg'), WeightUnit.kg);
      expect(WeightUnit.byName(null), WeightUnit.lb);
      expect(WeightUnit.byName('stone'), WeightUnit.lb);
    });
  });

  group('the weigh-in reminder', () {
    test('at the time each day; none today once it has passed', () {
      final at = weighInTimes(
        minutes: 450,
        now: DateTime(2026, 12, 20, 8),
        weighedToday: false,
      );
      expect(at, hasLength(weighInDays - 1));
      expect(at.first, DateTime(2026, 12, 21, 7, 30));
      expect(at.last, DateTime(2027, 1, 2, 7, 30));
    });

    test('today, unless today already has a weigh-in', () {
      final now = DateTime(2026, 12, 20, 7);
      expect(
        weighInTimes(minutes: 450, now: now, weighedToday: false).first,
        DateTime(2026, 12, 20, 7, 30),
      );
      expect(
        weighInTimes(minutes: 450, now: now, weighedToday: true).first,
        DateTime(2026, 12, 21, 7, 30),
      );
    });

    test('ids of their own, one a day', () {
      final a = weighInNotificationId(Day(2026, 12, 20));
      final b = weighInNotificationId(Day(2026, 12, 21));
      expect(b, a + 1);
      expect(a, greaterThan(0x02000000));
      expect(weighInNotificationId(Day(2100, 1, 1)), lessThan(0x04000000));
    });
  });

  group('the trend', () {
    test('each day pulls it a tenth of the way; a gap pulls more', () {
      final d = Day(2026, 12, 1);
      final t = weightTrend([
        WeighIn(d.add(1), 81000),
        WeighIn(d, 80000),
        WeighIn(d.add(4), 81000),
      ]);
      expect([for (final p in t) p.day], [d, d.add(1), d.add(4)]);
      expect(t[0].trend, 80000);
      expect(t[1].trend, closeTo(80100, 0.001));
      // Three days: 1 − 0.9³ = 0.271 of the way from 80100 to 81000.
      expect(t[2].trend, closeTo(80100 + 0.271 * 900, 0.001));
      expect(weightTrend([]), isEmpty);
    });

    test('the change a week: a line through the last 4 weeks', () {
      final today = Day(2026, 12, 20);
      // 100 g a day lighter for two weeks, with an old weigh-in that
      // doesn't count.
      final ws = [
        WeighIn(today.add(-60), 60000),
        for (var i = 0; i < 14; i++)
          WeighIn(today.add(-13 + i), 80000 - 100 * i),
      ];
      final c = weeklyChange(ws, today)!;
      expect(c.gramsPerWeek, closeTo(-700, 0.001));
      expect(c.weeks, 2);
      expect(
        weeklyChangeText(c, WeightUnit.lb),
        '−1.5 lb a week over the last 2 weeks',
      );
      expect(
        weeklyChangeText(c, WeightUnit.kg),
        '−0.7 kg a week over the last 2 weeks',
      );
      expect(
        weeklyChangeText(const WeeklyChange(300, 4), WeightUnit.kg),
        '+0.3 kg a week over the last 4 weeks',
      );
      expect(
        weeklyChangeText(const WeeklyChange(-44, 1), WeightUnit.lb),
        'Steady over the last week',
      );
    });

    test('no change a week from too little', () {
      final today = Day(2026, 12, 20);
      // Two weigh-ins.
      expect(
        weeklyChange([
          WeighIn(today, 80000),
          WeighIn(today.add(-10), 81000),
        ], today),
        isNull,
      );
      // Three, but six days apart.
      expect(
        weeklyChange([
          WeighIn(today, 80000),
          WeighIn(today.add(-3), 80500),
          WeighIn(today.add(-6), 81000),
        ], today),
        isNull,
      );
      // Seven days apart is enough.
      expect(
        weeklyChange([
          WeighIn(today, 80000),
          WeighIn(today.add(-3), 80500),
          WeighIn(today.add(-7), 81000),
        ], today)?.weeks,
        1,
      );
      // Weigh-ins after today don't count.
      expect(
        weeklyChange([
          WeighIn(today.add(1), 80000),
          WeighIn(today.add(-3), 80500),
          WeighIn(today.add(-7), 81000),
        ], today),
        isNull,
      );
    });
  });

  group('targets (Mifflin–St Jeor)', () {
    const man = BodyProfile(
      heightCm: 180,
      birthYear: 2000,
      sex: Sex.male,
      activity: Activity.sitting,
      goal: Goal.keep,
    );

    test('worked out, rounded, and the goal added', () {
      // 10 × 80 + 6.25 × 180 − 5 × 26 + 5 = 1,800 at rest; × 1.2 = 2,160.
      // Fat: 30% of 2,150 = 645 kcal = 71.7 g → 70. Carbs: (2,150 − 4 × 95
      // − 9 × 70) / 4 = 285.
      expect(
        targetsFor(man, kg: 80, year: 2026),
        const Targets(
          kcal: 2150,
          protein: 95,
          fat: 70,
          carbs: 285,
          worked: true,
        ),
      );
      // Fat: 30% of 1,650 / 9 = 55. Carbs: (1,650 − 520 − 495) / 4 = 158.75
      // → 160.
      expect(
        targetsFor(man.copyWith(goal: Goal.lose), kg: 80, year: 2026),
        const Targets(
          kcal: 1650,
          protein: 130,
          fat: 55,
          carbs: 160,
          worked: true,
        ),
      );
      expect(
        targetsFor(man.copyWith(goal: Goal.gain), kg: 80, year: 2026)?.kcal,
        2450,
      );
      expect(
        targetsFor(
          man.copyWith(activity: Activity.active),
          kg: 80,
          year: 2026,
        )?.kcal,
        3100,
      );
    });

    test('never below the floor', () {
      const woman = BodyProfile(
        heightCm: 160,
        birthYear: 1996,
        sex: Sex.female,
        activity: Activity.sitting,
        goal: Goal.lose,
      );
      // 1,239 at rest × 1.2 − 500 = 987: under 1,200.
      expect(targetsFor(woman, kg: 55, year: 2026)?.kcal, 1200);
      expect(floorKcal(Sex.male), 1500);
    });

    test('nothing to go on: none; the owner\'s own numbers win', () {
      expect(targetsFor(null, kg: 80, year: 2026), isNull);
      expect(targetsFor(man, year: 2026), isNull);
      expect(
        targetsFor(man.copyWith(sex: () => null), kg: 80, year: 2026),
        isNull,
      );
      expect(
        targetsFor(const BodyProfile(ownKcal: 2000), year: 2026),
        const Targets(kcal: 2000, worked: false),
      );
      // Fat or carbs alone are the owner's own too; a blank one has none.
      expect(
        targetsFor(man.copyWith(ownCarbs: () => 200), kg: 80, year: 2026),
        const Targets(carbs: 200, worked: false),
      );
      expect(const BodyProfile(ownFat: 60).hasOwn, isTrue);
      expect(man.copyWith(ownFat: () => 60, ownKcal: () => 1).withoutOwn, man);
    });

    test('carbs never below nothing', () {
      // A huge protein share can't make carbs negative: 1,464 at rest
      // × 1.2 − 500 = 1,250 kcal; 240 g protein (960 kcal) and 40 g fat
      // (360 kcal) leave −17.5 g of carbs.
      const odd = BodyProfile(
        heightCm: 100,
        birthYear: 1926,
        sex: Sex.female,
        activity: Activity.sitting,
        goal: Goal.lose,
      );
      final t = targetsFor(odd, kg: 150, year: 2026)!;
      expect((t.kcal, t.protein, t.fat), (1250, 240, 40));
      expect(t.carbs, 0);
    });

    test('kept as JSON; heights in feet and inches', () {
      final p = man.copyWith(
        ownProtein: () => 140,
        ownFat: () => 60,
        ownCarbs: () => 250,
        goal: Goal.gain,
      );
      expect(BodyProfile.fromJson(p.toJson()), p);
      // Saved before fat and carbs existed (D-103): none of them.
      expect(
        BodyProfile.fromJson(const {'ownKcal': 2000}),
        const BodyProfile(ownKcal: 2000),
      );
      expect(BodyProfile.fromJson(const {}), const BodyProfile());
      expect(cmOf(5, 11), closeTo(180.34, 0.001));
      expect(feetInchesOf(180), (5, 11));
      expect(feetInchesOf(152.4), (5, 0));
    });
  });

  group('the graphs\' points (D-103)', () {
    // Mon 21 Dec 2026.
    final today = Day(2026, 12, 21);

    test('the spans end today', () {
      expect(GraphRange.week.from(today), Day(2026, 12, 15));
      expect(GraphRange.month.from(today), Day(2026, 11, 22));
      expect(GraphRange.year.from(today), Day(2025, 12, 22));
      expect(weekStart(today), Day(2026, 12, 20));
      expect(weekStart(Day(2026, 12, 20)), Day(2026, 12, 20));
    });

    test('a point a day, broken where a day has nothing', () {
      final values = {
        Day(2026, 12, 14): 1900.0, // before the week: left out
        Day(2026, 12, 16): 2000.0,
        Day(2026, 12, 17): 2200.0,
        Day(2026, 12, 19): 1800.0, // the 18th has nothing
        Day(2026, 12, 22): 9999.0, // after today: left out
      };
      final points = seriesPoints(
        values,
        from: GraphRange.week.from(today),
        to: today,
        weekly: false,
      );
      expect(
        [for (final p in points) (p.day.day, p.value, p.gapBefore)],
        [(16, 2000.0, false), (17, 2200.0, false), (19, 1800.0, true)],
      );
      expect(points.first.first, points.first.day);
      expect(points.first.count, 1);
      expect(
        averageOver(values, from: GraphRange.week.from(today), to: today),
        2000,
      );
      expect(averageOver(const {}, from: today, to: today), isNull);
    });

    test('a point a week: its days\' average, in the middle of its days', () {
      final from = Day(2026, 11, 26); // a Thursday
      final values = {
        Day(2026, 11, 27): 2000.0, // week of Sun 22 Nov, 26–28 on the chart
        Day(2026, 11, 28): 2400.0,
        Day(2026, 12, 1): 1800.0, // week of Sun 29 Nov
        // the week of Sun 6 Dec has nothing
        Day(2026, 12, 15): 2100.0, // week of Sun 13 Dec
        Day(2026, 12, 21): 1900.0, // week of Sun 20 Dec, 20–21 on the chart
      };
      final points = seriesPoints(values, from: from, to: today, weekly: true);
      expect(points, [
        SeriesPoint(
          day: Day(2026, 11, 27),
          first: from,
          last: Day(2026, 11, 28),
          value: 2200,
          count: 2,
        ),
        SeriesPoint(
          day: Day(2026, 12, 2),
          first: Day(2026, 11, 29),
          last: Day(2026, 12, 5),
          value: 1800,
          count: 1,
        ),
        SeriesPoint(
          day: Day(2026, 12, 16),
          first: Day(2026, 12, 13),
          last: Day(2026, 12, 19),
          value: 2100,
          count: 1,
          gapBefore: true,
        ),
        SeriesPoint(
          day: Day(2026, 12, 20),
          first: Day(2026, 12, 20),
          last: today,
          value: 1900,
          count: 1,
        ),
      ]);
    });
  });
}
