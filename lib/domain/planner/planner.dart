import 'dart:math';

import '../recipes/recipe_enums.dart';
import '../recipes/versions.dart';
import '../storage/shelf_life.dart';
import 'aim.dart';
import 'day.dart';
import 'formulas.dart';
import 'home_food.dart';
import 'plan_enums.dart';
import 'plan_settings.dart';
import 'sides.dart';

export 'aim.dart';
export 'formulas.dart';
export 'home_food.dart';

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
    this.courses = const {},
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
    this.isItem = false,
    this.eatenOut = false,
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
    this.cents,
    this.dishId,
    this.versionOrder = 0,
  });

  final String id;
  final String title;
  final int servings;

  /// The dish its versions share (Chili A, B, C; D-230); null: it has
  /// none. See [dishKey].
  final String? dishId;

  /// Its place among its dish's versions, in the order added.
  final int versionOrder;

  /// What counts as the same dish for repeats and for one meal: its
  /// [dishId], else its own id.
  String get dishKey => dishId ?? id;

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

  /// Its course tags' names, lower case ("side", "dessert"): what kind of
  /// dish it can be besides a main ([DishCourse.fits], D-110).
  final Set<String> courses;

  /// Whether it can be a [course] dish.
  bool canBe(DishCourse course) => course.fits(courses, sideOnly: sideOnly);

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

  /// A single item (D-108): the one-line recipe of an own ingredient.
  /// [mealSlots] are the meals it's ticked for (none: never planned but
  /// from a "Goes with" list). Never a main; a side at those meals, or one
  /// of the items a meal of single items is made of.
  final bool isItem;

  /// A single item that's a drink (D-210): a meal's drink at the meals
  /// it's ticked for, never a side or an item of a meal.
  bool get isDrinkItem => isItem && courses.contains('drink');

  /// Restaurant food (D-180): a main at the meals it's ticked for
  /// ([mealSlots]), bought as it is: no sides added to it, never cooked
  /// for leftovers, and eaten whole (its portion stays 1).
  final bool eatenOut;

  /// How many sides it gets as a main when the meal leaves that to the
  /// recipe ([sides]: the meal's own number): restaurant food none.
  int sidesWith(int? sides) => eatenOut ? 0 : sides ?? sideCount;

  /// Calories and grams of protein, fat and carbs per serving, its own or
  /// estimated; null when not known (D-109: never taken as zero).
  final double? kcal;
  final double? protein;
  final double? fat;
  final double? carbs;

  /// What a serving costs, in cents, its own or estimated; null when not
  /// known (D-140's budget).
  final double? cents;

  /// A serving's numbers, unknown ones as 0.
  Nutrients get nutrients => Nutrients(
    kcal: kcal ?? 0,
    protein: protein ?? 0,
    fat: fat ?? 0,
    carbs: carbs ?? 0,
  );
}

/// How much each kind of dish is of its meal, against a main's 1: a side
/// is about a third of a main, as is a dessert; a drink less.
double dishShare(DishCourse c) => switch (c) {
  DishCourse.main || DishCourse.item => 1,
  DishCourse.side || DishCourse.dessert => 0.3,
  DishCourse.drink => 0.1,
};

/// How well a dish with [kcal], [protein], [fat] and [carbs] suits
/// wanting [want] calories and [wantProtein], [wantFat] and [wantCarbs]
/// grams (D-109, D-140), from 1 (just right) down: a factor on its weight.
/// Half or double the calories is about 0.14; unknown calories are 0.5,
/// so they still come up. Protein only counts when it's short, and less;
/// fat and carbs both ways, loosely. A want that's null doesn't count.
double targetFit(
  double? kcal,
  double? protein, {
  double? want,
  double? wantProtein,
  double? fat,
  double? wantFat,
  double? carbs,
  double? wantCarbs,
  double spread = 0.35,
}) {
  double gauss(double ratio, double spread) {
    final x = log(ratio);
    return exp(-x * x / (2 * spread * spread));
  }

  var fit = 1.0;
  if (want != null) {
    fit = kcal == null || kcal <= 0 || want <= 0
        ? 0.5
        : gauss(kcal / want, spread);
  }
  if (protein != null &&
      protein > 0 &&
      wantProtein != null &&
      wantProtein > 0 &&
      protein < wantProtein) {
    fit *= gauss(protein / wantProtein, 0.7);
  }
  for (final (have, wanted) in [(fat, wantFat), (carbs, wantCarbs)]) {
    if (have != null && have > 0 && wanted != null && wanted > 0) {
      fit *= gauss(have / wanted, 0.8);
    }
  }
  return fit;
}

/// How well a dish costing [cents] a serving suits a budget that leaves
/// [want] cents a serving for it (D-140): 1 at or under it, less the
/// dearer it is (double is about 0.4). Unknown cost: 1.
double costFit(double? cents, double want) {
  if (cents == null || cents <= 0) return 1;
  final w = max(want, 1.0);
  if (cents <= w) return 1;
  final x = log(cents / w);
  return exp(-x * x / (2 * 0.5 * 0.5));
}

/// Whether the single item [r] may be planned at a [slot] meal by its
/// ticks (D-108); a brunch takes what's ticked Brunch, Breakfast or Lunch.
bool itemFits(PlannerRecipe r, MealSlot slot) =>
    r.isItem &&
    (r.mealSlots.contains(slot) ||
        (slot == MealSlot.brunch &&
            (r.mealSlots.contains(MealSlot.breakfast) ||
                r.mealSlots.contains(MealSlot.lunch))));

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
    this.portion = 1,
  });

  final Day day;
  final MealSlot slot;
  final MealMode mode;
  final String? recipeId;

  /// The name of a meal without a recipe ("Pizza with friends").
  final String? title;

  /// The owner's servings of it (D-140).
  final double portion;
}

/// A meal's place in the calendar: its day and which meal of the day.
typedef MealKey = (Day, MealSlot);

/// A meal the planner proposes: one dish of it (D-110). A meal with a main
/// and two sides is three drafts with the same [key], in [position] order.
/// Nothing is saved until the owner keeps the plan.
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
    this.madeMealId,
    this.position = 0,
    this.course = DishCourse.main,
    this.portion = 1,
    this.formulaId,
    this.formulaPart,
  });

  final Day day;
  final MealSlot slot;
  final MealMode mode;
  final String? recipeId;

  /// The way to cook it that fits the meal's time limits; null for the
  /// recipe's own.
  final String? variantId;

  /// Servings to cook (more when it makes leftovers) or to eat.
  final int servings;

  /// How many people eat this meal.
  final int people;

  /// For leftovers: the meal they come from (its dish at the same
  /// [position]).
  final MealKey? leftoverOf;

  /// For leftovers that are at home already (D-420): the cooked meal on
  /// the calendar they're from. [leftoverOf] is null then.
  final String? madeMealId;

  /// Its place among the meal's dishes, from 0.
  final int position;

  /// What it is in its meal: a main, a side, a dessert or a drink.
  final DishCourse course;

  /// The owner's servings of it (D-140): ½ to 2, the same for every dish
  /// of the meal. Everyone else eats 1.
  final double portion;

  /// The meal formula it was picked for and which of its parts (D-415), so
  /// a swap picks from the same part. Null: not from a formula. Not saved
  /// with the plan: a saved meal is its dishes.
  final String? formulaId;
  final int? formulaPart;

  MealKey get key => (day, slot);

  /// This dish's place: its meal and [position].
  DishKey get dish => (day, slot, position);

  PlannedMealDraft copyWith({
    String? recipeId,
    String? Function()? variantId,
    MealMode? mode,
    int? servings,
    int? people,
    MealKey? Function()? leftoverOf,
    String? Function()? madeMealId,
    int? position,
    double? portion,
  }) => PlannedMealDraft(
    day: day,
    slot: slot,
    mode: mode ?? this.mode,
    recipeId: recipeId ?? this.recipeId,
    variantId: variantId == null ? this.variantId : variantId(),
    servings: servings ?? this.servings,
    people: people ?? this.people,
    leftoverOf: leftoverOf == null ? this.leftoverOf : leftoverOf(),
    madeMealId: madeMealId == null ? this.madeMealId : madeMealId(),
    position: position ?? this.position,
    course: course,
    portion: portion ?? this.portion,
    formulaId: formulaId,
    formulaPart: formulaPart,
  );

  @override
  String toString() =>
      '$day ${slot.name}#$position ${course.name} ${mode.name} $recipeId'
      '${variantId == null ? '' : '/$variantId'} ×$servings'
      '${portion == 1 ? '' : ' you×$portion'}'
      '${formulaId == null ? '' : ' $formulaId.$formulaPart'}'
      '${leftoverOf == null ? '' : ' of ${leftoverOf!.$1} ${leftoverOf!.$2.name}'}'
      '${madeMealId == null ? '' : ' of $madeMealId'}';
}

/// One dish's place in the calendar: its meal and its position there.
typedef DishKey = (Day, MealSlot, int);

class PlanResult {
  const PlanResult(this.meals, this.warnings);

  /// In date order, then meal order, then dish order.
  final List<PlannedMealDraft> meals;

  /// For the owner, e.g. "Nothing fits Tuesday's dinner (15-minute limit)."
  final List<String> warnings;
}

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

/// The meals "Eat leftovers here" takes its leftovers from (D-046, D-110).
const _leftoverSources = {MealSlot.brunch, MealSlot.lunch, MealSlot.dinner};

