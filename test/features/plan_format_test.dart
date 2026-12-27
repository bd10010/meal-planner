import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/log/day_log.dart';
import 'package:meal_planner/domain/planner/aim.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';
import 'package:meal_planner/features/plan/plan_format.dart';

/// Tuesday 15 December 2026.
final today = Day(2026, 12, 15);
Day dec(int d) => Day(2026, 12, d);

const salmon = Perishable('salmon', ShelfLife(1, freezes: true));
const cucumber = Perishable('cucumber', ShelfLife(4));
const frozen = Storage(freeze: [salmon]);
const both = Storage(freeze: [salmon], spoils: [cucumber]);

/// [n] with its no-break spaces as plain ones, to read in a test.
String? plain(String? n) => n?.replaceAll('\u00a0', ' ');

LogEntry dish(
  String title, {
  double? kcal,
  double? protein,
  double? fat,
  double? carbs,
  double? cents,
  double servings = 1,
  EntryState state = EntryState.planned,
}) => LogEntry(
  slot: MealSlot.dinner,
  title: title,
  state: state,
  servings: servings,
  perServing: FoodNumbers(
    kcal: kcal,
    protein: protein,
    fat: fat,
    carbs: carbs,
    cents: cents,
  ),
);

DayLog future(List<LogEntry> entries) =>
    DayLog(dec(16), future: true, entries: entries);

