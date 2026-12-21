import 'dart:math';

import '../recipes/recipe_enums.dart';
import '../storage/shelf_life.dart';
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
    this.prepMinutes,
    this.cookMinutes,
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
    this.perishables = const [],
    this.fridgeDays,
    this.isSide = false,
    this.sideCount = 0,
    this.onlyListedSides = false,
    this.goesWithRecipeIds = const {},
    this.goesWithTagIds = const {},
  });

  final String id;
  final String title;
  final int servings;

  /// The whole time it takes, when known.
  final int? totalMinutes;

  /// Its prep and cooking times, when known (D-057).
  final int? prepMinutes;
  final int? cookMinutes;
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

  /// Its fresh ingredients that don't keep a whole shopping period
  /// ([perishablesOf]): they decide the days it can be cooked (D-048).
  final List<Perishable> perishables;

  /// How long the cooked dish keeps in the fridge (the recipe's own
  /// storage field); null: [defaultFridgeDays]. Leftovers are eaten within
  /// it.
  final int? fridgeDays;

  /// How many days its leftovers keep.
  int get leftoversKeep => fridgeDays ?? defaultFridgeDays;

  /// Has the course tag Side ([isSideCourse]): a random side can be it.
  final bool isSide;

  /// How many sides it suggests when it's the main dish; 0 = none (D-115).
  final int sideCount;

  /// "Only these sides": its sides come only from its "Goes with" list.
  final bool onlyListedSides;

  /// Its "Goes with" list: side recipes, and tags standing for every
  /// recipe with them (D-115). See `pickSides` in `sides.dart`.
  final Set<String> goesWithRecipeIds;
  final Set<String> goesWithTagIds;

  bool get hasSideList =>
      goesWithRecipeIds.isNotEmpty || goesWithTagIds.isNotEmpty;
}

class PlannerVariant {
  const PlannerVariant({
    required this.id,
    this.name,
    this.totalMinutes,
    this.prepMinutes,
    this.cookMinutes,
  });

  final String id;

  /// "Air fryer", for showing a proposed meal.
  final String? name;
  final int? totalMinutes;

