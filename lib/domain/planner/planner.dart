import 'dart:math';

import '../recipes/recipe_enums.dart';
import 'day.dart';
import 'plan_enums.dart';
import 'plan_settings.dart';

/// A recipe as the planner sees it. The data layer fills it in from the
/// library; [ingredientNames] are lower-case.
class PlannerRecipe {
  const PlannerRecipe({
    required this.id,
    required this.title,
    this.servings = 4,
    this.totalMinutes,
    this.effort,
    this.mealSlots = const {},
    this.sideOnly = false,
    this.tagIds = const {},
    this.cuisineIds = const {},
    this.ingredientNames = const {},
    this.isFavorite = false,
    this.rating,
    this.leadTimeMinutes,
    this.autoPlan = true,
    this.lastCooked,
    this.variants = const [],
  });

  final String id;
  final String title;
  final int servings;

  /// The whole time it takes, when known.
  final int? totalMinutes;
  final Effort? effort;

  /// From its meal-type tags. Empty: it can be lunch or dinner.
  final Set<MealSlot> mealSlots;

  /// Only ever part of a meal (a side, a sauce, a dessert): never planned
  /// as a lunch or dinner by itself. See [isSideOnly].
  final bool sideOnly;

  /// Every tag it has, for exclusions.
  final Set<String> tagIds;
  final Set<String> cuisineIds;
  final Set<String> ingredientNames;
  final bool isFavorite;

  /// 1–5.
  final int? rating;

  /// Prep needed ahead (marinating, thawing).
  final int? leadTimeMinutes;

  /// False: "don't auto-plan" (D-009). It's only ever planned by hand.
  final bool autoPlan;
  final Day? lastCooked;

  /// Other ways to cook it (oven, air fryer), each with its own time.
  final List<PlannerVariant> variants;
}

class PlannerVariant {
  const PlannerVariant({required this.id, this.name, this.totalMinutes});

  final String id;

  /// "Air fryer", for showing a proposed meal.
  final String? name;
  final int? totalMinutes;
}

/// Course tags that aren't a lunch or dinner by themselves (D-035).
const sideCourses = {'side', 'sauce', 'drink', 'dessert', 'appetizer'};

/// Whether a recipe with these course tag names is only part of a meal:
/// it has course tags and every one is a [sideCourses] (D-035). A recipe
/// with no course tag, or with "Main", "Soup" or a course of the owner's
/// own, can be a meal.
bool isSideOnly(Iterable<String> courseNames) =>
    courseNames.isNotEmpty &&
    courseNames.every((c) => sideCourses.contains(c.trim().toLowerCase()));

/// How to cook [r] within [limitMinutes] (null: no limit): its own way
/// (`fits` and no variant), a quicker variant, or not at all. A recipe
/// with no known time fits any limit.
({bool fits, String? variantId}) wayToCook(PlannerRecipe r, int? limitMinutes) {
  bool within(int? minutes) =>
      limitMinutes == null || minutes == null || minutes <= limitMinutes;
  if (within(r.totalMinutes)) return (fits: true, variantId: null);
  final variant = r.variants.where((v) => within(v.totalMinutes)).firstOrNull;
  return (fits: variant != null, variantId: variant?.id);
}

/// A meal already in the calendar that a new plan keeps (locked, or made).
/// Its slot is taken, and its recipe counts for repeats.
class KeptMeal {
  const KeptMeal({
    required this.day,
    required this.slot,
    this.mode = MealMode.cook,
    this.recipeId,
    this.title,
  });

  final Day day;
  final MealSlot slot;
  final MealMode mode;
  final String? recipeId;

  /// The name of a meal without a recipe ("Pizza with friends").
  final String? title;
}

/// A meal's place in the calendar: its day and which meal of the day.
typedef MealKey = (Day, MealSlot);

/// A meal the planner proposes. Nothing is saved until the owner keeps
/// the plan.
class PlannedMealDraft {
  const PlannedMealDraft({
    required this.day,
    required this.slot,
    required this.mode,
    this.recipeId,
    this.variantId,
    required this.servings,
    required this.people,
    this.leftoverOf,
  });

  final Day day;
  final MealSlot slot;
  final MealMode mode;
  final String? recipeId;

  /// The way to cook it that fits the day's time limit; null for the
  /// recipe's own.
  final String? variantId;

  /// Servings to cook (twice [people] when it makes leftovers) or to eat.
  final int servings;

  /// How many people eat this meal.
  final int people;

  /// For leftovers: the day and slot of the meal they come from.
  final MealKey? leftoverOf;

  MealKey get key => (day, slot);