/// Plans [period] (D-008, D-030, D-046, D-110): for each open meal, in date
/// order, its dishes are picked: its mains, then sides, desserts and drinks
/// ([Dishes]). For each, the recipes that pass the hard filters are
/// weighted and one is picked at random from [seed], so the same seed gives
/// the same plan. What each meal asks for comes from
/// [PlanSettings.askAt]: the plan's settings, every day's meal and that
/// day's meal. Every dish must fit the meal's time and effort limits on
/// its own; no recipe is two dishes of one meal.
///
/// Must include (D-057, D-062, D-110, D-120; [PlanSettings.includesIn]),
/// reserved before the rest is planned: a recipe that names a meal is a
/// main of every open meal it names (every lunch, or one day's lunch),
/// even past the meal's number of mains, with a warning for each it
/// doesn't fit; one that names none is a main of one open meal it fits (of
/// its day, when it names one), picked at random, one with nothing
/// reserved if there is, unless a kept meal already has it; with none, a
/// warning. Other meals never get it. When its fresh food keeps until no
/// open meal, it goes on the earliest one it fits (D-058), or, on a meal
/// it names, there anyway; either with a warning.
///
/// Leftovers (D-110): a meal that says "Cook extra for" feeds the meal it
/// names, if that's planned and open; a meal that says "Eat leftovers here"
/// comes from the latest brunch, lunch or dinner before it still to be
/// cooked, at most its days earlier (with none, it's cooked fresh, with a
/// warning). Otherwise a cooked dinner whose meal says nothing is made
/// with extra servings for the next day's lunch or dinner
/// ([LeftoverRule.targetFor]) when that meal is open. A meal that says
/// "Never" neither makes nor eats leftovers. A leftovers meal gets every
/// dish of its meal whose dish keeps that long.
///
/// Food storage (D-048): a recipe goes on a day only if its fresh
/// ingredients keep from [shoppingDay] (null: the period's first day) until
/// then, frozen if they freeze well; recipes with food that spoils soon
/// are favoured while it's fresh. Leftovers come only from a recipe whose
/// dish keeps until they're eaten ([PlannerRecipe.leftoversKeep]).
///
/// When nothing fits a main, the planner gives in on repeats first, then
/// on the meal's leftovers (that meal is cooked fresh), then on food
/// storage last, with a warning for each. Sides, desserts and drinks may
/// repeat from one meal to the next.
///
/// Prep ahead (D-051): with [now] given, a recipe that needs prep ahead
/// ([PlannerRecipe.leadTimeMinutes]) goes only on a meal whose prep can
/// still start: the meal's usual time ([MealSlot.timeOn]) less the lead
/// time is not before [now]. Nothing gives in on this rule.
///
/// Single items (D-108): a meal whose main comes from single items
/// ([Dishes.mainFrom]; "Either" decides by a coin toss) is made of items
/// ticked for it ([itemFits]) in place of its mains: [Dishes.items] of
/// them, or as many as bring it to its share of the day's calories, or
/// [Dishes.defaultItems] without [targets]. Items are also sides, at the
/// meals they're ticked for, or wherever a main lists them.
///
/// Meal formulas (D-415): a meal that takes recipes also takes the
/// [formulas] for it ([MealFormula.isFor]), each as likely as one of the
/// recipes that fit, half as likely for every time it's planned within the
/// no-repeat days. One comes up only when every part can be filled within
/// the rules; its dishes replace the meal's mains and sides, while its
/// desserts and drinks stay. Its first part is the main: not repeated
/// within the no-repeat days, unless it's the part's only dish and another
/// part varies. The other parts may repeat, those planned longest ago
/// first. With [MainFrom.formulas] nothing else is planned there: then the
/// rules give in as for a main, a part that can't be filled is left short
/// with a warning, and with no formula at all the meal stays empty.
///
/// Targets (D-109, D-140): with [targets] and [Aim.on], a day's goal is
/// its planned meals' part of them ([Aim.goalShare]); each meal wants its
/// share of what the day still lacks ([Aim.shareOf], kept meals counted),
/// each dish its part of the meal ([dishShare]); every pick is weighted by
/// [targetFit]. Once a day is picked, the owner's portions are set
/// ([balanceDay]), and a day still short gets extra sides on meals whose
/// number of sides is left to the recipe (at most 2 more, 3 in all), so
/// days come out close to the targets, not exactly. A weekly budget
/// ([Aim.budgetCents]) weighs every pick by [costFit] against what's left
/// of the plan's share of it, and portions grow only while the plan is
/// within it. Servings are worked out at the end ([settleServings]).
///
/// Food at home (D-420): with [home] and [PlanSettings.useHome] on, every
/// pick is weighted by what the dish would use of the pantry
/// ([homeWeight]), less what the plan's dishes so far took ([HomePool]).
/// What the leftovers list has goes on the plan before anything is cooked,
/// soonest date first: a meal a day, where the leftovers rule sends them
/// (with [UseHome.most] any brunch, lunch or dinner, and from the freezer
/// too), and on meals that ask to eat leftovers and have no meal of the
/// plan to get them from. Never where Must include put a dish.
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
  PlanTargets? targets,
  List<MealFormula> formulas = const [],
  HomeFood? home,
  required int seed,
}) {
  final random = Random(seed);
  final meals = <PlannedMealDraft>[];
  final warnings = <String>[];
  final byId = {for (final r in recipes) r.id: r};
  final aim = settings.aim;
  // The nutrition targets steer only with "Aim at these targets" on.
  final goals = aim.on && targets != null && !targets.isEmpty ? targets : null;
  final shop = shoppingDay ?? period.start;
  int afterShop(Day day) => max(0, day.difference(shop));

  // Every meal of the period to plan, in order, with what it asks for.
  final asks = <MealKey, MealAsk>{};
  for (final day in period.days) {
    for (final slot in MealSlot.values) {
      if (!settings.mealsOn(day).contains(slot)) continue;
      final ask = settings.askAt(day, slot);
      if (!ask.dishes.isNone) asks[(day, slot)] = ask;
    }
  }
  final keptAt = {for (final k in kept) (k.day, k.slot)};

  // "Cook extra for" a meal that isn't ticked (lunch, say) plans that meal
  // anyway, eaten from the leftovers; it stays empty if nothing was cooked.
  final onlyLeftovers = <MealKey>{};
  for (final key in [...asks.keys]) {
    final l = asks[key]!.leftovers;
    if (l == null || l.choice != LeftoverChoice.cookExtra) continue;
    final target = (key.$1.add(l.days), l.slot!);
    if (asks.containsKey(target) || keptAt.contains(target)) continue;
    if (!period.days.contains(target.$1)) continue;
    final ask = settings.askAt(target.$1, target.$2);
    if (ask.dishes.isNone) continue;
    asks[target] = ask;
    onlyLeftovers.add(target);
  }
  final slots = [...asks.keys]
    ..sort((a, b) {
      final byDay = a.$1.difference(b.$1);
      return byDay != 0 ? byDay : a.$2.index - b.$2.index;
    });
  bool isOpen(MealKey k) => asks.containsKey(k) && !keptAt.contains(k);
  LeftoverChoice? choiceAt(MealKey k) => asks[k]?.leftovers?.choice;

  // Leftovers the meals ask for: source → the meal eating them.
  final feeds = <MealKey, MealKey>{};
  final wanted = <MealKey>{};
  // Meals asking for leftovers that no meal of the plan can give them.
  final unfed = <MealKey>[];
  for (final key in slots) {
    final l = asks[key]!.leftovers;
    if (l == null || l.choice != LeftoverChoice.cookExtra) continue;
    if (keptAt.contains(key)) continue;
    final target = (key.$1.add(l.days), l.slot!);
    if (!isOpen(target) ||
        wanted.contains(target) ||
        choiceAt(target) == LeftoverChoice.never ||
        choiceAt(target) == LeftoverChoice.cookExtra) {
      continue;
    }
    feeds[key] = target;
    wanted.add(target);
  }
  for (var i = 0; i < slots.length; i++) {
    final want = slots[i];
    final l = asks[want]!.leftovers;
    if (l == null || l.choice != LeftoverChoice.eatHere) continue;
    if (keptAt.contains(want) || wanted.contains(want)) continue;
    MealKey? source;
    for (var j = i - 1; j >= 0; j--) {
      final s = slots[j];
      if (want.$1.difference(s.$1) > l.days) break;
      final c = choiceAt(s);
      if (_leftoverSources.contains(s.$2) &&
          asks[s]!.dishes.mains > 0 &&
          asks[s]!.dishes.mainFrom != MainFrom.items &&
          !keptAt.contains(s) &&
          !wanted.contains(s) &&
          !feeds.containsKey(s) &&
          c != LeftoverChoice.never &&
          c != LeftoverChoice.eatHere) {
        source = s;
        break;
      }
    }
    if (source == null) {
      unfed.add(want);
    } else {
      feeds[source] = want;
      wanted.add(want);
    }
  }

  // Leftovers waiting for a meal: target → the cooked dishes.
  final claimed = <MealKey, List<PlannedMealDraft>>{};

  // When each recipe was last planned, for repeats.
  // By dish (D-230): another version of it is a repeat too.
  final used = <String, List<Day>>{};
  final dishOf = {for (final r in recipes) r.id: r.dishKey};
  void use(String id, Day day) =>
      used.putIfAbsent(dishOf[id] ?? id, () => []).add(day);
  for (final (day, id) in recentMeals) {
    use(id, day);
  }
  for (final k in kept) {
    if (k.recipeId case final id?) use(id, k.day);
  }

  // What each day has so far, for the targets (D-109): kept meals, then
  // each meal as it's planned. The owner's plate.
  final dayHas = <Day, Nutrients>{};
  void eat(Day day, PlannerRecipe? r, [double portion = 1]) {
    if (r == null) return;
    dayHas[day] = (dayHas[day] ?? Nutrients.zero) + r.nutrients * portion;
  }

  for (final k in kept) {
    eat(k.day, byId[k.recipeId], k.portion);
  }

  // The meals each day has (planned, or kept on the calendar) and the ones
  // taken off it (D-140): what its goal is made of.
  Set<MealSlot> skippedOn(Day day) => {
    for (final k in kept)
      if (k.day == day && k.mode == MealMode.skip) k.slot,
  };
  Set<MealSlot> plannedOn(Day day) => {
    for (final k in asks.keys)
      if (k.$1 == day) k.$2,
    for (final k in kept)
      if (k.day == day) k.slot,
  }..removeAll(skippedOn(day));

  /// The day's goal: its planned meals' part of the targets. Null without.
  PlanTargets? dayGoal(Day day) => goals == null
      ? null
      : goals * aim.goalShare(plannedOn(day), skipped: skippedOn(day));

  /// What the meal at [key] wants: its share of what its day still lacks,
  /// among the day's meals not planned yet. Null without targets.
  PlanTargets? wantAt(MealKey key) {
    final goal = dayGoal(key.$1);
    if (goal == null) return null;
    final day = key.$1;
    var total = 0;
    for (final k in slots.skip(slots.indexOf(key))) {
      if (k.$1 == day && !keptAt.contains(k)) total += aim.shareOf(k.$2);
    }
    final share = total <= 0 ? 1.0 : aim.shareOf(key.$2) / total;
    final has = dayHas[day] ?? Nutrients.zero;
    double? left(double? want, double got) =>
        want == null ? null : max(0.0, want - got) * share;
    return PlanTargets(
      kcal: left(goal.kcal, has.kcal),
      protein: left(goal.protein, has.protein),
      fat: left(goal.fat, has.fat),
      carbs: left(goal.carbs, has.carbs),
    );
  }

  // The budget (D-140): the plan's share of the week's, and how far along
  // it is, in servings of a main ([dishShare]) for every person.
  final planBudget = aim.budgetCents == null
      ? null
      : aim.budgetCents! * period.days.length / 7;
  double mealUnits(Dishes d) =>
      d.mains + (d.sides ?? 1) * 0.3 + d.desserts * 0.3 + d.drinks * 0.1;
  var unitsLeft = 0.0;
  for (final k in slots) {
    if (!keptAt.contains(k)) {
      unitsLeft += asks[k]!.people * mealUnits(asks[k]!.dishes);
    }
  }
  double spent() => meals.fold(
    0.0,
    (sum, m) => m.mode == MealMode.cook
        ? sum + m.servings * (byId[m.recipeId]?.cents ?? 0)
        : sum,
  );

  /// What a serving of a [course] dish may cost to keep within the
  /// budget; null without one.
  double? budgetFor(DishCourse course) => planBudget == null
      ? null
      : max(0.0, planBudget - spent()) /
            max(unitsLeft, 0.3) *
            dishShare(course);

  // What this plan buys already, for sharing ingredients.
  final planned = <String>{
    for (final k in kept)
      if (byId[k.recipeId]?.ingredientNames case final names?) ...names,
  }..removeAll(_staples);

  // The food at home (D-420), less what each dish planned so far takes.
  final useHome = settings.useHome;
  final atHome = home == null || useHome == UseHome.off || home.items.isEmpty
      ? null
      : HomePool(home);

  /// [fit] with what a dish of the meal at [key] would use from home; as
  /// it is without any.
  double Function(PlannerRecipe)? homeFit(
    MealKey key,
    double Function(PlannerRecipe)? fit,
  ) => atHome == null
      ? fit
      : (r) =>
            (fit?.call(r) ?? 1) *
            homeWeight(atHome.use(r.id, asks[key]!.people, key.$1), useHome);

  /// The recipes of [pool] that may be a [course] dish of the meal at
  /// [key], with its limits and what it leaves out (see [_candidates]);
  /// [eatenOn]: the meal its leftovers are eaten at, which mustn't leave it
  /// out either.
  List<(PlannerRecipe, String?)> candidates(
    List<PlannerRecipe> pool,
    MealKey key, {
    DishCourse course = DishCourse.main,
    required bool repeatsOk,
    int? keepFor,
    MealKey? eatenOn,
    int? daysAfterShop,
    bool included = false,
    bool inFormula = false,
  }) {
    final (day, slot) = key;
    final ask = asks[key]!;
    final later = eatenOn == null ? null : asks[eatenOn];
    return _candidates(
      pool,
      settings,
      day,
      slot,
      ask.limits,
      ask.effort,
      later == null ? ask.leaveOut : ask.leaveOut.plus(later.leaveOut),
      course: course,
      repeatsOk: repeatsOk,
      used: used,
      keepFor: keepFor,
      daysAfterShop: daysAfterShop,
      prepMinutes: now == null
          ? null
          : slot.timeOn(day).difference(now).inMinutes,
      included: included,
      inFormula: inFormula,
    );
  }

  // Must include: mains reserved before anything else is planned. One
  // naming a meal goes on every open meal it names (D-120); one naming
  // none, on one open meal it fits. Those naming a meal go first, so the
  // others can go where nothing is reserved yet.
  final includes = [
    ...settings.includesIn(period).where((i) => i.slot != null),
    ...settings.includesIn(period).where((i) => i.slot == null),
  ];
  final included = {for (final i in includes) i.id};
  final reserved = <MealKey, List<_Reserved>>{};
  void reserve(MealKey key, _Choice choice, {required bool onThisMeal}) {
    reserved.putIfAbsent(key, () => []).add((
      choice: choice,
      onThisMeal: onThisMeal,
    ));
    planned.addAll(choice.recipe.ingredientNames.difference(_staples));
    atHome?.take(choice.recipe.id, asks[key]!.people, key.$1);
  }

  bool holds(MealKey key, String id) =>
      reserved[key]?.any((r) => r.choice.recipe.id == id) ?? false;
  for (final (:id, day: onDay, slot: onSlot) in includes) {
    final recipe = byId[id];
    if (recipe == null) continue;
    // The ways to cook it that fit the meal at [key].
    List<String?> fitsAt(MealKey key, {required bool storage}) => [
      for (final (_, variantId) in candidates(
        [recipe],
        key,
        repeatsOk: true,
        keepFor: feeds[key]?.$1.difference(key.$1),
        eatenOn: feeds[key],
        daysAfterShop: storage ? afterShop(key.$1) : null,
        included: true,
      ))
        variantId,
    ];
    // The open meals it may go on, for one with leftovers of its own
    // ([wanted]) or only leftovers is cooked for elsewhere.
    bool open(MealKey key) =>
        (onDay == null || key.$1 == onDay) &&
        (onSlot == null || key.$2 == onSlot) &&
        asks[key]!.dishes.mains > 0 &&
        !keptAt.contains(key) &&
        !onlyLeftovers.contains(key);
    const why = "(its meal type, a time or effort limit, or what's left out)";

    if (onSlot != null) {
      // Every such meal (D-120): every lunch, or that day's lunch. A
      // meal eating leftovers can't have it.
      final missed = <MealKey>[];
      final meals = [
        for (final key in slots)
          if (open(key) && !holds(key, id)) key,
      ];
      for (final key in meals) {
        var storageRelaxed = false;
        var ways = wanted.contains(key)
            ? const <String?>[]
            : fitsAt(key, storage: true);
        if (ways.isEmpty && !wanted.contains(key)) {
          storageRelaxed = true;
          ways = fitsAt(key, storage: false);
        }
        if (ways.isEmpty) {
          missed.add(key);
          continue;
        }
        reserve(key, (
          recipe: recipe,
          variantId: ways[random.nextInt(ways.length)],
          storageRelaxed: storageRelaxed,
        ), onThisMeal: true);
      }
      if (missed.isNotEmpty) {
        final meal = onSlot.label.toLowerCase();
        final where = missed.length == 1
            ? _mealOn(missed.single)
            : missed.length == meals.length
            ? 'any $meal of this plan'
            : '$meal on ${missed.map((k) => shortDate(k.$1)).join(', ')}';
        warnings.add("${recipe.title} didn't fit $where $why.");
      }
      continue;
    }

    // One meal: none if a kept meal has it already.
    if (kept.any(
      (k) =>
          k.recipeId == id &&
          (onDay == null ? period.contains(k.day) : k.day == onDay),
    )) {
      continue;
    }
    List<(MealKey, String?)> fitting({required bool storage}) {
      List<(MealKey, String?)> among(bool Function(MealKey) where) => [
        for (final key in slots)
          if (open(key) && !wanted.contains(key) && where(key))
            for (final variantId in fitsAt(key, storage: storage))
              (key, variantId),
      ];
      // A meal with nothing reserved; else beside what is.
      final free = among((k) => !reserved.containsKey(k));
      return free.isNotEmpty ? free : among((k) => !holds(k, id));
    }

    var storageRelaxed = false;
    var options = fitting(storage: true);
    if (options.isEmpty) {
      storageRelaxed = true;
      options = fitting(storage: false);
    }
    if (options.isEmpty) {
      final where = onDay == null
          ? 'any meal of this plan'
          : 'any meal on ${shortDate(onDay)}';
      warnings.add("${recipe.title} didn't fit $where $why.");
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
    reserve(key, (
      recipe: recipe,
      variantId: variantId,
      storageRelaxed: storageRelaxed,
    ), onThisMeal: false);
  }

  // Leftovers at home (D-420), before anything is cooked.
  final eatUp = <MealKey, List<HomeLeftover>>{};
  if (home != null && useHome != UseHome.off) {
    var there = [
      for (final l in home.leftovers)
        if (byId.containsKey(l.recipeId) &&
            (useHome == UseHome.most || !l.frozen))
          l,
    ]..sort(HomeLeftover.byDate);

    /// Whether leftovers of its own go on the meal at [key].
    bool takesLeftovers(MealKey key) {
      final (day, slot) = key;
      final dishes = asks[key]!.dishes;
      if (!isOpen(key) ||
          reserved.containsKey(key) ||
          wanted.contains(key) ||
          feeds.containsKey(key) ||
          dishes.mains == 0 ||
          dishes.mainFrom == MainFrom.items ||
          choiceAt(key) == LeftoverChoice.never ||
          choiceAt(key) == LeftoverChoice.cookExtra) {
        return false;
      }
      // Lunch is over by the evening.
      if (now != null &&
          slot.timeOn(day).add(const Duration(hours: 2)).isBefore(now)) {
        return false;
      }
      if (unfed.contains(key)) return true;
      // Leftovers nobody asked for don't take a formula's place (D-415).
      if (dishes.mainFrom == MainFrom.formulas) return false;
      return useHome == UseHome.most
          ? settings.leftovers != LeftoverRule.off &&
                _leftoverSources.contains(slot)
          : slot == settings.leftovers.targetFor(settings.mealsOn(day));
    }

    for (final key in slots) {
      if (there.isEmpty || !takesLeftovers(key)) continue;
      final (day, slot) = key;
      final people = asks[key]!.people.toDouble();
      bool fits(HomeLeftover l) =>
          l.servings >= people - 1e-9 &&
          l.goodOn(day) &&
          !_leavesOut(asks[key]!.leaveOut, byId[l.recipeId]!);
      final main = there.where((l) {
        final r = byId[l.recipeId]!;
        return fits(l) &&
            !r.sideOnly &&
            (fitsMeal(r, slot) ||
                (_leftoverSources.contains(slot) &&
                    (fitsMeal(r, MealSlot.lunch) ||
                        fitsMeal(r, MealSlot.dinner)))) &&
            // Not the same dish twice in a day.
            !eatUp.entries.any(
              (e) =>
                  e.key.$1 == day &&
                  e.value.any((x) => x.recipeId == l.recipeId),
            );
      }).firstOrNull;
      if (main == null) continue;
      final meal = [
        main,
        for (final l in there)
          if (l.cookedOn == main.cookedOn &&
              l.cookedFor == main.cookedFor &&
              byId[l.recipeId]!.sideOnly &&
              fits(l))
            l,
      ];
      eatUp[key] = meal;
      // Not cooked fresh a few days before or after it either.
      for (final l in meal) {
        use(l.recipeId, day);
      }
      there = [for (final l in there) meal.contains(l) ? l.less(people) : l];
    }
  }
  for (final want in unfed) {
    if (eatUp.containsKey(want)) continue;
    warnings.add(
      'No meal before ${_mealOn(want)} to make leftovers from: '
      "it's cooked fresh.",
    );
  }

  // Nor another version of an included dish (D-230).
  final includedDishes = {for (final id in included) byId[id]?.dishKey ?? id};
  final others = included.isEmpty
      ? recipes
      : [
          for (final r in recipes)
            if (!includedDishes.contains(r.dishKey)) r,
        ];

  /// Whether a dish in [ids] is [r]'s: one meal never gets two versions of
  /// a dish (D-230).
  bool hasDish(Set<String> ids, PlannerRecipe r) =>
      ids.contains(r.id) ||
      (r.dishId != null && ids.any((id) => dishOf[id] == r.dishId));

  /// Those of [options] planned longest ago, seen from [day].
  List<(PlannerRecipe, String?)> longestAgo(
    List<(PlannerRecipe, String?)> options,
    Day day,
  ) {
    int gap((PlannerRecipe, String?) o) => (used[o.$1.dishKey] ?? const <Day>[])
        .map((d) => d.difference(day).abs())
        .fold(1 << 30, min);
    final longest = options.map(gap).reduce(max);
    return [
      for (final o in options)
        if (gap(o) == longest) o,
    ];
  }

  var warnedRepeats = false;

  /// A main for the meal at [key] (besides [inMeal]), giving in on the
  /// rules in [_tiers] order; null when nothing fits at all. [fit]: how
  /// well each suits the targets (D-109). [only]: a formula's main part
  /// (D-415), whose repeats need no warning.
  _Choice? pickMain(
    MealKey key,
    Set<String> inMeal, {
    double Function(PlannerRecipe)? fit,
    bool Function(PlannerRecipe)? only,
  }) {
    final day = key.$1;
    final daysAfter = afterShop(day);
    // A meal some later meal has leftovers from: its dish must keep until
    // then.
    final asked = feeds[key];
    final keepFor = asked?.$1.difference(day);
    final pool = [
      for (final r in others)
        if (!hasDish(inMeal, r) && (only == null || only(r))) r,
    ];
    var options = const <(PlannerRecipe, String?)>[];
    var relaxed = _tiers.first;
    for (final tier in _tiers) {
      if (tier.leftovers && keepFor == null) continue;
      options = candidates(
        pool,
        key,
        // A formula names its dishes: any recipe, whatever its meal.
        course: only == null ? DishCourse.main : DishCourse.side,
        inFormula: only != null,
        repeatsOk: tier.repeats,
        keepFor: tier.leftovers ? null : keepFor,
        eatenOn: tier.leftovers ? null : asked,
        daysAfterShop: tier.storage ? null : daysAfter,
      );
      relaxed = tier;
      if (options.isNotEmpty) break;
    }
    if (options.isEmpty) return null;
    if (relaxed.repeats) {
      if (!warnedRepeats && only == null) {
        warnedRepeats = true;
        warnings.add(
          'Not enough recipes to avoid repeats: some come up more than '
          'once.',
        );
      }
      // Repeat what was planned longest ago, not any recipe at random
      // (D-049): late in a long period, food storage leaves few recipes.
      options = longestAgo(options, day);
    }
    if (relaxed.leftovers && inMeal.isEmpty) {
      // Nothing keeps that long: the asked-for meal is cooked fresh.
      feeds.remove(key);
      warnings.add(
        'Nothing for ${_mealOn(key)} keeps $keepFor days: '
        "${_mealOn(asked!)} is cooked fresh, not leftovers.",
      );
    }
    final (recipe, variantId) = _pick(
      options,
      settings,
      period,
      planned,
      daysAfter,
      random,
      fit: homeFit(key, fit),
    );
    return (
      recipe: recipe,
      variantId: variantId,
      storageRelaxed: relaxed.storage,
    );
  }

  /// Up to [count] [course] dishes for the meal at [key], none in
  /// [inMeal]: what keeps as long as the meal's leftovers and hasn't come
  /// up lately first, then the rest. Fewer when fewer fit. [only]: a part
  /// of a formula (D-415), whose repeats are those planned longest ago.
  List<_Choice> pickExtras(
    MealKey key,
    DishCourse course,
    int count,
    Set<String> inMeal, {
    double Function(PlannerRecipe)? fit,
    bool Function(PlannerRecipe)? only,
  }) {
    final day = key.$1;
    final daysAfter = afterShop(day);
    final asked = feeds[key];
    final keepFor = asked?.$1.difference(day);
    final picked = <_Choice>[];
    final taken = {...inMeal};
    for (var n = 0; n < count; n++) {
      final pool = [
        for (final r in others)
          if (!hasDish(taken, r) && (only == null || only(r))) r,
      ];
      var options = const <(PlannerRecipe, String?)>[];
      var storageRelaxed = false;
      search:
      for (final storage in const [true, false]) {
        for (final keep in [?keepFor, null]) {
          for (final repeatsOk in const [false, true]) {
            options = candidates(
              pool,
              key,
              course: course,
              inFormula: only != null,
              repeatsOk: repeatsOk,
              keepFor: keep,
              eatenOn: keep == null ? null : asked,
              daysAfterShop: storage ? daysAfter : null,
            );
            storageRelaxed = !storage;
            if (options.isEmpty) continue;
            if (only != null && repeatsOk) options = longestAgo(options, day);
            break search;
          }
        }
      }
      if (options.isEmpty) break;
      final (recipe, variantId) = _pick(
        options,
        settings,
        period,
        planned,
        daysAfter,
        random,
        fit: homeFit(key, fit),
      );
      picked.add((
        recipe: recipe,
        variantId: variantId,
        storageRelaxed: storageRelaxed,
      ));
      taken.add(recipe.id);
    }
    return picked;
  }

  // Sides planned so far: [pickSides] takes others first, so a week's
  // sides vary.
  final sidesPlanned = <String>{};

  /// Up to [count] sides for [main] at the meal at [key], none in
  /// [inMeal] ([pickSides], D-115): among what keeps as long as the meal's
  /// leftovers and keeps from the shop first, then giving in on those.
  List<_Choice> pickSidesFor(
    MealKey key,
    PlannerRecipe main,
    int count, {
    required bool fromList,
    required Set<String> inMeal,
    double Function(PlannerRecipe)? fit,
  }) {
    final day = key.$1;
    final asked = feeds[key];
    final keepFor = asked?.$1.difference(day);
    final picked = <_Choice>[];
    final taken = {...inMeal, main.id};
    for (final storage in const [true, false]) {
      for (final keep in [?keepFor, null]) {
        if (picked.length >= count) return picked;
        final options = {
          for (final (r, variantId) in candidates(
            [
              for (final r in others)
                if (!hasDish(taken, r)) r,
            ],
            key,
            course: DishCourse.side,
            repeatsOk: true,
            keepFor: keep,
            eatenOn: keep == null ? null : asked,
            daysAfterShop: storage ? afterShop(day) : null,
          ))
            // A single item at the meals it's ticked for, or where the
            // main lists it (D-108).
            if (!r.isItem ||
                (!r.isDrinkItem &&
                    (itemFits(r, key.$2) ||
                        main.goesWithRecipeIds.contains(r.id))))
              r.id: (r, variantId),
        };
        final sides = pickSides(
          main: main,
          count: count - picked.length,
          fromList: fromList,
          candidates: [for (final (r, _) in options.values) r],
          rng: random,
          alreadyUsed: sidesPlanned,
          weigh: homeFit(key, fit),
        );
        for (final side in sides) {
          picked.add((
            recipe: side,
            variantId: options[side.id]!.$2,
            storageRelaxed: !storage,
          ));
          taken.add(side.id);
        }
      }
    }
    return picked;
  }

  /// The single items that make the meal at [key] (D-108), none in
  /// [inMeal]: [count] of them, or (null) as many as come near [want]
  /// calories, or [Dishes.defaultItems] without [want]. Food that keeps
  /// first. [fit] weighs a counted pick against the targets.
  List<_Choice> pickItems(
    MealKey key,
    int? count,
    Set<String> inMeal, {
    double? want,
    double? wantProtein,
    double Function(PlannerRecipe)? fit,
  }) {
    final day = key.$1;
    final daysAfter = afterShop(day);
    var options = const <(PlannerRecipe, String?)>[];
    var storageRelaxed = false;
    for (final storage in const [true, false]) {
      options = candidates(
        [
          for (final r in others)
            if (!hasDish(inMeal, r)) r,
        ],
        key,
        course: DishCourse.item,
        repeatsOk: true,
        daysAfterShop: storage ? daysAfter : null,
      );
      storageRelaxed = !storage;
      if (options.isNotEmpty) break;
    }
    final picked = <_Choice>[];
    final taken = <String>{};
    _Choice choice((PlannerRecipe, String?) o) =>
        (recipe: o.$1, variantId: o.$2, storageRelaxed: storageRelaxed);
    final toFill = count == null ? want : null;
    if (toFill == null) {
      final n = count ?? Dishes.defaultItems;
      while (picked.length < n) {
        final left = [
          for (final o in options)
            if (!taken.contains(o.$1.id)) o,
        ];
        if (left.isEmpty) break;
        final o = _pick(
          left,
          settings,
          period,
          planned,
          daysAfter,
          random,
          fit: homeFit(key, fit),
        );
        picked.add(choice(o));
        taken.add(o.$1.id);
      }
      return picked;
    }
    // Fill to the calories (the owner: "plan adds items until target
    // hit"): items with calories, none that goes well past what's left.
    var total = 0.0;
    var protein = 0.0;
    while (picked.length < Dishes.mostItems && total < toFill * 0.9) {
      final rest = toFill - total;
      final left = [
        for (final o in options)
          if (!taken.contains(o.$1.id) &&
              (o.$1.kcal ?? 0) > 0 &&
              (picked.isEmpty || o.$1.kcal! <= rest * 1.25))
            o,
      ];
      if (left.isEmpty) break;
      final o = _pick(
        left,
        settings,
        period,
        planned,
        daysAfter,
        random,
        fit: homeFit(
          key,
          (r) => targetFit(
            r.kcal,
            r.protein,
            want: rest,
            wantProtein: wantProtein == null ? null : wantProtein - protein,
            spread: 0.6,
          ),
        ),
      );
      picked.add(choice(o));
      taken.add(o.$1.id);
      total += o.$1.kcal!;
      protein += o.$1.protein ?? 0;
    }
    return picked;
  }

  // When each formula was planned here, so none takes over.
  final formulaDays = <String, List<Day>>{};

  /// What [p] can be at a [slot] meal, before any rule.
  List<PlannerRecipe> choicesOf(FormulaPart p, MealSlot slot) => [
    for (final r in others)
      if (p.takes(r, slot)) r,
  ];

  /// Whether every part of [f] can be filled at the meal at [key] without
  /// giving in on a rule: food that keeps from the shop, a main that keeps
  /// as long as the meal's leftovers, and no main planned within the
  /// no-repeat days, unless it's the only one and another part varies.
  bool fillsFormula(MealFormula f, MealKey key) {
    final (day, slot) = key;
    final asked = feeds[key];
    final choices = [for (final p in f.parts) choicesOf(p, slot)];
    final varies = f.parts.indexed.any(
      (e) => choices[e.$1].length > e.$2.count,
    );
    // The dishes that fit each of the meal's places.
    final places = <Set<String>>[];
    for (final (i, p) in f.parts.indexed) {
      final main = i == 0;
      final fits = candidates(
        choices[i],
        key,
        course: DishCourse.side,
        inFormula: true,
        repeatsOk: !main || (varies && choices[i].length <= p.count),
        keepFor: main ? asked?.$1.difference(day) : null,
        eatenOn: main ? asked : null,
        daysAfterShop: afterShop(day),
      );
      final dishes = {for (final (r, _) in fits) r.dishKey};
      if (dishes.length < p.count) return false;
      places.addAll([for (var n = 0; n < p.count; n++) dishes]);
    }
    return _eachItsOwn(places);
  }

  /// The formula for the meal at [key], or null for a recipe as always.
  /// With [only] ([MainFrom.formulas]): null when none fits at all.
  MealFormula? chooseFormula(MealKey key, {required bool only}) {
    final (day, slot) = key;
    // A fixed order, so the same seed gives the same plan.
    final forMeal = [
      for (final f in formulas)
        if (f.isFor(slot)) f,
    ]..sort((a, b) => a.id.compareTo(b.id));
    if (forMeal.isEmpty) return null;
    var options = [
      for (final f in forMeal)
        if (fillsFormula(f, key)) f,
    ];
    if (options.isEmpty && only) {
      // Any that has a main, at worst with food that may not keep.
      options = [
        for (final f in forMeal)
          if (candidates(
            choicesOf(f.parts.first, slot),
            key,
            course: DishCourse.side,
            inFormula: true,
            repeatsOk: true,
          ).isNotEmpty)
            f,
      ];
    }
    if (options.isEmpty) return null;
    // Against the recipes that fit within the rules: each formula is as
    // likely as the average one of them.
    final asked = feeds[key];
    final rivals = only
        ? const <(PlannerRecipe, String?)>[]
        : candidates(
            others,
            key,
            repeatsOk: false,
            keepFor: asked?.$1.difference(day),
            eatenOn: asked,
            daysAfterShop: afterShop(day),
          );
    final recipes = _weights(
      rivals,
      settings,
      period,
      planned,
      afterShop(day),
    ).fold(0.0, (a, b) => a + b);
    final dishes = {for (final (r, _) in rivals) r.dishKey}.length;
    final average = recipes <= 0 ? 1.0 : recipes / dishes;
    final weights = [
      for (final f in options)
        average *
            pow(
              0.5,
              (formulaDays[f.id] ?? const <Day>[])
                  .where((d) => d.difference(day).abs() < settings.noRepeatDays)
                  .length,
            ),
    ];
    var at =
        random.nextDouble() * (recipes + weights.fold(0.0, (a, b) => a + b));
    for (final (i, f) in options.indexed) {
      at -= weights[i];
      if (at < 0) return f;
    }
    return recipes <= 0 ? options.last : null;
  }

  void warnStorage(
    MealKey key,
    _Choice choice, {
    required bool mustInclude,
    bool onThisMeal = false,
    DishCourse course = DishCourse.main,
  }) {
    if (!choice.storageRelaxed) return;
    final recipe = choice.recipe;
    final spoils = storageFor(recipe.perishables, afterShop(key.$1)).spoils;
    if (spoils.isEmpty) return;
    final least = spoils.map((p) => p.life.days).reduce(min);
    // "may not keep": right for "cucumber" and "green onions" alike.
    final keeps =
        '${perishableNames(spoils)} may not keep until then: about '
        '${least == 1 ? '1 day' : '$least days'} from the shop.';
    warnings.add(
      onThisMeal
          ? '${recipe.title} is on ${_mealOn(key)} as asked, but its $keeps'
          : mustInclude
          ? '${recipe.title} is on the earliest meal it fits, '
                '${_mealOn(key)}, but its $keeps'
          : course == DishCourse.main
          ? 'Nothing fits ${_mealOn(key)} with food that keeps. '
                "${recipe.title}'s $keeps"
          : 'No ${course.label.toLowerCase()} that keeps fits '
                "${_mealOn(key)}. ${recipe.title}'s $keeps",
    );
  }

  String fewer(int got, int asked, DishCourse course, MealKey key) {
    final name = course.label.toLowerCase();
    return got == 0
        ? 'No ${asked == 1 ? '$name fits' : '${name}s fit'} ${_mealOn(key)}.'
        : 'Only $got of $asked ${name}s fit ${_mealOn(key)}.';
  }

  // What the end of a day needs to know of each meal planned on it.
  final mealInfo = <MealKey, _MealInfo>{};

  /// Leftovers claimed but not planned yet, for [settleServings].
  Map<DishKey, double> pending() => {
    for (final e in claimed.entries)
      for (final d in e.value) d.dish: eaters(asks[e.key]!.people, 1),
  };

  /// The end of [day] (D-140): the owner's portions, and extra sides while
  /// the day is short of its goal.
  void finishDay(Day day) {
    final goal = dayGoal(day);
    if (goal == null) return;
    final keys = [
      for (final k in slots)
        if (k.$1 == day && mealInfo.containsKey(k)) k,
    ];
    if (keys.isEmpty) return;
    List<PlannedMealDraft> dishesOf(MealKey k) => [
      for (final m in meals)
        if (m.key == k) m,
    ];
    final keptToday = [
      for (final k in kept)
        if (k.day == day && k.mode != MealMode.skip) k,
    ];
    // What the budget has to spare by the end of this day.
    final i = period.days.indexOf(day);
    final spare = planBudget == null
        ? null
        : planBudget * (i + 1) / period.days.length - spent();
    final full = <MealKey>{};
    var portions = <MealKey, double>{};
    for (var round = 0; round < 8; round++) {
      final dayMeals = [
        for (final k in keptToday)
          DayMeal(k.slot, [byId[k.recipeId]], portion: k.portion, fixed: true),
        for (final k in keys)
          DayMeal(
            k.$2,
            [for (final d in dishesOf(k)) byId[d.recipeId]],
            fixed:
                mealInfo[k]!.items ||
                mealInfo[k]!.eatenOut ||
                eatUp.containsKey(k),
            people: asks[k]!.people,
          ),
      ];
      final b = balanceDay(
        aim: aim,
        dayGoal: goal,
        planned: plannedOn(day),
        meals: dayMeals,
        spare: spare,
      );
      portions = {
        for (final (j, k) in keys.indexed) k: b.portions[keptToday.length + j],
      };
      final g = b.goal;
      // Short of protein alone only while there's room for calories: a
      // side then would only make the portions smaller (L-151).
      final roomForKcal = g.kcal == null || b.total.kcal < g.kcal!;
      final short =
          (g.kcal != null && b.total.kcal < g.kcal! * 0.9) ||
          (roomForKcal &&
              g.protein != null &&
              b.total.protein < g.protein! * 0.9);
      if (!short) break;
      // A side more on the biggest meal that may have one: its number of
      // sides left to its recipe, no leftovers, a main, room for it.
      final open = [
        for (final k in keys)
          if (mealInfo[k]! case final m
              when !m.items &&
                  !m.formula &&
                  !m.linked &&
                  m.main != null &&
                  !m.eatenOut &&
                  asks[k]!.dishes.sides == null &&
                  m.extra < 2 &&
                  m.sides < 3 &&
                  !full.contains(k) &&
                  dayMeals[keptToday.length + keys.indexOf(k)].known)
            k,
      ]..sort((a, b) => aim.shareOf(b.$2) - aim.shareOf(a.$2));
      if (open.isEmpty) break;
      final key = open.first;
      final m = mealInfo[key]!;
      final ask = asks[key]!;
      double? lack(double? want, double got) =>
          want == null || got >= want ? null : want - got;
      final perServing = budgetFor(DishCourse.side);
      final ds = dishesOf(key);
      final picked = pickSidesFor(
        key,
        m.main!,
        1,
        fromList: ask.dishes.sidesFromList,
        inMeal: {for (final d in ds) ?d.recipeId},
        fit: (r) =>
            targetFit(
              r.kcal,
              r.protein,
              want: lack(g.kcal, b.total.kcal),
              wantProtein: lack(g.protein, b.total.protein),
              fat: r.fat,
              wantFat: lack(g.fat, b.total.fat),
              carbs: r.carbs,
              wantCarbs: lack(g.carbs, b.total.carbs),
              spread: 0.6,
            ) *
            (perServing == null ? 1 : costFit(r.cents, perServing)),
      );
      if (picked.isEmpty) {
        full.add(key);
        continue;
      }
      final c = picked.first;
      warnStorage(key, c, mustInclude: false, course: DishCourse.side);
      use(c.recipe.id, day);
      planned.addAll(c.recipe.ingredientNames.difference(_staples));
      sidesPlanned.add(c.recipe.id);
      atHome?.take(c.recipe.id, ask.people, day);
      unitsLeft -= ask.people * dishShare(DishCourse.side);
      meals.insert(
        meals.indexOf(ds.last) + 1,
        PlannedMealDraft(
          day: day,
          slot: key.$2,
          mode: MealMode.cook,
          recipeId: c.recipe.id,
          variantId: c.variantId,
          servings: ask.people,
          people: ask.people,
          position: ds.map((d) => d.position).reduce(max) + 1,
          course: DishCourse.side,
        ),
      );
      mealInfo[key] = m.withSide();
    }
    for (var j = 0; j < meals.length; j++) {
      final m = meals[j];
      if (portions[m.key] case final p? when p != m.portion) {
        meals[j] = m.copyWith(portion: p);
      }
    }
    final settled = settleServings(meals, more: pending());
    meals
      ..clear()
      ..addAll(settled);
  }

  Day? lastDay;
  for (final key in slots) {
    if (lastDay != null && key.$1 != lastDay) finishDay(lastDay);
    lastDay = key.$1;
    if (keptAt.contains(key)) continue;
    final (day, slot) = key;
    final ask = asks[key]!;
    if (claimed.remove(key) case final source?) {
      for (final d in source) {
        meals.add(
          PlannedMealDraft(
            day: day,
            slot: slot,
            mode: MealMode.leftovers,
            recipeId: d.recipeId,
            variantId: d.variantId,
            servings: ask.people,
            people: ask.people,
            leftoverOf: d.key,
            position: d.position,
            course: d.course,
          ),
        );
        eat(day, byId[d.recipeId]);
        unitsLeft -= ask.people * dishShare(d.course);
      }
      mealInfo[key] = const _MealInfo(linked: true);
      continue;
    }
    if (onlyLeftovers.contains(key)) continue;
    if (eatUp[key] case final there?) {
      for (final (i, l) in there.indexed) {
        final r = byId[l.recipeId]!;
        meals.add(
          PlannedMealDraft(
            day: day,
            slot: slot,
            mode: MealMode.leftovers,
            recipeId: r.id,
            servings: ask.people,
            people: ask.people,
            madeMealId: l.mealId,
            position: i,
            course: i == 0 ? DishCourse.main : DishCourse.side,
          ),
        );
        eat(day, r);
      }
      unitsLeft -= ask.people * mealUnits(ask.dishes);
      mealInfo[key] = const _MealInfo(linked: true);
      continue;
    }

    final dishes = ask.dishes;
    final chosen = <(_Choice, DishCourse)>[];
    final inMeal = <String>{};
    final want = wantAt(key);
    var mealHas = Nutrients.zero;
    // [reserved]: its food was taken from what's at home then.
    void add(_Choice c, DishCourse course, {bool reserved = false}) {
      chosen.add((c, course));
      inMeal.add(c.recipe.id);
      if (!reserved) atHome?.take(c.recipe.id, ask.people, day);
      mealHas += c.recipe.nutrients;
      unitsLeft -= ask.people * dishShare(course);
    }

    /// How a dish of [course] suits the targets (D-109, D-140) when [units]
    /// of dishes ([dishShare]) are still to pick, this one among them, and
    /// the budget; null without either.
    double Function(PlannerRecipe)? fitFor(
      DishCourse course,
      double Function(PlannerRecipe) units,
    ) {
      final perServing = budgetFor(course);
      if (want == null && perServing == null) return null;
      double? left(double? w, double got) =>
          w == null ? null : max(0.0, w - got);
      final kcalLeft = left(want?.kcal, mealHas.kcal);
      final proteinLeft = left(want?.protein, mealHas.protein);
      final fatLeft = left(want?.fat, mealHas.fat);
      final carbsLeft = left(want?.carbs, mealHas.carbs);
      return (r) {
        final part = dishShare(course) / max(units(r), dishShare(course));
        double? of(double? x) => x == null ? null : x * part;
        return (want == null
                ? 1.0
                : targetFit(
                    r.kcal,
                    r.protein,
                    want: of(kcalLeft),
                    wantProtein: of(proteinLeft),
                    fat: r.fat,
                    wantFat: of(fatLeft),
                    carbs: r.carbs,
                    wantCarbs: of(carbsLeft),
                  )) *
            (perServing == null ? 1 : costFit(r.cents, perServing));
      };
    }

    // A meal's usual drink (D-210) only when one could be had: none in
    // the library for this meal leaves the rest of it as without one.
    final usualDrink =
        dishes.drinks == Dishes.usualAt(slot).drinks && ask.drinkIds.isEmpty;
    final drinks =
        usualDrink &&
            !recipes.any(
              (r) =>
                  r.canBe(DishCourse.drink) && (!r.isItem || itemFits(r, slot)),
            )
        ? 0
        : dishes.drinks;
    final extrasUnits =
        dishes.desserts * dishShare(DishCourse.dessert) +
        max(drinks, ask.drinkIds.length) * dishShare(DishCourse.drink);

    // A meal of single items (D-108), in place of its mains; "Either"
    // tosses a coin. A Must include there makes it a recipe meal.
    final itemsMeal =
        dishes.mains > 0 &&
        !reserved.containsKey(key) &&
        switch (dishes.mainFrom) {
          MainFrom.recipe || MainFrom.formulas => false,
          MainFrom.items => true,
          MainFrom.either => random.nextDouble() < 0.5,
        };
    var madeOfItems = false;
    if (itemsMeal) {
      final sideUnits = (dishes.sides ?? 0) * dishShare(DishCourse.side);
      final items = pickItems(
        key,
        dishes.items,
        inMeal,
        want: want?.kcal == null
            ? null
            : want!.kcal! / (1 + sideUnits + extrasUnits),
        wantProtein: want?.protein == null
            ? null
            : want!.protein! / (1 + sideUnits + extrasUnits),
        fit: fitFor(
          DishCourse.item,
          (_) =>
              (dishes.items ?? Dishes.defaultItems) + sideUnits + extrasUnits,
        ),
      );
      for (final c in items) {
        warnStorage(key, c, mustInclude: false, course: DishCourse.item);
        add(c, DishCourse.item);
      }
      madeOfItems = items.isNotEmpty;
      if (!madeOfItems && dishes.mainFrom == MainFrom.items) {
        warnings.add('No simple foods fit ${_mealOn(key)}.');
      }
    }

    // Its mains: not for a meal of single items, nor for one asking for
    // items only when none fit; "Either" falls back on a recipe.
    // Must include mains first, all of them even past the meal's number
    // (the owner: both every day, D-120).
    final recipeMain =
        !itemsMeal || (!madeOfItems && dishes.mainFrom == MainFrom.either);
    final mustHave = reserved[key] ?? const <_Reserved>[];

    // A meal formula in place of its mains and sides (D-415); a Must
    // include there makes it a recipe meal, as with single items.
    final mayBeFormula = recipeMain && dishes.mains > 0 && mustHave.isEmpty;
    final onlyFormulas = dishes.mainFrom == MainFrom.formulas;
    final formula = mayBeFormula
        ? chooseFormula(key, only: onlyFormulas)
        : null;
    if (mayBeFormula && onlyFormulas && formula == null) {
      warnings.add('No meal formula fits ${_mealOn(key)}.');
      continue;
    }
    // Which part of the formula each dish is.
    final partOf = <String, int>{};
    if (formula != null) {
      final parts = formula.parts;
      final choices = [for (final p in parts) choicesOf(p, slot)];
      int spare(int i) => choices[i].length - parts[i].count;
      // The dishes a part can't do without aren't another part's pick.
      final needed = {
        for (var i = 0; i < parts.length; i++)
          if (spare(i) <= 0)
            for (final r in choices[i]) r.id,
      };
      // The main first, then the parts with the least to spare.
      final order = [
        0,
        ...[for (var i = 1; i < parts.length; i++) i]
          ..sort((a, b) => spare(a) != spare(b) ? spare(a) - spare(b) : a - b),
      ];
      double unitsOf(int i) =>
          parts[i].count *
          dishShare(i == 0 ? DishCourse.main : DishCourse.side);
      var units = extrasUnits;
      for (final i in order) {
        units += unitsOf(i);
      }
      var missing = 0;
      for (final i in order) {
        final p = parts[i];
        bool takes(PlannerRecipe r) =>
            p.takes(r, slot) && (spare(i) <= 0 || !needed.contains(r.id));
        final toFill = units;
        final share = i == 0 ? DishCourse.main : DishCourse.side;
        final fit = fitFor(share, (_) => toFill);
        final List<_Choice> got;
        if (i == 0) {
          got = [];
          while (got.length < p.count) {
            final c = pickMain(
              key,
              {...inMeal, for (final g in got) g.recipe.id},
              fit: fit,
              only: takes,
            );
            if (c == null) break;
            got.add(c);
          }
        } else {
          got = pickExtras(key, share, p.count, inMeal, fit: fit, only: takes);
        }
        for (final c in got) {
          warnStorage(key, c, mustInclude: false, course: share);
          add(c, _courseIn(c.recipe, main: i == 0));
          partOf[c.recipe.id] = i;
          if (i > 0) sidesPlanned.add(c.recipe.id);
        }
        missing += p.count - got.length;
        units -= unitsOf(i);
      }
      // In the formula's own order.
      chosen.sort((a, b) => partOf[a.$1.recipe.id]! - partOf[b.$1.recipe.id]!);
      if (missing > 0) {
        warnings.add(
          'Not enough to pick from for ${formula.name}: ${_mealOn(key)} is '
          '${missing == 1 ? '1 dish' : '$missing dishes'} short.',
        );
      }
      formulaDays.putIfAbsent(formula.id, () => []).add(day);
    }

    final mainCount = max(dishes.mains, mustHave.length);
    for (var m = 0; recipeMain && formula == null && m < mainCount; m++) {
      final mustInclude = m < mustHave.length;
      final mainsLeft = mainCount - m;
      final choice = mustInclude
          ? mustHave[m].choice
          : pickMain(
              key,
              inMeal,
              fit: fitFor(
                DishCourse.main,
                (r) =>
                    mainsLeft *
                        (1 +
                            r.sidesWith(dishes.sides) *
                                dishShare(DishCourse.side)) +
                    extrasUnits,
              ),
            );
      if (choice == null) {
        if (m == 0) {
          final said = [
            if (ask.limits.total case final t?) '$t-minute limit',
            if (ask.limits.prep case final t?) '$t-minute prep',
            if (ask.limits.cook case final t?) '$t-minute cook',
            if (ask.effort case final e?) '${e.label.toLowerCase()} only',
          ];
          warnings.add(
            'Nothing fits ${_mealOn(key)}'
            '${said.isEmpty ? '' : ' (${said.join(', ')})'}.',
          );
        } else {
          warnings.add(fewer(m, mainCount, DishCourse.main, key));
        }
        break;
      }
      warnStorage(
        key,
        choice,
        mustInclude: mustInclude,
        onThisMeal: mustInclude && mustHave[m].onThisMeal,
      );
      add(choice, DishCourse.main, reserved: mustInclude);
    }
    final mains = chosen.where((c) => c.$2 == DishCourse.main).length;

    // Sides (D-115): for each main, the meal's number, else the main's
    // own, from its "Goes with" list or at random ([pickSides]). A meal
    // without a main (or of single items) can still have the number it
    // sets, at random.
    final mainChoices = [
      for (final (c, course) in chosen)
        if (course == DishCourse.main) c.recipe,
    ];
    final sideMains = [
      // A formula brings its own sides (D-415).
      if (formula == null) ...mainChoices,
      if (dishes.mains == 0 || madeOfItems)
        const PlannerRecipe(id: '', title: ''),
    ];
    var sidesLeft = sideMains.fold(
      0,
      (n, main) => n + main.sidesWith(dishes.sides),
    );
    for (final main in sideMains) {
      final count = main.sidesWith(dishes.sides);
      if (count == 0) continue;
      final left = sidesLeft;
      final sides = pickSidesFor(
        key,
        main,
        count,
        fromList: dishes.sidesFromList,
        inMeal: inMeal,
        fit: fitFor(
          DishCourse.side,
          (_) => left * dishShare(DishCourse.side) + extrasUnits,
        ),
      );
      sidesLeft -= count;
      for (final c in sides) {
        warnStorage(key, c, mustInclude: false, course: DishCourse.side);
        add(c, DishCourse.side);
        sidesPlanned.add(c.recipe.id);
      }
      if (sides.length < count) {
        warnings.add(fewer(sides.length, count, DishCourse.side, key));
      }
    }
    for (final (course, asked) in [
      (DishCourse.dessert, dishes.desserts),
      (DishCourse.drink, drinks),
    ]) {
      // The meal's own drinks first, all of them even past its number of
      // drinks (D-210), as Must include's mains (D-120).
      if (course == DishCourse.drink) {
        for (final id in [...ask.drinkIds]..sort()) {
          final r = byId[id];
          if (r == null || inMeal.contains(id)) continue;
          add((recipe: r, variantId: null, storageRelaxed: false), course);
        }
      }
      final had = chosen.where((c) => c.$2 == course).length;
      final count = asked - had;
      if (count <= 0) continue;
      final extras = pickExtras(
        key,
        course,
        count,
        inMeal,
        fit: fitFor(
          course,
          (_) => course == DishCourse.dessert
              ? extrasUnits
              : count * dishShare(DishCourse.drink),
        ),
      );
      for (final c in extras) {
        warnStorage(key, c, mustInclude: false, course: course);
        add(c, course);
      }
      // A meal's usual drink (D-210) goes without saying when none fits:
      // the owner didn't ask for it.
      final usual = course == DishCourse.drink && usualDrink;
      if (extras.length < count && !usual) {
        warnings.add(fewer(extras.length + had, asked, course, key));
      }
    }
    if (chosen.isEmpty) continue;

    // Extra servings for the meal that asked for leftovers; else, for a
    // dinner that says nothing about leftovers, the next day's lunch or
    // dinner if it's open and the mains keep a day.
    var target = feeds[key];
    if (target == null &&
        ask.leftovers == null &&
        slot == MealSlot.dinner &&
        mains > 0 &&
        chosen.every(
          (c) => c.$2 != DishCourse.main || c.$1.recipe.leftoversKeep >= 1,
        )) {
      final next = day.add(1);
      final nextSlot = settings.leftovers.targetFor(settings.mealsOn(next));
      final k = nextSlot == null ? null : (next, nextSlot);
      if (k != null &&
          isOpen(k) &&
          // Not on a meal asking for no main: only a drink, say (D-210).
          asks[k]!.dishes.mains > 0 &&
          // Nor on one that's always a meal formula (D-415): what's asked
          // of that meal wins over the plan's leftovers.
          asks[k]!.dishes.mainFrom != MainFrom.formulas &&
          choiceAt(k) != LeftoverChoice.never &&
          choiceAt(k) != LeftoverChoice.cookExtra &&
          // Not on a meal that leaves a main out (D-062).
          !chosen.any(
            (c) =>
                c.$2 == DishCourse.main &&
                _leavesOut(asks[k]!.leaveOut, c.$1.recipe),
          ) &&
          !reserved.containsKey(k) &&
          !eatUp.containsKey(k) &&
          !claimed.containsKey(k) &&
          !wanted.contains(k) &&
          !feeds.containsKey(k)) {
        target = k;
      }
    }
    final days = target?.$1.difference(day);
    final cooked = <PlannedMealDraft>[];
    for (var i = 0; i < chosen.length; i++) {
      final (c, course) = chosen[i];
      use(c.recipe.id, day);
      planned.addAll(c.recipe.ingredientNames.difference(_staples));
      // Extra servings for the people eating the leftovers (D-062), of
      // each dish that keeps until then.
      final feedsLater = days != null && c.recipe.leftoversKeep >= days;
      if (feedsLater) atHome?.take(c.recipe.id, asks[target]!.people, day);
      eat(day, c.recipe);
      final draft = PlannedMealDraft(
        day: day,
        slot: slot,
        mode: MealMode.cook,
        recipeId: c.recipe.id,
        variantId: c.variantId,
        servings: ask.people + (feedsLater ? asks[target]!.people : 0),
        people: ask.people,
        position: i,
        course: course,
        formulaId: formula != null && partOf.containsKey(c.recipe.id)
            ? formula.id
            : null,
        formulaPart: partOf[c.recipe.id],
      );
      meals.add(draft);
      if (feedsLater) cooked.add(draft);
    }
    if (target != null && cooked.isNotEmpty) claimed[target] = cooked;
    mealInfo[key] = _MealInfo(
      items: chosen.any((c) => c.$2 == DishCourse.item),
      formula: formula != null,
      linked: target != null && cooked.isNotEmpty,
      main: mainChoices.firstOrNull,
      sides: chosen.where((c) => c.$2 == DishCourse.side).length,
    );
  }
  if (lastDay != null) finishDay(lastDay);

  return PlanResult(settleServings(meals), warnings);
}

/// What the end of a day knows of one of its meals (D-140): made of single
/// items, linked to leftovers (eats them or makes them), its first main,
/// its sides and how many of them were added for the targets.
class _MealInfo {
  const _MealInfo({
    this.items = false,
    this.formula = false,
    this.linked = false,
    this.main,
    this.sides = 0,
    this.extra = 0,
  });

  final bool items;

  /// Made from a meal formula (D-415), which says its dishes: no sides
  /// added for the targets.
  final bool formula;
  final bool linked;
  final PlannerRecipe? main;
  final int sides;
  final int extra;

  /// Its main is restaurant food (D-180): no sides added, portion 1.
  bool get eatenOut => main?.eatenOut ?? false;

  _MealInfo withSide() => _MealInfo(
    items: items,
    formula: formula,
    linked: linked,
    main: main,
    sides: sides + 1,
    extra: extra + 1,
  );
}

/// One meal of a day for [balanceDay]: its dishes' recipes (null: not
/// known), the owner's portion of it now, whether it keeps that portion
/// ([fixed]: kept on the calendar, locked, single items, or set by hand),
/// and how many [people] eat it (for what a bigger portion costs).
class DayMeal {
  const DayMeal(
    this.slot,
    this.dishes, {
    this.portion = 1,
    this.fixed = false,
    this.people = 1,
  });

  final MealSlot slot;
  final List<PlannerRecipe?> dishes;
  final double portion;
  final bool fixed;
  final int people;

  /// A serving of each dish, in cents; unknown costs as 0.
  double get cents => dishes.fold(0.0, (s, r) => s + (r?.cents ?? 0));

  /// Every dish knows its calories.
  bool get known => dishes.isNotEmpty && dishes.every((r) => r?.kcal != null);

  /// A serving of each dish.
  Nutrients get perServing => dishes.fold(
    Nutrients.zero,
    (s, r) => s + (r?.nutrients ?? Nutrients.zero),
  );
}

/// The owner's portions for a day's [meals] (D-140) against [dayGoal], the
/// goal of the day's [planned] meals ([Aim.goalShare]): only the part of
/// it the meals that know their calories stand for, so a dish of unknown
/// calories doesn't make the others bigger. Meals that don't know theirs
/// keep their portion. Bigger portions only while what they cost more
/// stays within [spare] cents (null: no budget). [total]: what the known
/// meals come to with [portions]; [goal]: what they aimed at.
({List<double> portions, Nutrients total, PlanTargets goal}) balanceDay({
  required Aim aim,
  required PlanTargets dayGoal,
  required Set<MealSlot> planned,
  required List<DayMeal> meals,
  double? spare,
}) {
  final unknownSlots = {
    for (final m in meals)
      if (!m.known) m.slot,
  };
  var plannedShares = 0, knownShares = 0;
  for (final s in planned) {
    plannedShares += aim.shareOf(s);
    if (!unknownSlots.contains(s) && meals.any((m) => m.slot == s)) {
      knownShares += aim.shareOf(s);
    }
  }
  final goal = dayGoal * (plannedShares <= 0 ? 1 : knownShares / plannedShares);
  final list = [
    for (final m in meals)
      PortionMeal(
        m.known ? m.perServing : Nutrients.zero,
        portion: m.portion,
        fixed: m.fixed || !m.known,
        people: m.people,
        cents: m.cents,
      ),
  ];
  final portions = balancePortions(
    list,
    goal,
    growOk: spare == null || spare > 0,
    spare: spare,
  );
  var total = Nutrients.zero;
  for (final (i, m) in list.indexed) {
    total += m.perServing * portions[i];
  }
  return (portions: portions, total: total, goal: goal);
}

/// [meals] with their servings worked out from people and portions
/// (D-140): a cooked dish feeds its people (the owner their portion,
/// everyone else 1) and the people of every meal eating its leftovers
/// (drafts whose [PlannedMealDraft.leftoverOf] is its meal, at its
/// position), plus [more] for leftovers not planned yet; leftovers feed
/// their own. Whole servings, rounded up.
List<PlannedMealDraft> settleServings(
  List<PlannedMealDraft> meals, {
  Map<DishKey, double> more = const {},
}) {
  final later = <DishKey, double>{...more};
  for (final m in meals) {
    if (m.mode != MealMode.leftovers) continue;
    final (day, slot) = m.leftoverOf ?? (m.day, m.slot);
    if (m.leftoverOf == null) continue;
    final k = (day, slot, m.position);
    later[k] = (later[k] ?? 0) + eaters(m.people, m.portion);
  }
  PlannedMealDraft withServings(PlannedMealDraft m, int servings) =>
      servings == m.servings ? m : m.copyWith(servings: servings);
  return [
    for (final m in meals)
      switch (m.mode) {
        MealMode.cook => withServings(
          m,
          wholeServings(eaters(m.people, m.portion) + (later[m.dish] ?? 0)),
        ),
        MealMode.leftovers => withServings(
          m,
          wholeServings(eaters(m.people, m.portion)),
        ),
        _ => m,
      },
  ];
}

/// A recipe chosen for a meal, the way to cook it, and whether it went
/// there although its fresh food may not keep that long.
typedef _Choice = ({
  PlannerRecipe recipe,
  String? variantId,
  bool storageRelaxed,
});

/// A Must include main kept for a meal before the rest is planned:
/// [onThisMeal] when it was asked for that meal (every lunch, D-120), not
/// for any meal.
typedef _Reserved = ({_Choice choice, bool onThisMeal});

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

/// Whether [r] can be the main of a [slot] meal by its meal-type tags
/// (D-035, D-110): untagged is lunch or dinner; brunch takes what's tagged
/// Brunch, Breakfast or Lunch. A side, sauce or dessert is never a lunch or
/// dinner by itself, and a brunch only when tagged Breakfast or Brunch.
bool fitsMeal(PlannerRecipe r, MealSlot slot) {
  final tagged = r.mealSlots.isEmpty
      ? const {MealSlot.lunch, MealSlot.dinner}
      : r.mealSlots;
  return switch (slot) {
    MealSlot.brunch =>
      r.sideOnly
          ? tagged.contains(MealSlot.brunch) ||
                tagged.contains(MealSlot.breakfast)
          : tagged.contains(MealSlot.brunch) ||
                tagged.contains(MealSlot.breakfast) ||
                tagged.contains(MealSlot.lunch),
    MealSlot.lunch || MealSlot.dinner => !r.sideOnly && tagged.contains(slot),
    MealSlot.breakfast || MealSlot.snack => tagged.contains(slot),
  };
}

/// The recipes that may be a [course] dish of this meal, each with the way
/// to cook it (null: its own) that fits the meal's time limits, leaving
/// out what the meal leaves out ([leaveOut]). A main must fit the meal by
/// its tags ([fitsMeal]); a dessert or drink by its course tag
/// ([PlannerRecipe.canBe]); a side is any recipe ([pickSides] chooses). [keepFor]: the dish must keep that many days as
/// leftovers. [daysAfterShop]: its fresh ingredients must keep that long
/// after the shop (null: no check). [prepMinutes]: the time left until the
/// meal, for recipes that need prep ahead (D-051; null: no check).
/// [included]: Must include recipes, which may go in even if left out by
/// name or not to be planned automatically (D-057). [inFormula]: a meal
/// formula's choices, which may be ones not planned automatically (D-415).
List<(PlannerRecipe, String?)> _candidates(
  List<PlannerRecipe> recipes,
  PlanSettings settings,
  Day day,
  MealSlot slot,
  TimeLimits limits,
  Effort? limitEffort,
  LeaveOut leaveOut, {
  DishCourse course = DishCourse.main,
  required bool repeatsOk,
  required Map<String, List<Day>> used,
  int? keepFor,
  int? daysAfterShop,
  int? prepMinutes,
  bool included = false,
  bool inFormula = false,
}) {
  final words = [
    for (final w in leaveOut.ingredients)
      if (w.trim().isNotEmpty) w.trim().toLowerCase(),
  ];
  final out = <(PlannerRecipe, String?)>[];
  for (final r in recipes) {
    if (!included &&
        ((!r.autoPlan && !inFormula) || leaveOut.recipeIds.contains(r.id))) {
      continue;
    }
    if (r.tagIds.any(leaveOut.tagIds.contains)) continue;
    if (r.ingredientNames.any((n) => words.any(n.contains))) continue;
    if (r.cuisineIds.isNotEmpty &&
        r.cuisineIds.every((c) => (settings.cuisineWeights[c] ?? 1) <= 0)) {
      continue;
    }
    // Any recipe may be a side on a main's "Goes with" list; [pickSides]
    // takes only recipes tagged Side for the rest.
    if (switch (course) {
      DishCourse.main => r.isItem || !fitsMeal(r, slot),
      DishCourse.side => false,
      DishCourse.item => !itemFits(r, slot) || r.isDrinkItem,
      // A drink item by its ticks (D-210), as any single item.
      _ => !r.canBe(course) || (r.isItem && !itemFits(r, slot)),
    }) {
      continue;
    }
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
        (used[r.dishKey] ?? const []).any(
          (d) => d.difference(day).abs() < settings.noRepeatDays,
        )) {
      continue;
    }
    if (keepFor != null && r.leftoversKeep < keepFor) continue;
    // Restaurant food isn't bought for leftovers (D-180).
    if (keepFor != null && r.eatenOut) continue;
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
  return _oneVersionEach(out, settings.versionChoice);
}

/// Of the versions of a dish in [options] (all fit the meal), the one
/// [choice] takes (D-230): the most stars or the quickest way. With
/// [VersionChoice.mix] all stay, and [_pick] makes the dish as likely as
/// a recipe without versions.
List<(PlannerRecipe, String?)> _oneVersionEach(
  List<(PlannerRecipe, String?)> options,
  VersionChoice choice,
) {
  if (choice == VersionChoice.mix || !options.any((o) => o.$1.dishId != null)) {
    return options;
  }
  final byDish = <String, List<(PlannerRecipe, String?)>>{};
  for (final o in options) {
    if (o.$1.dishId case final d?) byDish.putIfAbsent(d, () => []).add(o);
  }
  final chosen = {
    for (final MapEntry(key: dish, value: list) in byDish.entries)
      dish: pickVersion(
        list,
        choice,
        (o) => (
          rating: o.$1.rating,
          minutes: wayMinutes(o.$1, o.$2),
          order: o.$1.versionOrder,
        ),
      ),
  };
  return [
    for (final o in options)
      if (o.$1.dishId == null || identical(chosen[o.$1.dishId], o)) o,
  ];
}

/// The whole time of cooking [r] the way [variantId] says (null: its
/// own), when known.
int? wayMinutes(PlannerRecipe r, String? variantId) {
  if (variantId == null) return r.totalMinutes;
  for (final v in r.variants) {
    if (v.id == variantId) return v.totalMinutes ?? r.totalMinutes;
  }
  return r.totalMinutes;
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

/// One of [options] at random, by [recipeWeight] and, with targets, how
/// well each suits them ([fit], D-109).
(PlannerRecipe, String?) _pick(
  List<(PlannerRecipe, String?)> options,
  PlanSettings settings,
  PlanPeriod period,
  Set<String> planned,
  int daysAfterShop,
  Random random, {
  double Function(PlannerRecipe)? fit,
}) {
  final weights = _weights(
    options,
    settings,
    period,
    planned,
    daysAfterShop,
    fit: fit,
  );
  final total = weights.fold(0.0, (a, b) => a + b);
  var at = random.nextDouble() * total;
  for (var i = 0; i < options.length; i++) {
    at -= weights[i];
    if (at < 0) return options[i];
  }
  return options.last;
}

/// How likely each of [options] is to be picked ([_pick]).
List<double> _weights(
  List<(PlannerRecipe, String?)> options,
  PlanSettings settings,
  PlanPeriod period,
  Set<String> planned,
  int daysAfterShop, {
  double Function(PlannerRecipe)? fit,
}) {
  // With "Mix" a dish's versions share one recipe's weight (D-230).
  final versions = <String, int>{};
  for (final (r, _) in options) {
    if (r.dishId case final d?) versions[d] = (versions[d] ?? 0) + 1;
  }
  return [
    for (final (r, _) in options)
      recipeWeight(r, settings, period, planned, daysAfterShop: daysAfterShop) *
          (fit?.call(r) ?? 1) /
          (versions[r.dishId] ?? 1),
  ];
}

/// Whether every place can have a dish of its own, each from its set: two
/// parts that share their only dish can't both be filled (D-415).
bool _eachItsOwn(List<Set<String>> places) {
  final placeOf = <String, int>{};
  // Gives [place] a dish, moving others along to make room.
  bool seat(int place, Set<String> tried) {
    for (final dish in places[place]) {
      if (!tried.add(dish)) continue;
      final taken = placeOf[dish];
      if (taken == null || seat(taken, tried)) {
        placeOf[dish] = place;
        return true;
      }
    }
    return false;
  }

  return [
    for (var i = 0; i < places.length; i++) seat(i, {}),
  ].every((ok) => ok);
}

/// What [r] is in a meal made from a formula (D-415): its first part
/// ([main]) is the main, or an item when it's a simple food; the others go
/// by what they are: a drink, a dessert, else a side.
DishCourse _courseIn(PlannerRecipe r, {required bool main}) {
  if (main) return r.isItem ? DishCourse.item : DishCourse.main;
  if (r.isSide) return DishCourse.side;
  if (r.canBe(DishCourse.drink)) return DishCourse.drink;
  if (r.canBe(DishCourse.dessert)) return DishCourse.dessert;
  return DishCourse.side;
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
