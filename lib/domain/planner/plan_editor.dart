import 'dart:math';

import '../recipes/recipe_enums.dart';
import '../storage/shelf_life.dart';
import '../pantry/pantry.dart';
import 'day.dart';
import 'plan_enums.dart';
import 'plan_settings.dart';
import 'planner.dart';

/// A proposed plan that the owner tweaks before saving it (the result
/// screen of "Plan meals", 1c). Nothing here is saved: the screen hands
/// [meals] and [locked] to `PlanRepository.savePlan`.
///
/// What the owner can do:
/// - [regenerate]: new picks for every meal that isn't locked or removed;
/// - [toggleLock]: keep a meal (with its leftovers) through regenerating;
/// - [suggestAnother]: another recipe for one dish of a meal (from the
///   same part, for a dish of a meal formula, D-415);
/// - [mixAgain]: that for every dish of a meal formula at once;
/// - [setRecipe]: a recipe of their choosing for one dish (then the meal
///   is locked);
/// - [removeDish]: one dish less;
/// - [remove]: nothing at that meal, even after regenerating;
/// - [setPortion]: the owner's servings of a meal (D-140).
///
/// With targets and [Aim.on], a change to a day sets its other meals'
/// portions again ([balanceDay]); locked meals, single items and portions
/// set by hand keep theirs. Servings follow people, portions and leftovers
/// ([settleServings]).
///
/// A meal can have several dishes (D-110): drafts with the same key, in
/// position order. Locking and removing are by meal; the rest by dish.
class PlanEditor {
  PlanEditor({
    required this.settings,
    required this.period,
    required this.recipes,
    this.kept = const [],
    this.recentMeals = const [],
    this.shoppingDay,
    this.targets,
    this.formulas = const [],
    this.home,
    DateTime Function()? now,
    required int seed,
  }) : _now = now,
       _seed = seed {
    regenerate(seed);
  }

  final PlanSettings settings;
  final PlanPeriod period;

  /// The library, as `PlanRepository.plannerRecipes` gives it.
  final List<PlannerRecipe> recipes;

  /// Meals already on the calendar that the plan keeps (locked, made or
  /// added by hand). Their slots aren't planned.
  final List<KeptMeal> kept;

  /// (day, recipe id) of the meals before the plan, for the no-repeat
  /// window.
  final List<(Day, String)> recentMeals;

  /// The shopping period's first day, for food storage (D-048); null: the
  /// plan's first day.
  final Day? shoppingDay;

  /// The owner's daily targets (D-109, D-140): what plans aim at with
  /// [Aim.on], and what the day lines compare with either way; null: none.
  final PlanTargets? targets;

  /// The owner's meal formulas (D-415).
  final List<MealFormula> formulas;

  /// The food at home (D-420), without what the calendar's other meals
  /// take of it; null: not looked at.
  final HomeFood? home;

  /// The app's clock: a recipe that needs prep ahead goes only on a meal
  /// whose prep can still start (D-051). Null: no check.
  final DateTime Function()? _now;

  late final Map<String, PlannerRecipe> _byId = {
    for (final r in recipes) r.id: r,
  };
  late final Set<MealKey> _keptAt = {for (final k in kept) (k.day, k.slot)};

  int _seed;
  var _meals = <PlannedMealDraft>[];
  var _warnings = <String>[];
  final _locked = <MealKey>{};
  final _removed = <MealKey>{};

  /// Meals whose portion the owner set ([setPortion]): kept as set.
  final _handPortion = <MealKey>{};

  /// Recipes already offered for a dish by [suggestAnother], so each tap
  /// brings one not seen yet.
  final _offered = <DishKey, Set<String>>{};

  /// The seed of the last [regenerate], saved with the plan.
  int get seed => _seed;

  /// In day order, then meal order.
  List<PlannedMealDraft> get meals => List.unmodifiable(_meals);
  List<String> get warnings => List.unmodifiable(_warnings);