  PlannedMealDraft copyWith({
    String? recipeId,
    String? Function()? variantId,
    MealMode? mode,
    int? servings,
    int? people,
    MealKey? Function()? leftoverOf,
  }) => PlannedMealDraft(
    day: day,
    slot: slot,
    mode: mode ?? this.mode,
    recipeId: recipeId ?? this.recipeId,
    variantId: variantId == null ? this.variantId : variantId(),
    servings: servings ?? this.servings,
    people: people ?? this.people,
    leftoverOf: leftoverOf == null ? this.leftoverOf : leftoverOf(),
  );

  @override
  String toString() =>
      '$day ${slot.name} ${mode.name} $recipeId'
      '${variantId == null ? '' : '/$variantId'} ×$servings'
      '${leftoverOf == null ? '' : ' of ${leftoverOf!.$1} ${leftoverOf!.$2.name}'}';
}

class PlanResult {
  const PlanResult(this.meals, this.warnings);

  /// In date order, then meal order.
  final List<PlannedMealDraft> meals;

  /// For the owner, e.g. "Nothing fits Tuesday's dinner (15-minute limit)."
  final List<String> warnings;
}

/// Everyday ingredients nearly every recipe has: they don't make two
/// recipes "share" anything worth buying once.
const _staples = {
  'salt',
  'kosher salt',
  'sea salt',
  'pepper',
  'black pepper',
  'ground black pepper',
  'water',
  'oil',
  'olive oil',
  'vegetable oil',
  'cooking spray',
};

/// Plans [period] (D-008, D-030): for each open meal, in date order, the
/// recipes that pass the hard filters are weighted and one is picked at
/// random from [seed], so the same seed gives the same plan.
///
/// Leftovers: a cooked dinner is made with extra servings for the next
/// day's lunch or dinner ([LeftoverRule.targetFor]) when that meal is
/// planned and still open.
///
/// [kept] meals keep their slots; [recentMeals] (day, recipe id) are what
/// was planned or cooked before, for the no-repeat window.
PlanResult generatePlan({
  required PlanSettings settings,
  required PlanPeriod period,
  required List<PlannerRecipe> recipes,
  List<KeptMeal> kept = const [],
  List<(Day, String)> recentMeals = const [],
  required int seed,
}) {
  final random = Random(seed);
  final meals = <PlannedMealDraft>[];
  final warnings = <String>[];
  final byId = {for (final r in recipes) r.id: r};

  // Every open meal of the period, in order.
  final slots = [
    for (final day in period.days)
      if (settings.weekdays.contains(day.weekday))
        for (final slot in MealSlot.values)
          if (settings.meals.contains(slot)) (day, slot),
  ];
  final keptAt = {for (final k in kept) (k.day, k.slot)};
  final leftoverSlot = settings.leftovers.targetFor(settings.meals);

  // Leftovers waiting for a slot: target → the cooked meal.
  final claimed = <MealKey, PlannedMealDraft>{};

  // When each recipe was last planned, for repeats.
  final used = <String, List<Day>>{};
  void use(String id, Day day) => used.putIfAbsent(id, () => []).add(day);
  for (final (day, id) in recentMeals) {
    use(id, day);
  }
  for (final k in kept) {
    if (k.recipeId case final id?) use(id, k.day);
  }

  // What this plan buys already, for sharing ingredients.
  final planned = <String>{
    for (final k in kept)
      if (byId[k.recipeId]?.ingredientNames case final names?) ...names,
  }..removeAll(_staples);

  var warnedRepeats = false;

  for (final (day, slot) in slots) {
    if (keptAt.contains((day, slot))) continue;
    if (claimed.remove((day, slot)) case final source?) {
      meals.add(
        PlannedMealDraft(
          day: day,
          slot: slot,
          mode: MealMode.leftovers,
          recipeId: source.recipeId,
          variantId: source.variantId,
          servings: settings.people,
          people: settings.people,
          leftoverOf: (source.day, source.slot),
        ),
      );
      continue;
    }

    final limitMinutes = settings.maxMinutes[day.weekday];
    final limitEffort = settings.maxEffort[day.weekday];
    var options = _candidates(
      recipes,
      settings,
      day,
      slot,
      limitMinutes,
      limitEffort,
      repeatsOk: false,
      used: used,
    );
    if (options.isEmpty) {
      options = _candidates(
        recipes,
        settings,
        day,
        slot,
        limitMinutes,
        limitEffort,
        repeatsOk: true,
        used: used,
      );
      if (options.isNotEmpty && !warnedRepeats) {
        warnedRepeats = true;
        warnings.add(
          'Not enough recipes to avoid repeats: some come up more than once.',
        );
      }
    }
    if (options.isEmpty) {
      final limits = [
        if (limitMinutes != null) '$limitMinutes-minute limit',
        if (limitEffort != null) '${limitEffort.label.toLowerCase()} only',
      ];
      warnings.add(
        "Nothing fits ${weekdayName(day.weekday)}'s ${slot.label.toLowerCase()}"
        '${limits.isEmpty ? '' : ' (${limits.join(', ')})'}.',
      );
      continue;
    }

    final (recipe, variantId) = _pick(
      options,
      settings,
      period,
      planned,
      random,
    );
    use(recipe.id, day);
    planned.addAll(recipe.ingredientNames.difference(_staples));

    // Extra servings for the next day's lunch or dinner, if it's open.
    final target = (day.add(1), leftoverSlot);
    final makesLeftovers =
        slot == MealSlot.dinner &&
        leftoverSlot != null &&
        settings.weekdays.contains(target.$1.weekday) &&
        period.contains(target.$1) &&
        !keptAt.contains(target) &&
        !claimed.containsKey(target);
    final cooked = PlannedMealDraft(
      day: day,
      slot: slot,
      mode: MealMode.cook,
      recipeId: recipe.id,
      variantId: variantId,
      servings: settings.people * (makesLeftovers ? 2 : 1),
      people: settings.people,
    );
    meals.add(cooked);
    if (makesLeftovers) claimed[(target.$1, target.$2!)] = cooked;
  }

  return PlanResult(meals, warnings);
}