  /// Its own, else the recipe's (as `wayTotalMinutes` takes them).
  final int? prepMinutes;
  final int? cookMinutes;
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

/// Whether a recipe with these course tag names is a side dish: one of them
/// is "Side" (D-115). Random sides come from these.
bool isSideCourse(Iterable<String> courseNames) =>
    courseNames.any((c) => c.trim().toLowerCase() == 'side');

/// How to cook [r] within [limits] (total, prep and cook): its own way
/// (`fits` and no variant), the first variant whose times all fit, or not
/// at all. A time a recipe doesn't give fits any limit.
({bool fits, String? variantId}) wayToCook(PlannerRecipe r, TimeLimits limits) {
  if (limits.allows(
    total: r.totalMinutes,
    prep: r.prepMinutes,
    cook: r.cookMinutes,
  )) {
    return (fits: true, variantId: null);
  }
  final variant = r.variants
      .where(
        (v) => limits.allows(
          total: v.totalMinutes,
          prep: v.prepMinutes,
          cook: v.cookMinutes,
        ),
      )
      .firstOrNull;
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

/// A day's rule takes its leftovers from a meal at most this many days
/// earlier (D-046), and only from a recipe whose dish keeps that long
/// (D-048).
const leftoverDays = 3;

/// How long a cooked dish keeps in the fridge when its recipe doesn't
/// say: FoodSafety.gov gives 3–4 days for leftovers, soups and stews.
const defaultFridgeDays = 3;

/// A recipe with a fresh ingredient that keeps at most this many days is
/// favoured while it's still fresh (D-048), so what spoils first is eaten
/// first and what keeps is left for the end of the period.
const _shortLived = 4;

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

/// Plans [period] (D-008, D-030, D-046): for each open meal, in date
/// order, the recipes that pass the hard filters are weighted and one is
/// picked at random from [seed], so the same seed gives the same plan.
/// Each day's rule ([PlanSettings.ruleFor]) says which meals to plan, for
/// how many people, its time and effort limits and what it leaves out
/// (else the plan's: [PlanSettings.limitsOn], [PlanSettings.peopleOn],
/// [PlanSettings.leaveOutOn]).
///
/// Must include (D-057, D-062; [PlanSettings.includesIn]): each recipe goes
/// on one open meal it fits (of its day, when a day asks for it), picked at
/// random before the rest is planned, unless a kept meal already has it
/// (that day, or in the period); with none, a warning. Other meals never
/// get it. When its fresh food keeps until no open meal, it goes on the
/// earliest one it fits, with a warning (D-058).
///
/// Leftovers: a meal a day's rule asks to be leftovers comes from the
/// latest lunch or dinner before it still to be cooked, at most
/// [leftoverDays] earlier, which is made with extra servings; with none, it
/// is cooked fresh, with a warning. Otherwise a cooked dinner is made with
/// extra servings for the next day's lunch or dinner
/// ([LeftoverRule.targetFor]) when that meal is planned and still open.
///
/// Food storage (D-048): a recipe goes on a day only if its fresh
/// ingredients keep from [shoppingDay] (null: the period's first day) until
/// then, frozen if they freeze well; recipes with food that spoils soon
/// are favoured while it's fresh. Leftovers come only from a recipe whose
/// dish keeps until they're eaten ([PlannerRecipe.leftoversKeep]).
///
/// When nothing fits a meal, the planner gives in on repeats first, then
/// on a day's leftovers (that meal is cooked fresh), then on food storage
/// last, with a warning for each.
///
/// Prep ahead (D-051): with [now] given, a recipe that needs prep ahead
/// ([PlannerRecipe.leadTimeMinutes]) goes only on a meal whose prep can
/// still start: the meal's usual time ([MealSlot.timeOn]) less the lead
/// time is not before [now]. Nothing gives in on this rule.
///
/// [kept] meals keep their slots; [recentMeals] (day, recipe id) are what
/// was planned or cooked before, for the no-repeat window.
PlanResult generatePlan({
  required PlanSettings settings,
  required PlanPeriod period,
  required List<PlannerRecipe> recipes,
  List<KeptMeal> kept = const [],
  List<(Day, String)> recentMeals = const [],
  Day? shoppingDay,
  DateTime? now,
  required int seed,
}) {
  final random = Random(seed);
  final meals = <PlannedMealDraft>[];
  final warnings = <String>[];
  final byId = {for (final r in recipes) r.id: r};
  final shop = shoppingDay ?? period.start;
  int afterShop(Day day) => max(0, day.difference(shop));

  // Every meal of the period to plan, in order.
  final slots = [
    for (final day in period.days)
      for (final slot in MealSlot.values)
        if (settings.mealsOn(day).contains(slot)) (day, slot),
  ];
  final keptAt = {for (final k in kept) (k.day, k.slot)};

  // Meals a day's rule wants as leftovers, and the meal each comes from:
  // source → the leftovers.
  final wanted = <MealKey>{
    for (final (day, slot) in slots)
      if (settings.ruleFor(day).leftovers.contains(slot) &&
          !keptAt.contains((day, slot)))
        (day, slot),
  };
  final feeds = <MealKey, MealKey>{};
  for (var i = 0; i < slots.length; i++) {
    final want = slots[i];
    if (!wanted.contains(want)) continue;
    MealKey? source;
    for (var j = i - 1; j >= 0; j--) {
      final s = slots[j];
      if (want.$1.difference(s.$1) > leftoverDays) break;
      if ((s.$2 == MealSlot.lunch || s.$2 == MealSlot.dinner) &&
          !keptAt.contains(s) &&
          !wanted.contains(s) &&
          !feeds.containsKey(s)) {
        source = s;
        break;
      }
    }
    if (source == null) {
      warnings.add(
        'No meal before ${_mealOn(want)} to make leftovers from: '
        "it's cooked fresh.",
      );
    } else {
      feeds[source] = want;
    }
  }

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

  /// The recipes of [pool] that may go in the meal at [key], with that
  /// day's limits and what it leaves out (see [_candidates]); [eatenOn]:
  /// the day its leftovers are eaten, which mustn't leave it out either.
  List<(PlannerRecipe, String?)> candidates(
    List<PlannerRecipe> pool,
    MealKey key, {
    required bool repeatsOk,
    int? keepFor,
    Day? eatenOn,
    int? daysAfterShop,
    bool included = false,
  }) {
    final (day, slot) = key;
    return _candidates(
      pool,
      settings,
      day,
      slot,
      settings.limitsOn(day),
      settings.effortOn(day),
      eatenOn == null
          ? settings.leaveOutOn(day)
          : settings.leaveOutOn(day).plus(settings.leaveOutOn(eatenOn)),
      repeatsOk: repeatsOk,
      used: used,
      keepFor: keepFor,
      daysAfterShop: daysAfterShop,
      prepMinutes: now == null
          ? null
          : slot.timeOn(day).difference(now).inMinutes,
      included: included,
    );
  }

  // Must include: one open meal each (of its day, if it has one), before
  // anything else is planned.
  final includes = settings.includesIn(period);
  final included = {for (final (id, _) in includes) id};
  final reserved = <MealKey, _Choice>{};
  for (final (id, onDay) in includes) {
    final recipe = byId[id];
    if (recipe == null ||
        kept.any(
          (k) =>
              k.recipeId == id &&
              (onDay == null ? period.contains(k.day) : k.day == onDay),
        )) {
      continue;
    }
    List<(MealKey, String?)> fitting({required bool storage}) => [
      for (final key in slots)
        if ((onDay == null || key.$1 == onDay) &&
            !keptAt.contains(key) &&
            !reserved.containsKey(key) &&
            !wanted.contains(key))
          for (final (_, variantId) in candidates(
            [recipe],
            key,
            repeatsOk: true,
            keepFor: feeds[key]?.$1.difference(key.$1),
            eatenOn: feeds[key]?.$1,
            daysAfterShop: storage ? afterShop(key.$1) : null,
            included: true,
          ))
            (key, variantId),
    ];
    var storageRelaxed = false;
    var options = fitting(storage: true);
    if (options.isEmpty) {
      storageRelaxed = true;
      options = fitting(storage: false);
    }
    if (options.isEmpty) {
      final where = onDay == null ? 'of this plan' : 'on ${shortDate(onDay)}';
      warnings.add(
        "${recipe.title} didn't fit any meal $where (its meal type, a time "
        "or effort limit, or what's left out).",
      );
      continue;
    }
    if (storageRelaxed) {
      // Its food may not keep until any open meal: the earliest, where
      // it's freshest (D-058).
      final first = options.first.$1;
      options = [
        for (final o in options)
          if (o.$1 == first) o,
      ];
    }
    final (key, variantId) = options[random.nextInt(options.length)];
    reserved[key] = (
      recipe: recipe,
      variantId: variantId,
      storageRelaxed: storageRelaxed,
    );
    planned.addAll(recipe.ingredientNames.difference(_staples));
  }
  final others = included.isEmpty
      ? recipes
      : [
          for (final r in recipes)
            if (!included.contains(r.id)) r,
        ];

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
          servings: settings.peopleOn(day),
          people: settings.peopleOn(day),
          leftoverOf: (source.day, source.slot),
        ),
      );
      continue;
    }

    final daysAfter = afterShop(day);
    final _Choice choice;
    final mustInclude = reserved.containsKey((day, slot));
    if (reserved[(day, slot)] case final r?) {
      choice = r;
    } else {
      // A meal some later day asked to have as leftovers: its dish must
      // keep until then.
      final asked = feeds[(day, slot)];
      final keepFor = asked?.$1.difference(day);
      var options = const <(PlannerRecipe, String?)>[];
      var relaxed = _tiers.first;
      for (final tier in _tiers) {
        if (tier.leftovers && keepFor == null) continue;
        options = candidates(
          others,
          (day, slot),
          repeatsOk: tier.repeats,
          keepFor: tier.leftovers ? null : keepFor,
          eatenOn: tier.leftovers ? null : asked?.$1,
          daysAfterShop: tier.storage ? null : daysAfter,
        );
        relaxed = tier;
        if (options.isNotEmpty) break;
      }
      if (options.isNotEmpty && relaxed.repeats) {
        if (!warnedRepeats) {
          warnedRepeats = true;
          warnings.add(
            'Not enough recipes to avoid repeats: some come up more than '
            'once.',
          );
        }
        // Repeat what was planned longest ago, not any recipe at random
        // (D-049): late in a long period, food storage leaves few recipes.
        int gap((PlannerRecipe, String?) o) => (used[o.$1.id] ?? const <Day>[])
            .map((d) => d.difference(day).abs())
            .fold(1 << 30, min);
        final longest = options.map(gap).reduce(max);
        options = [
          for (final o in options)
            if (gap(o) == longest) o,
        ];
      }
      if (options.isNotEmpty && relaxed.leftovers) {
        // Nothing keeps that long: the asked-for meal is cooked fresh.
        feeds.remove((day, slot));
        warnings.add(
          'Nothing for ${_mealOn((day, slot))} keeps $keepFor days: '
          "${_mealOn(asked!)} is cooked fresh, not leftovers.",
        );
      }
      if (options.isEmpty) {
        final limits = settings.limitsOn(day);
        final effort = settings.effortOn(day);
        final said = [
          if (limits.total case final m?) '$m-minute limit',
          if (limits.prep case final m?) '$m-minute prep',
          if (limits.cook case final m?) '$m-minute cook',
          if (effort != null) '${effort.label.toLowerCase()} only',
        ];
        warnings.add(
          'Nothing fits ${_mealOn((day, slot))}'
          '${said.isEmpty ? '' : ' (${said.join(', ')})'}.',
        );
        continue;
      }
      final (recipe, variantId) = _pick(
        options,
        settings,
        period,
        planned,
        daysAfter,
        random,
      );
      choice = (
        recipe: recipe,
        variantId: variantId,
        storageRelaxed: relaxed.storage,
      );
    }

    final (:recipe, :variantId, :storageRelaxed) = choice;
    use(recipe.id, day);
    planned.addAll(recipe.ingredientNames.difference(_staples));
    if (storageRelaxed) {
      final spoils = storageFor(recipe.perishables, daysAfter).spoils;
      if (spoils.isNotEmpty) {
        final least = spoils.map((p) => p.life.days).reduce(min);
        // "may not keep": right for "cucumber" and "green onions" alike.
        final keeps =
            '${perishableNames(spoils)} may not keep until then: about '
            '${least == 1 ? '1 day' : '$least days'} from the shop.';
        warnings.add(
          mustInclude
              ? '${recipe.title} is on the earliest meal it fits, '
                    '${_mealOn((day, slot))}, but its $keeps'
              : 'Nothing fits ${_mealOn((day, slot))} with food that keeps. '
                    "${recipe.title}'s $keeps",
        );
      }
    }

    // Extra servings for a meal that asked for leftovers; else, for a
    // dinner, the next day's lunch or dinner if it's open and the dish
    // keeps a day.
    var target = feeds[(day, slot)];
    if (target == null &&
        slot == MealSlot.dinner &&
        recipe.leftoversKeep >= 1) {
      final next = day.add(1);
      final nextSlot = settings.leftovers.targetFor(settings.mealsOn(next));
      final key = nextSlot == null ? null : (next, nextSlot);
      if (key != null &&
          period.contains(next) &&
          // Not on a day that leaves it out (D-062).
          !_leavesOut(settings.leaveOutOn(next), recipe) &&
          !keptAt.contains(key) &&
          !reserved.containsKey(key) &&
          !claimed.containsKey(key) &&
          !wanted.contains(key) &&
          !feeds.containsKey(key)) {
        target = key;
      }
    }
    final cooked = PlannedMealDraft(
      day: day,
      slot: slot,
      mode: MealMode.cook,
      recipeId: recipe.id,
      variantId: variantId,
      // Extra servings for the people eating the leftovers (D-062).
      servings:
          settings.peopleOn(day) +
          (target == null ? 0 : settings.peopleOn(target.$1)),
      people: settings.peopleOn(day),
    );
    meals.add(cooked);
    if (target != null) claimed[target] = cooked;
  }

  return PlanResult(meals, warnings);
}