  /// Meals that [regenerate] leaves alone.
  Set<MealKey> get locked => Set.unmodifiable(_locked);

  /// Every meal the settings plan, in order, except the kept ones: each
  /// has a draft, or is empty (removed, or nothing fitted). Also a meal
  /// that isn't ticked but eats another's leftovers ("Cook extra for").
  List<MealKey> get slots => [
    for (final day in period.days)
      for (final slot in MealSlot.values)
        if (((settings.mealsOn(day).contains(slot) &&
                    !settings.askAt(day, slot).dishes.isNone) ||
                _meals.any((m) => m.key == (day, slot))) &&
            !_keptAt.contains((day, slot)))
          (day, slot),
  ];

  /// The meal's first dish.
  PlannedMealDraft? draftAt(MealKey key) =>
      _meals.where((m) => m.key == key).firstOrNull;

  /// The meal's dishes, in order.
  List<PlannedMealDraft> dishesAt(MealKey key) => [
    for (final m in _meals)
      if (m.key == key) m,
  ];

  PlannedMealDraft? dishAt(DishKey dish) =>
      _meals.where((m) => m.dish == dish).firstOrNull;

  bool isLocked(MealKey key) => _locked.contains(key);

  /// Removed by the owner: [regenerate] leaves it empty.
  bool isRemoved(MealKey key) => _removed.contains(key);

  PlannerRecipe? recipe(String? id) => id == null ? null : _byId[id];

  /// The meal formula the dish [draft] was picked for, if any (D-415).
  MealFormula? formulaOf(PlannedMealDraft? draft) =>
      draft?.formulaId == null || draft!.mode != MealMode.cook
      ? null
      : formulas.where((f) => f.id == draft.formulaId).firstOrNull;

  Day get _shop => shoppingDay ?? period.start;

  /// What keeping the fresh food for the cooked dish at [dish] takes: what
  /// to freeze when you shop, what may not keep (D-048). Leftovers and
  /// empty meals need nothing.
  Storage storageAt(DishKey dish) {
    final m = dishAt(dish);
    if (m == null || m.mode != MealMode.cook) return const Storage();
    final r = recipe(m.recipeId);
    if (r == null) return const Storage();
    return storageFor(r.perishables, m.day.difference(_shop));
  }

  /// [home] without what [others], the plan's other dishes, use of it.
  HomeFood? _homeBeside(Iterable<PlannedMealDraft> others) => home?.without(
    cooked: [
      for (final m in others)
        if (m.mode == MealMode.cook && m.recipeId != null)
          (m.recipeId!, m.servings, m.day),
    ],
    eaten: [
      for (final m in others)
        if (m.madeMealId case final id?) (id, eaters(m.people, m.portion)),
    ],
  );

  /// What the plan as it is does with the food at home (D-420). Empty with
  /// [UseHome.off].
  HomeFoodUse homeUse() {
    final home = settings.useHome == UseHome.off ? null : this.home;
    if (home == null) return const HomeFoodUse();
    final pool = HomePool(home);
    final uses = <DishKey, List<PantryItem>>{};
    final enough = <DishKey, List<PantryItem>>{};
    for (final m in _meals) {
      final id = m.recipeId;
      if (m.mode != MealMode.cook || id == null) continue;
      final use = pool.take(id, m.servings, m.day);
      if (use.items.isNotEmpty) uses[m.dish] = use.items;
      if (use.enough.isNotEmpty) enough[m.dish] = use.enough;
    }
    return HomeFoodUse(
      uses: uses,
      enough: enough,
      unused: pool.unused(period.start, period.end),
      uneaten: [
        for (final l in _homeBeside(_meals)!.leftovers)
          if (l.until case final until?
              when l.servings >= 1 - 1e-9 &&
                  !until.isBefore(period.start) &&
                  !until.isAfter(period.end) &&
                  _byId.containsKey(l.recipeId))
            l,
      ],
    );
  }