void main() {
  group('dayTotalsText (D-240)', () {
    final stew = dish(
      'Stew',
      kcal: 520,
      protein: 31.4,
      fat: 18,
      carbs: 55,
      cents: 210,
    );

    test('nothing counted: no line', () {
      expect(dayTotalsText(future([]), null), isNull);
      expect(
        dayTotalsText(
          future([dish('Stew', kcal: 500, state: EntryState.skipped)]),
          null,
        ),
        isNull,
      );
    });

    test('the four numbers and the cost; portions counted', () {
      expect(
        plain(
          dayTotalsText(
            future([stew, dish('Toast', kcal: 1480, cents: 190)]),
            null,
          ),
        ),
        '≈ 2,000 kcal · 31 g protein · 18 g fat · 55 g carbs · ≈ \$4.00',
      );
      expect(
        plain(
          dayTotalsText(
            future([
              dish('Stew', kcal: 500, protein: 30, cents: 200, servings: 1.5),
            ]),
            null,
          ),
        ),
        '≈ 750 kcal · 45 g protein · ≈ \$3.00',
      );
    });

    test('against the targets there are; the others alone', () {
      expect(
        plain(
          dayTotalsText(
            future([stew]),
            const PlanTargets(kcal: 2450, protein: 130),
          ),
        ),
        '≈ 520 of 2,450 kcal · 31 of 130 g protein · 18 g fat · 55 g carbs · '
        '≈ \$2.10',
      );
    });

    test('food with no calories or no price is named, never counted as 0', () {
      expect(
        plain(dayTotalsText(future([stew, dish('Banana')]), null)),
        '≈ 520 kcal · 31 g protein · 18 g fat · 55 g carbs · ≈ \$2.10 · '
        'no calories for Banana · no price for Banana',
      );
      expect(
        plain(
          dayTotalsText(
            future([dish('Banana'), dish('Toast'), dish('Toast')]),
            const PlanTargets(kcal: 2000),
          ),
        ),
        'no calories for Banana and Toast',
      );
      expect(
        plain(
          dayTotalsText(
            future([stew, dish('A', kcal: 1), dish('B'), dish('C')]),
            null,
          ),
        ).toString(),
        endsWith('no price for 3 items'),
      );
    });

    test('a day that has come counts what was eaten, not what was planned', () {
      final log = DayLog(
        today,
        future: false,
        entries: [
          dish('Stew', kcal: 500, state: EntryState.eaten),
          dish('Cake', kcal: 300, state: EntryState.skipped),
        ],
      );
      expect(plain(dayTotalsText(log, null)), '≈ 500 kcal');
    });
  });

  group('storageSentences (D-048, D-050)', () {
    test('not bought yet: freeze it when you shop', () {
      expect(storageSentences(frozen, day: dec(18), today: today), [
        'Freeze the salmon when you shop; thaw in the fridge on Thu 17 Dec.',
      ]);
      expect(
        storageSentences(frozen, day: dec(18), today: today, boughtOn: today),
        [
          'Freeze the salmon when you shop; thaw in the fridge on Thu 17 '
              'Dec.',
        ],
      );
      expect(storageSentences(frozen, day: dec(16), today: today), [
        'Freeze the salmon when you shop; thaw in the fridge today.',
      ]);
    });

    test('bought: keep it frozen, thaw it; nothing once the thaw day is '
        'gone', () {
      final mon = dec(14);
      expect(
        storageSentences(frozen, day: dec(18), today: today, boughtOn: mon),
        ['Keep the salmon in the freezer; thaw in the fridge on Thu 17 Dec.'],
      );
      expect(
        storageSentences(frozen, day: dec(16), today: today, boughtOn: mon),
        ['Thaw the salmon in the fridge today.'],
      );
      expect(
        storageSentences(frozen, day: today, today: today, boughtOn: mon),
        isEmpty,
      );
    });

    test('food that may not keep, with its days', () {
      expect(
        storageSentences(both, day: dec(19), today: today).last,
        'The cucumber may not keep until then: about 4 days from the shop.',
      );
    });
  });

  group('storageNote (D-048, D-050)', () {
    final mon = dec(14);
    String? note(Storage s, int day, {Day? boughtOn}) =>
        storageNote(s, day: dec(day), boughtOn: boughtOn ?? mon, today: today);

    test('freeze, frozen, thaw: one line', () {
      expect(note(frozen, 18, boughtOn: today), 'Freeze when you shop');
      expect(note(frozen, 18, boughtOn: dec(21)), 'Freeze when you shop');
      expect(note(frozen, 18), 'Frozen · thaw Thu 17');
      expect(note(frozen, 17), 'Frozen · thaw tomorrow');
      expect(note(frozen, 16), 'Thaw today');
      expect(note(frozen, 15), isNull);
      expect(note(const Storage(), 18), isNull);
    });

    test('food that may not keep gets a line of its own', () {
      expect(note(both, 18), 'Frozen · thaw Thu 17\nCucumber may not keep');
      expect(
        note(const Storage(spoils: [cucumber]), 15),
        'Cucumber may not keep',
      );
    });
  });

  group('describeDay (D-046, D-057, D-062)', () {
    const tags = {'oven': 'oven', 'indian': 'Indian'};
    const titles = {'chili': 'Chili', 'tacos': 'Tacos', 'stew': 'Stew'};
    String day(PlanSettings s, Day d) =>
        describeDay(s, d, tagNames: tags, recipeTitles: titles);

    test("a day's people, Must include and Leave out, its own or the "
        "plan's", () {
      final s = PlanSettings(
        people: 1,
        excludedIngredients: const ['mushrooms'],
        perDay: true,
        dates: {
          dec(21): DayRule.everyMeal(
            people: 2,
            includedRecipeIds: {'tacos', 'chili'},
            leaveOut: LeaveOut(tagIds: {'oven'}, recipeIds: {'stew'}),
          ),
          dec(22): DayRule.everyMeal(meals: {MealSlot.lunch}, people: 1),
          dec(23): DayRule.everyMeal(
            leaveOut: LeaveOut(
              tagIds: {'oven', 'indian'},
              ingredients: ['kale', 'tofu'],
            ),
          ),
        },
      );
      expect(
        day(s, dec(21)),
        'Dinner · 2 people · with Chili, Tacos · no oven, Stew',
      );
      // One person says nothing; the plan's leave-outs show.
      expect(day(s, dec(22)), 'Lunch · no mushrooms');
      expect(day(s, dec(23)), 'Dinner · 4 left out');
      expect(
        day(s.copyWith(people: 3), dec(24)),
        'Dinner · 3 people · no mushrooms',
      );
    });
  });
}