/// A recipe chosen for a meal, the way to cook it, and whether it went
/// there although its fresh food may not keep that long.
typedef _Choice = ({
  PlannerRecipe recipe,
  String? variantId,
  bool storageRelaxed,
});

/// The rules the planner gives in on, in order, when nothing fits a meal
/// (D-048): repeats are harmless, an extra meal to cook is a bother, and
/// food that may have spoiled is the worst.
const _tiers = [
  (repeats: false, leftovers: false, storage: false),
  (repeats: true, leftovers: false, storage: false),
  (repeats: false, leftovers: true, storage: false),
  (repeats: true, leftovers: true, storage: false),
  (repeats: false, leftovers: false, storage: true),
  (repeats: true, leftovers: false, storage: true),
  (repeats: false, leftovers: true, storage: true),
  (repeats: true, leftovers: true, storage: true),
];

/// The recipes that may go in this meal, each with the way to cook it
/// (null: its own) that fits the day's time limits, leaving out what the
/// day leaves out ([leaveOut]). [keepFor]: the dish
/// must keep that many days as leftovers. [daysAfterShop]: its fresh
/// ingredients must keep that long after the shop (null: no check).
/// [prepMinutes]: the time left until the meal, for recipes that need prep
/// ahead (D-051; null: no check). [included]: Must include recipes, which
/// may go in even if left out by name or not to be planned automatically
/// (D-057).
List<(PlannerRecipe, String?)> _candidates(
  List<PlannerRecipe> recipes,
  PlanSettings settings,
  Day day,
  MealSlot slot,
  TimeLimits limits,
  Effort? limitEffort,
  LeaveOut leaveOut, {
  required bool repeatsOk,
  required Map<String, List<Day>> used,
  int? keepFor,
  int? daysAfterShop,
  int? prepMinutes,
  bool included = false,
}) {
  final words = [
    for (final w in leaveOut.ingredients)
      if (w.trim().isNotEmpty) w.trim().toLowerCase(),
  ];
  final out = <(PlannerRecipe, String?)>[];
  for (final r in recipes) {
    if (!included && (!r.autoPlan || leaveOut.recipeIds.contains(r.id))) {
      continue;
    }
    if (r.tagIds.any(leaveOut.tagIds.contains)) continue;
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
    final lead = r.leadTimeMinutes ?? 0;
    if (lead > 0 && !settings.allowAdvancePrep) continue;
    // Its prep should already have started (L-059).
    if (lead > 0 && prepMinutes != null && lead > prepMinutes) continue;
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
    if (keepFor != null && r.leftoversKeep < keepFor) continue;
    if (daysAfterShop != null &&
        !storageFor(r.perishables, daysAfterShop).keeps) {
      continue;
    }

    final way = wayToCook(r, limits);
    if (!way.fits) continue;
    out.add((r, way.variantId));
  }
  // A fixed order, so the same seed always gives the same pick.
  out.sort((a, b) => a.$1.id.compareTo(b.$1.id));
  return out;
}