  /// New picks for every meal that isn't locked or removed.
  void regenerate(int seed) {
    _seed = seed;
    final keep = [
      for (final m in _meals)
        if (_locked.contains(m.key)) m,
    ];
    final result = generatePlan(
      settings: settings,
      period: period,
      recipes: recipes,
      kept: [
        ...kept,
        for (final m in keep)
          KeptMeal(
            day: m.day,
            slot: m.slot,
            mode: m.mode,
            recipeId: m.recipeId,
            portion: m.portion,
          ),
        for (final (day, slot) in _removed)
          KeptMeal(day: day, slot: slot, mode: MealMode.skip),
      ],
      recentMeals: recentMeals,
      shoppingDay: _shop,
      now: _now?.call(),
      targets: targets,
      formulas: formulas,
      home: _homeBeside(keep),
      seed: seed,
    );
    _meals = settleServings([...keep, ...result.meals]..sort(_byTime));
    _warnings = result.warnings;
    _offered.clear();
    _handPortion.retainAll(_locked);
  }

  /// Locks or unlocks a cooked meal together with its leftovers (or, for
  /// leftovers, the meal they come from and its other leftovers).
  void toggleLock(MealKey key) {
    final group = _group(key);
    if (group.isEmpty) return;
    final lock = !_locked.contains(group.first.key);
    for (final m in group) {
      lock ? _locked.add(m.key) : _locked.remove(m.key);
    }
  }