/// The recipes that may go in this meal, each with the way to cook it
/// (null: its own) that fits the day's time limit.
List<(PlannerRecipe, String?)> _candidates(
  List<PlannerRecipe> recipes,
  PlanSettings settings,
  Day day,
  MealSlot slot,
  int? limitMinutes,
  Effort? limitEffort, {
  required bool repeatsOk,
  required Map<String, List<Day>> used,
}) {
  final words = [
    for (final w in settings.excludedIngredients)
      if (w.trim().isNotEmpty) w.trim().toLowerCase(),
  ];
  final out = <(PlannerRecipe, String?)>[];
  for (final r in recipes) {
    if (!r.autoPlan || settings.excludedRecipeIds.contains(r.id)) continue;
    if (r.tagIds.any(settings.excludedTagIds.contains)) continue;
    if (r.ingredientNames.any((n) => words.any(n.contains))) continue;
    if (r.cuisineIds.isNotEmpty &&
        r.cuisineIds.every((c) => (settings.cuisineWeights[c] ?? 1) <= 0)) {
      continue;
    }
    final mainMeal = slot == MealSlot.lunch || slot == MealSlot.dinner;
    final fitsSlot = r.mealSlots.isEmpty
        ? mainMeal
        : r.mealSlots.contains(slot);
    if (!fitsSlot || (mainMeal && r.sideOnly)) continue;
    if (!settings.allowAdvancePrep && (r.leadTimeMinutes ?? 0) > 0) continue;
    if (limitEffort != null &&
        r.effort != null &&
        r.effort!.index > limitEffort.index) {
      continue;
    }
    if (!repeatsOk &&
        (used[r.id] ?? const []).any(
          (d) => d.difference(day).abs() < settings.noRepeatDays,
        )) {
      continue;
    }

    final way = wayToCook(r, limitMinutes);
    if (!way.fits) continue;
    out.add((r, way.variantId));
  }
  // A fixed order, so the same seed always gives the same pick.
  out.sort((a, b) => a.$1.id.compareTo(b.$1.id));
  return out;
}

(PlannerRecipe, String?) _pick(
  List<(PlannerRecipe, String?)> options,
  PlanSettings settings,
  PlanPeriod period,
  Set<String> planned,
  Random random,
) {
  final weights = [
    for (final (r, _) in options) recipeWeight(r, settings, period, planned),
  ];
  final total = weights.fold(0.0, (a, b) => a + b);
  var at = random.nextDouble() * total;
  for (var i = 0; i < options.length; i++) {
    at -= weights[i];
    if (at < 0) return options[i];
  }
  return options.last;
}

/// How likely a recipe is to be picked, relative to others (D-008).
double recipeWeight(
  PlannerRecipe r,
  PlanSettings settings,
  PlanPeriod period,
  Set<String> planned,
) {
  var w = 1.0;
  if (settings.favoritesFirst) {
    if (r.isFavorite) w *= 2;
    // 1 star: 0.75, 3 stars: 1.25, 5 stars: 1.75.
    if (r.rating case final stars?) w *= 0.5 + stars / 4;
  }
  if (r.cuisineIds.isNotEmpty) {
    w *= r.cuisineIds.map((c) => settings.cuisineWeights[c] ?? 1).reduce(max);
  }
  if (r.lastCooked case final cooked?
      when period.start.difference(cooked) < 14) {
    w *= 0.5;
  }
  final shared = r.ingredientNames.where(planned.contains).length;
  w *= 1 + 0.15 * min(shared, 5);
  return w;
}