/// Whether [l] leaves out [r]: by name, by a tag, or by an ingredient
/// word.
bool _leavesOut(LeaveOut l, PlannerRecipe r) =>
    l.recipeIds.contains(r.id) ||
    r.tagIds.any(l.tagIds.contains) ||
    l.ingredients.any((w) {
      final word = w.trim().toLowerCase();
      return word.isNotEmpty && r.ingredientNames.any((n) => n.contains(word));
    });

/// "dinner on Mon 21 Dec".
String _mealOn(MealKey key) =>
    '${key.$2.label.toLowerCase()} on ${shortDate(key.$1)}';

(PlannerRecipe, String?) _pick(
  List<(PlannerRecipe, String?)> options,
  PlanSettings settings,
  PlanPeriod period,
  Set<String> planned,
  int daysAfterShop,
  Random random,
) {
  final weights = [
    for (final (r, _) in options)
      recipeWeight(r, settings, period, planned, daysAfterShop: daysAfterShop),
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
/// [daysAfterShop] (null: not known) doubles the weight of a recipe with
/// food that keeps only a few more days, so it's cooked while fresh
/// (D-048).
double recipeWeight(
  PlannerRecipe r,
  PlanSettings settings,
  PlanPeriod period,
  Set<String> planned, {
  int? daysAfterShop,
}) {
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
  if (daysAfterShop case final n?
      when r.perishables.any(
        (p) => p.life.days <= _shortLived && p.life.days >= n,
      )) {
    w *= 2;
  }
  return w;
}