  /// Another recipe for the dish at [dish], or a first main for an empty
  /// meal. It's the same kind of dish (a side for a side), fits what the
  /// meal asks for, and isn't another dish of the meal. The plan's other
  /// meals count as repeats, and each call brings a recipe not offered for
  /// this dish yet, until they've all been offered. The new recipe goes
  /// to the meal's leftovers too; leftovers given their own recipe become
  /// a meal of their own. False when no other recipe fits. For a dish of
  /// a meal formula, another of its part's choices; an empty meal that
  /// takes only formulas gets a whole one (D-415).
  bool suggestAnother(DishKey dish, int seed) {
    final (day, slot, position) = dish;
    final key = (day, slot);
    final current = dishAt(dish);
    final formula = formulaOf(current);
    if (current == null &&
        settings.askAt(day, slot).dishes.mainFrom == MainFrom.formulas) {
      return _suggestFormula(key, seed);
    }
    // A formula's part, as a formula of its own with that one dish.
    final part = formula == null
        ? null
        : MealFormula(
            id: formula.id,
            name: formula.name,
            meals: {slot},
            parts: [formula.parts[current!.formulaPart!].copyWith(count: 1)],
          );
    final course = current?.course ?? DishCourse.main;
    final offered = _offered.putIfAbsent(dish, () => {});
    if (current?.recipeId case final id?) offered.add(id);
    final others = {
      for (final m in dishesAt(key))
        if (m.position != position) ?m.recipeId,
    };

    // A side goes with the meal's main (its "Goes with" list, D-115): the
    // main is planned again, as the meal's Must include, with one side.
    final main = course == DishCourse.side && part == null
        ? dishesAt(key)
              .where(
                (m) => m.course == DishCourse.main && m.mode == MealMode.cook,
              )
              .firstOrNull
              ?.recipeId
        : null;

    final beside = _homeBeside([
      for (final m in _meals)
        if (m.dish != dish &&
            !(m.leftoverOf == key && m.position == position) &&
            // The main goes in again below.
            !(main != null && m.key == key && m.recipeId == main))
          m,
    ]);

    // That one dish, cooked, with the meal's limits and what it leaves
    // out: a rule for that day's meal, which applies only with day rules
    // on (whatever the owner's choice). The recipes offered already and
    // the meal's other dishes are left out. No Must include but a side's
    // main: anything else would come straight back.
    PlannedMealDraft? attempt() {
      final ask = settings.askAt(day, slot);
      final rule = settings
          .ruleFor(day)
          .copyWith(meals: () => {slot}, includedRecipeIds: const {})
          .withMeal(
            slot,
            _ruleOf(ask).copyWith(
              drinkIds: () => null,
              leaveOut: () => ask.leaveOut.copyWith(
                recipeIds: {...ask.leaveOut.recipeIds, ...offered, ...others},
              ),
              includedRecipeIds: {?main},
              dishes: () => part != null
                  ? const Dishes(
                      sides: 0,
                      drinks: 0,
                      mainFrom: MainFrom.formulas,
                    )
                  : Dishes(
                      mains:
                          course == DishCourse.main ||
                              course == DishCourse.item ||
                              main != null
                          ? 1
                          : 0,
                      sides: course == DishCourse.side ? 1 : 0,
                      sidesFromList: ask.dishes.sidesFromList,
                      desserts: course == DishCourse.dessert ? 1 : 0,
                      drinks: course == DishCourse.drink ? 1 : 0,
                      // Another single item for an item (D-108).
                      mainFrom: course == DishCourse.item
                          ? MainFrom.items
                          : MainFrom.recipe,
                      items: course == DishCourse.item ? 1 : null,
                    ),
            ),
          );
      return generatePlan(
        settings: settings.copyWith(
          perDay: true,
          dates: {...settings.dates, day: rule},
          leftovers: LeftoverRule.off,
          includedRecipeIds: const {},
          mealRules: const {},
        ),
        period: PlanPeriod(day, day),
        recipes: recipes,
        recentMeals: [
          ...recentMeals,
          for (final k in kept)
            if (k.recipeId case final id?) (k.day, id),
          for (final m in _meals)
            if (m.key != key && m.leftoverOf != key && m.recipeId != null)
              (m.day, m.recipeId!),
        ],
        shoppingDay: _shop,
        now: _now?.call(),
        // The day's other meals count for the targets (D-109); not for an
        // item, which is one of several, nor a formula's smaller parts.
        targets:
            course == DishCourse.item ||
                (part != null && course != DishCourse.main)
            ? null
            : targets,
        formulas: [?part],
        home: beside,
        kept: [
          if (targets != null)
            for (final m in _meals)
              if (m.day == day && m.slot != slot)
                KeptMeal(
                  day: m.day,
                  slot: m.slot,
                  mode: m.mode,
                  recipeId: m.recipeId,
                  portion: m.portion,
                ),
        ],
        seed: seed,
      ).meals.where((m) => part != null || m.course == course).firstOrNull;
    }

    var pick = attempt();
    if (pick == null && offered.length > 1) {
      // Every recipe that fits has been offered: start the round again.
      offered
        ..clear()
        ..addAll([?current?.recipeId]);
      pick = attempt();
    }
    if (pick == null) return false;
    _replaceRecipe(dish, pick.recipeId!, pick.variantId);
    offered.add(pick.recipeId!);
    _balance(day);
    return true;
  }

  /// A whole meal formula for the empty meal at [key], as a new plan would
  /// pick one there. False when none fits.
  bool _suggestFormula(MealKey key, int seed) {
    final (day, slot) = key;
    final picked = generatePlan(
      settings: settings.copyWith(
        perDay: true,
        dates: {
          ...settings.dates,
          day: settings
              .ruleFor(day)
              .copyWith(meals: () => {slot}, includedRecipeIds: const {})
              .withMeal(slot, _ruleOf(settings.askAt(day, slot))),
        },
        leftovers: LeftoverRule.off,
        includedRecipeIds: const {},
        mealRules: const {},
      ),
      period: PlanPeriod(day, day),
      recipes: recipes,
      recentMeals: [
        ...recentMeals,
        for (final k in kept)
          if (k.recipeId case final id?) (k.day, id),
        for (final m in _meals)
          if (m.recipeId case final id?) (m.day, id),
      ],
      shoppingDay: _shop,
      now: _now?.call(),
      targets: targets,
      kept: [
        for (final m in _meals)
          if (m.day == day)
            KeptMeal(
              day: m.day,
              slot: m.slot,
              mode: m.mode,
              recipeId: m.recipeId,
              portion: m.portion,
            ),
      ],
      formulas: formulas,
      home: _homeBeside(_meals),
      seed: seed,
    ).meals;
    if (picked.isEmpty) return false;
    _removed.remove(key);
    _meals
      ..addAll(picked)
      ..sort(_byTime);
    _balance(day);
    return true;
  }

