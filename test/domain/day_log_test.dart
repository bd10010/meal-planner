import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/log/day_log.dart';
import 'package:meal_planner/domain/log/typed_food.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

void main() {
  final today = Day(2026, 12, 22);
  final yesterday = today.add(-1);
  final tomorrow = today.add(1);
  const chili = FoodNumbers(
    kcal: 600,
    protein: 40,
    fat: 20,
    carbs: 60,
    cents: 250,
  );

  PlanFood meal(
    String id,
    Day day, {
    MealSlot slot = MealSlot.dinner,
    MealStatus status = MealStatus.planned,
    MealMode mode = MealMode.cook,
    FoodNumbers numbers = chili,
    int position = 0,
  }) => PlanFood(
    mealId: id,
    day: day,
    slot: slot,
    position: position,
    title: 'Chili $id',
    recipeId: 'r$id',
    mode: mode,
    status: status,
    perServing: numbers,
  );

  Map<Day, DayLog> logs(
    List<PlanFood> meals, [
    List<LoggedFood> logged = const [],
  ]) => buildDayLogs(
    days: [yesterday, today, tomorrow],
    today: today,
    meals: meals,
    logged: logged,
  );

  group('FoodNumbers', () {
    test('times and plus; missing on both sides stays missing', () {
      const a = FoodNumbers(kcal: 100, protein: 10);
      const b = FoodNumbers(kcal: 50, cents: 30);
      expect(a * 2, const FoodNumbers(kcal: 200, protein: 20));
      expect(a + b, const FoodNumbers(kcal: 150, protein: 10, cents: 30));
      expect((a + b).fat, isNull);
      expect(FoodNumbers.none.isEmpty, isTrue);
      expect(b.isEmpty, isFalse);
    });
  });

  group('the plan is the log', () {
    test('a planned meal counts as eaten on its day and before, '
        'planned after', () {
      final l = logs([
        meal('1', yesterday),
        meal('2', today),
        meal('3', tomorrow),
      ]);
      expect(l[yesterday]!.entries.single.state, EntryState.eaten);
      expect(l[today]!.entries.single.state, EntryState.eaten);
      expect(l[tomorrow]!.entries.single.state, EntryState.planned);
      expect(l[yesterday]!.total, chili);
      expect(l[tomorrow]!.future, isTrue);
      expect(l[tomorrow]!.total, chili, reason: 'a day to come: planned');
    });

    test('skipped counts for nothing; Skip meals are not food', () {
      final l = logs([
        meal('1', yesterday, status: MealStatus.skipped),
        meal('2', yesterday, slot: MealSlot.lunch, mode: MealMode.skip),
        meal('3', yesterday, slot: MealSlot.breakfast),
      ]);
      final day = l[yesterday]!;
      expect(day.entries.map((e) => e.mealId), ['3', '1']);
      expect(day.entries.last.state, EntryState.skipped);
      expect(day.total, chili);
      expect(day.counted, 1);
    });

    test('a row for the meal gives its amount and its numbers as kept', () {
      final l = logs(
        [meal('1', yesterday)],
        [
          LoggedFood(
            id: 'x',
            day: yesterday,
            slot: MealSlot.dinner,
            mealId: '1',
            name: 'Chili 1',
            servings: 0.5,
            perServing: const FoodNumbers(kcal: 500, protein: 30),
            estimated: false,
          ),
        ],
      );
      final e = l[yesterday]!.entries.single;
      expect(e.servings, 0.5);
      expect(e.logId, 'x');
      expect(e.estimated, isFalse);
      expect(l[yesterday]!.total, const FoodNumbers(kcal: 250, protein: 15));
    });

    test('a row whose meal is gone counts for nothing', () {
      final l = logs([], [
        LoggedFood(
          id: 'x',
          day: yesterday,
          slot: MealSlot.dinner,
          mealId: 'deleted',
          name: 'Chili',
          perServing: chili,
        ),
      ]);
      expect(l[yesterday]!.isEmpty, isTrue);
    });

    test('a meal moved since it was kept shows on its new day', () {
      final l = logs(
        [meal('1', today)],
        [
          LoggedFood(
            id: 'x',
            day: yesterday,
            slot: MealSlot.dinner,
            mealId: '1',
            name: 'Chili 1',
            perServing: chili,
          ),
        ],
      );
      expect(l[yesterday]!.isEmpty, isTrue);
      expect(l[today]!.entries.single.logId, 'x');
    });
  });

  group('food off the plan', () {
    test('adds to the day after the meal\'s planned dishes, in order', () {
      final l = logs(
        [meal('1', yesterday, slot: MealSlot.snack)],
        [
          LoggedFood(
            id: 'a',
            day: yesterday,
            slot: MealSlot.snack,
            name: '1 apple',
            perServing: const FoodNumbers(kcal: 95),
          ),
          LoggedFood(
            id: 'b',
            day: yesterday,
            slot: MealSlot.breakfast,
            name: 'Coffee',
          ),
          LoggedFood(
            id: 'c',
            day: yesterday,
            slot: MealSlot.snack,
            name: 'Chips',
            servings: 2,
            perServing: const FoodNumbers(kcal: 150),
          ),
        ],
      );
      final day = l[yesterday]!;
      expect(day.entries.map((e) => e.title), [
        'Coffee',
        'Chili 1',
        '1 apple',
        'Chips',
      ]);
      expect(day.total.kcal, 600 + 95 + 300);
      expect(day.missingCalories, 1, reason: 'the coffee has none');
      expect(day.inSlot(MealSlot.snack).length, 3);
    });

    test('food logged for a day to come is planned', () {
      final l = logs([], [
        LoggedFood(
          id: 'a',
          day: tomorrow,
          slot: MealSlot.lunch,
          name: 'Dining hall',
          perServing: const FoodNumbers(kcal: 800),
        ),
      ]);
      expect(l[tomorrow]!.entries.single.state, EntryState.planned);
      expect(l[tomorrow]!.total.kcal, 800);
      expect(l[today]!.isEmpty, isTrue);
    });
  });

  test('servingsText', () {
    expect(servingsText(1), '1 serving');
    expect(servingsText(0.5), '½ serving');
    expect(servingsText(1.5), '1½ servings');
    expect(servingsText(2), '2 servings');
  });

  group('monthGrid', () {
    test('whole weeks from Sunday', () {
      final dec = monthGrid(2026, 12);
      // 1 Dec 2026 is a Tuesday; 31 Dec a Thursday.
      expect(dec.first, Day(2026, 11, 29));
      expect(dec.last, Day(2027, 1, 2));
      expect(dec.length, 35);
      expect(dec.first.weekday, DateTime.sunday);
    });

    test('a month starting on Sunday starts there; February 2026', () {
      final feb = monthGrid(2026, 2);
      expect(feb.first, Day(2026, 2, 1));
      expect(feb.last, Day(2026, 2, 28));
      expect(feb.length, 28);
    });

    test('January wraps the year', () {
      final jan = monthGrid(2027, 1);
      expect(jan.first, Day(2026, 12, 27));
      expect(jan.last, Day(2027, 2, 6));
    });
  });

  group('readTypedFood', () {
    test('an amount, a unit, or none (one)', () {
      final apple = readTypedFood('1 apple')!;
      expect(apple.foodId, 'apple');
      expect(apple.numbers.kcal, greaterThan(50));
      expect(apple.numbers.kcal, lessThan(150));
      expect(readTypedFood('apple')!.numbers, apple.numbers);
      expect(
        readTypedFood('2 apples')!.numbers.kcal,
        closeTo(apple.numbers.kcal! * 2, 0.01),
      );
      final milk = readTypedFood('1 cup milk')!;
      expect(milk.foodId, 'whole milk');
      expect(milk.numbers.kcal, inInclusiveRange(120, 170));
      expect(milk.numbers.protein, inInclusiveRange(6, 10));
    });

    test('nothing for food it does not know', () {
      expect(readTypedFood('Chipotle bowl'), isNull);
      expect(readTypedFood(''), isNull);
    });
  });
}
