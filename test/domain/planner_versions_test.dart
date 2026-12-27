import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/versions.dart';

/// Versions of a recipe in plans (D-230): Chili A (Budget Bytes, 4 stars,
/// 45 min), B (Mom's, 5 stars, 90 min), C (Allrecipes, not rated, 30 min).
const chiliA = PlannerRecipe(
  id: 'chili-a',
  title: 'Chili',
  rating: 4,
  totalMinutes: 45,
  dishId: 'chili',
);
const chiliB = PlannerRecipe(
  id: 'chili-b',
  title: "Mom's chili",
  rating: 5,
  totalMinutes: 90,
  dishId: 'chili',
  versionOrder: 1,
);
const chiliC = PlannerRecipe(
  id: 'chili-c',
  title: 'Allrecipes chili',
  totalMinutes: 30,
  dishId: 'chili',
  versionOrder: 2,
);
const chili = [chiliA, chiliB, chiliC];

/// [n] plain recipes with no versions, p0 … p(n-1).
List<PlannerRecipe> others(int n) => [
  for (var i = 0; i < n; i++) PlannerRecipe(id: 'p$i', title: 'Plain $i'),
];

/// Mon 28 Dec 2026 – Sun 3 Jan 2027: dinners only.
final week = PlanPeriod(Day(2026, 12, 28), Day(2027, 1, 3));

/// Wednesday 30 December's dinner alone.
final wednesday = PlanPeriod(Day(2026, 12, 30), Day(2026, 12, 30));

/// The chilis cooked (not their leftovers).
List<String> chiliIn(PlanResult r) => [
  for (final m in r.meals)
    if (m.mode == MealMode.cook && (m.recipeId ?? '').startsWith('chili'))
      m.recipeId!,
];

PlanResult plan(
  PlanSettings settings, {
  PlanPeriod? period,
  List<PlannerRecipe> extra = const [],
  int seed = 1,
}) => generatePlan(
  // No leftovers: each dinner is cooked.
  settings: settings.copyWith(leftovers: LeftoverRule.off),
  period: period ?? week,
  recipes: [...chili, ...extra],
  seed: seed,
);

void main() {
  test('Best tasting (the default) plans B, the most stars', () {
    for (var seed = 1; seed <= 20; seed++) {
      final r = plan(const PlanSettings(), extra: others(6), seed: seed);
      expect(chiliIn(r), ['chili-b'], reason: 'seed $seed');
    }
  });

  test('Quickest plans C, the shortest time', () {
    for (var seed = 1; seed <= 20; seed++) {
      final r = plan(
        const PlanSettings(versionChoice: VersionChoice.quickest),
        extra: others(6),
        seed: seed,
      );
      expect(chiliIn(r), ['chili-c'], reason: 'seed $seed');
    }
  });

  test('Best tasting among the versions that fit: a 60-minute limit '
      'takes A', () {
    final r = plan(const PlanSettings(maxMinutes: 60), extra: others(6));
    expect(chiliIn(r), ['chili-a']);
  });

  test('Mix: every version comes up, and the dish no more often than a '
      'recipe without versions', () {
    final picks = <String, int>{};
    const runs = 600;
    for (var seed = 1; seed <= runs; seed++) {
      final r = plan(
        // Without stars weighing in, each dish is a third.
        const PlanSettings(
          versionChoice: VersionChoice.mix,
          favoritesFirst: false,
        ),
        period: wednesday,
        extra: others(2),
        seed: seed,
      );
      final id = r.meals.single.recipeId!;
      picks[id] = (picks[id] ?? 0) + 1;
    }
    expect(picks.keys, containsAll(['chili-a', 'chili-b', 'chili-c']));
    final chili = picks['chili-a']! + picks['chili-b']! + picks['chili-c']!;
    expect(chili / runs, inInclusiveRange(0.27, 0.40));
    expect(picks['p0']! / runs, inInclusiveRange(0.27, 0.40));
  });

  test("another version is a repeat: never two chilis in a week", () {
    for (var seed = 1; seed <= 40; seed++) {
      final r = plan(
        const PlanSettings(versionChoice: VersionChoice.mix),
        extra: others(9),
        seed: seed,
      );
      expect(chiliIn(r).length, lessThanOrEqualTo(1), reason: 'seed $seed');
    }
  });

  test('one meal never gets two versions', () {
    const twoMains = PlanSettings(
      versionChoice: VersionChoice.mix,
      mealRules: {MealSlot.dinner: MealRule(dishes: Dishes(mains: 2))},
    );
    for (var seed = 1; seed <= 40; seed++) {
      final r = plan(twoMains, period: wednesday, extra: others(1), seed: seed);
      expect(chiliIn(r).length, lessThanOrEqualTo(1), reason: 'seed $seed');
    }
  });

  test('Must include names a version: that one, and no other', () {
    for (var seed = 1; seed <= 20; seed++) {
      final r = plan(
        const PlanSettings(includedRecipeIds: {'chili-c'}),
        extra: others(6),
        seed: seed,
      );
      expect(chiliIn(r), ['chili-c'], reason: 'seed $seed');
    }
  });

  test('Leave out names a version: the others may still come', () {
    final r = plan(
      const PlanSettings(excludedRecipeIds: {'chili-b'}),
      extra: others(6),
    );
    expect(chiliIn(r), ['chili-a']);
  });

  test('presets keep the choice', () {
    const s = PlanSettings(versionChoice: VersionChoice.quickest);
    expect(PlanSettings.fromJson(s.toJson()).versionChoice, s.versionChoice);
    expect(
      PlanSettings.fromJson(const {}).versionChoice,
      VersionChoice.bestTasting,
    );
  });
}