  /// What [ask] asks for as one day's own rule, whatever is above it, with
  /// no leftovers.
  static MealRule _ruleOf(MealAsk ask) => MealRule(
    people: ask.people,
    maxMinutes: ask.limits.total ?? MealRule.anyTime,
    maxPrepMinutes: ask.limits.prep ?? MealRule.anyTime,
    maxCookMinutes: ask.limits.cook ?? MealRule.anyTime,
    maxEffort: ask.effort ?? Effort.hard,
    leaveOut: ask.leaveOut,
    dishes: ask.dishes,
    drinkIds: ask.drinkIds,
    leftovers: MealLeftovers.never,
  );

  /// New picks for every part of the meal formula at [key] (D-415): each
  /// dish is swapped as [suggestAnother] does, its leftovers with it. A
  /// part with nothing else to pick keeps its dish. False when nothing
  /// changed.
  bool mixAgain(MealKey key, int seed) {
    var changed = false;
    for (final (i, m) in dishesAt(key).indexed) {
      if (formulaOf(m) == null) continue;
      final had = m.recipeId;
      suggestAnother(m.dish, seed + i);
      if (dishAt(m.dish)?.recipeId != had) changed = true;
    }
    return changed;
  }

  /// The owner's pick for the dish at [dish] (a first main for an empty
  /// meal): cooked the way that fits the meal's time limits, if one does.
  /// The meal is then locked, with its leftovers.
  void setRecipe(DishKey dish, String recipeId) {
    final (day, slot, _) = dish;
    final r = _byId[recipeId];
    final variantId = r == null
        ? null
        : wayToCook(r, settings.askAt(day, slot).limits).variantId;
    _replaceRecipe(dish, recipeId, variantId);
    for (final m in _group((day, slot))) {
      _locked.add(m.key);
    }
    _balance(day);
  }

  /// One dish less at [dish], with its leftovers; the last dish of a meal
  /// goes as [remove] does.
  void removeDish(DishKey dish) {
    final (day, slot, position) = dish;
    final key = (day, slot);
    final m = dishAt(dish);
    if (m == null) return;
    if (dishesAt(key).length == 1) return remove(key);
    if (m.mode != MealMode.leftovers) {
      _meals.removeWhere((x) => x.leftoverOf == key && x.position == position);
    }
    _meals.remove(m);
    _balance(day);
  }

  /// Nothing at [key], even after regenerating. A cooked meal's leftovers
  /// go too (their meal opens up again); removing leftovers makes the
  /// meal they come from for fewer.
  void remove(MealKey key) {
    _removed.add(key);
    _handPortion.remove(key);
    for (final m in dishesAt(key)) {
      if (m.mode != MealMode.leftovers) {
        for (final l in _meals.where((x) => x.leftoverOf == key).toList()) {
          _meals.remove(l);
          _locked.remove(l.key);
        }
      }
      _meals.remove(m);
    }
    _locked.remove(key);
    _balance(key.$1);
  }

  /// The owner's servings of the meal at [key] (D-140): every dish of it,
  /// kept as set when the day's other portions change.
  void setPortion(MealKey key, double portion) {
    if (dishesAt(key).isEmpty) return;
    _handPortion.add(key);
    for (var i = 0; i < _meals.length; i++) {
      if (_meals[i].key == key) {
        _meals[i] = _meals[i].copyWith(portion: portion);
      }
    }
    _balance(key.$1);
  }

  /// The owner's servings of the meal at [key]; 1 when it's empty.
  double portionAt(MealKey key) => draftAt(key)?.portion ?? 1;

  /// What [day]'s planned and kept dishes come to on the owner's plate
  /// (D-109, D-140), their portions counted: the numbers of those that
  /// know their calories, and how many dishes don't.
  ({Nutrients total, int unknown}) dayNutrition(Day day) {
    var total = Nutrients.zero;
    var unknown = 0;
    for (final (id, portion) in [
      for (final k in kept)
        if (k.day == day) (k.recipeId, k.portion),
      for (final m in _meals)
        if (m.day == day) (m.recipeId, m.portion),
    ]) {
      if (id == null) continue;
      final r = _byId[id];
      if (r?.kcal == null) {
        unknown++;
      } else {
        total += r!.nutrients * portion;
      }
    }
    return (total: total, unknown: unknown);
  }

  Set<MealSlot> _skippedOn(Day day) => {
    for (final (d, s) in _removed)
      if (d == day) s,
    for (final k in kept)
      if (k.day == day && k.mode == MealMode.skip) k.slot,
  };

  Set<MealSlot> _plannedOn(Day day) => {
    for (final (d, s) in slots)
      if (d == day) s,
    for (final k in kept)
      if (k.day == day) k.slot,
  }..removeAll(_skippedOn(day));

  /// What [day]'s planned meals should bring: their part of [targets]
  /// ([Aim.goalShare]); null without targets.
  PlanTargets? dayGoal(Day day) => targets == null
      ? null
      : targets! *
            settings.aim.goalShare(_plannedOn(day), skipped: _skippedOn(day));

  /// The meals eaten on [day] that the plan leaves room for: "breakfast
  /// not planned".
  List<MealSlot> eatenElsewhere(Day day) =>
      settings.aim.eatenElsewhere(_plannedOn(day), skipped: _skippedOn(day));

  /// What the plan's cooking costs (D-140): every cooked dish's servings at
  /// its cost, how many dishes have no cost, and the plan's share of the
  /// weekly budget (null: none).
  ({double cents, int unknown, double? budget}) planCost() {
    var cents = 0.0;
    var unknown = 0;
    for (final m in _meals) {
      if (m.mode != MealMode.cook) continue;
      if (recipe(m.recipeId)?.cents case final c?) {
        cents += c * m.servings;
      } else {
        unknown++;
      }
    }
    final b = settings.aim.budgetCents;
    return (
      cents: cents,
      unknown: unknown,
      budget: b == null ? null : b * period.days.length / 7,
    );
  }

  /// Sets [day]'s portions again (D-140) and the servings everywhere.
  void _balance(Day day) {
    final goal = settings.aim.on ? dayGoal(day) : null;
    if (goal != null && !goal.isEmpty) {
      final keys = [
        for (final k in slots)
          if (k.$1 == day && dishesAt(k).isNotEmpty) k,
      ];
      final keptToday = [
        for (final k in kept)
          if (k.day == day && k.mode != MealMode.skip) k,
      ];
      final meals = [
        for (final k in keptToday)
          DayMeal(
            k.slot,
            [recipe(k.recipeId)],
            portion: k.portion,
            fixed: true,
          ),
        for (final k in keys)
          DayMeal(
            k.$2,
            [for (final d in dishesAt(k)) recipe(d.recipeId)],
            portion: portionAt(k),
            fixed:
                _locked.contains(k) ||
                _handPortion.contains(k) ||
                dishesAt(k).any(
                  (d) =>
                      d.course == DishCourse.item ||
                      d.madeMealId != null ||
                      (recipe(d.recipeId)?.eatenOut ?? false),
                ),
            people: draftAt(k)?.people ?? 1,
          ),
      ];
      // What the plan has left of its budget, plus what this day's bigger
      // portions cost now (they're set again).
      final cost = planCost();
      double? spare;
      if (cost.budget case final budget?) {
        spare = budget - cost.cents;
        for (final m in meals) {
          if (m.fixed) continue;
          spare =
              spare! +
              max(
                0.0,
                PortionMeal(
                  Nutrients.zero,
                  people: m.people,
                  cents: m.cents,
                ).extraCents(m.portion),
              );
        }
      }
      final b = balanceDay(
        aim: settings.aim,
        dayGoal: goal,
        planned: _plannedOn(day),
        meals: meals,
        spare: spare,
      );
      for (final (j, k) in keys.indexed) {
        final p = b.portions[keptToday.length + j];
        for (var i = 0; i < _meals.length; i++) {
          if (_meals[i].key == k && _meals[i].portion != p) {
            _meals[i] = _meals[i].copyWith(portion: p);
          }
        }
      }
    }
    _meals = settleServings(_meals);
  }

  /// Everything the owner can change, for Undo.
  PlanEditorState get state => PlanEditorState._(
    _seed,
    [..._meals],
    [..._warnings],
    {..._locked},
    {..._removed},
    {..._handPortion},
  );

  void restore(PlanEditorState s) {
    _seed = s._seed;
    _meals = [...s._meals];
    _warnings = [...s._warnings];
    _locked
      ..clear()
      ..addAll(s._locked);
    _removed
      ..clear()
      ..addAll(s._removed);
    _handPortion
      ..clear()
      ..addAll(s._handPortion);
  }

  void _replaceRecipe(DishKey dish, String recipeId, String? variantId) {
    final (day, slot, position) = dish;
    final key = (day, slot);
    _removed.remove(key);
    final current = dishAt(dish);
    if (current == null) {
      final ask = settings.askAt(day, slot);
      _meals
        ..add(
          PlannedMealDraft(
            day: day,
            slot: slot,
            mode: MealMode.cook,
            recipeId: recipeId,
            variantId: variantId,
            servings: ask.people,
            people: ask.people,
            position: dishesAt(key).length,
          ),
        )
        ..sort(_byTime);
      return;
    }
    final i = _meals.indexOf(current);
    if (current.mode == MealMode.leftovers) {
      // Its own recipe: the whole meal is cooked now, each dish fresh. A
      // dish that's at home already stays leftovers (D-420).
      for (final m in dishesAt(key)) {
        if (m.madeMealId != null && m.position != position) continue;
        final j = _meals.indexOf(m);
        _meals[j] = m.copyWith(
          mode: MealMode.cook,
          leftoverOf: () => null,
          madeMealId: () => null,
        );
      }
      _locked.remove(key);
      _meals[i] = _meals[i].copyWith(
        recipeId: recipeId,
        variantId: () => variantId,
      );
      return;
    }
    if (current.mode != MealMode.cook) return;
    for (var j = 0; j < _meals.length; j++) {
      final m = _meals[j];
      if (m.position == position && (m.key == key || m.leftoverOf == key)) {
        _meals[j] = m.copyWith(recipeId: recipeId, variantId: () => variantId);
      }
    }
  }

  /// A cooked meal and its leftovers; for leftovers, the same group.
  List<PlannedMealDraft> _group(MealKey key) {
    final m = draftAt(key);
    if (m == null) return const [];
    final sourceKey = m.leftoverOf ?? key;
    return [
      for (final x in _meals)
        if (x.key == sourceKey || x.leftoverOf == sourceKey) x,
    ];
  }

  static int _byTime(PlannedMealDraft a, PlannedMealDraft b) {
    final byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    final bySlot = a.slot.index - b.slot.index;
    return bySlot != 0 ? bySlot : a.position - b.position;
  }
}

/// A copy of a [PlanEditor]'s choices ([PlanEditor.state]), for Undo.
class PlanEditorState {
  const PlanEditorState._(
    this._seed,
    this._meals,
    this._warnings,
    this._locked,
    this._removed,
    this._handPortion,
  );

  final int _seed;
  final List<PlannedMealDraft> _meals;
  final List<String> _warnings;
  final Set<MealKey> _locked;
  final Set<MealKey> _removed;
  final Set<MealKey> _handPortion;
}
