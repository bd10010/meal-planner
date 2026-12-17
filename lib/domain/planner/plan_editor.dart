import 'dart:math';

import '../storage/shelf_life.dart';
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
/// - [suggestAnother]: another recipe for one meal;
/// - [setRecipe]: a recipe of their choosing for one meal (then locked);
/// - [remove]: nothing at that meal, even after regenerating.
class PlanEditor {
  PlanEditor({
    required this.settings,
    required this.period,
    required this.recipes,
    this.kept = const [],
    this.recentMeals = const [],
    this.shoppingDay,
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

  /// Recipes already offered for a meal by [suggestAnother], so each tap
  /// brings one not seen yet.
  final _offered = <MealKey, Set<String>>{};

  /// The seed of the last [regenerate], saved with the plan.
  int get seed => _seed;

  /// In day order, then meal order.
  List<PlannedMealDraft> get meals => List.unmodifiable(_meals);
  List<String> get warnings => List.unmodifiable(_warnings);

  /// Meals that [regenerate] leaves alone.
  Set<MealKey> get locked => Set.unmodifiable(_locked);

  /// Every meal the settings plan, in order, except the kept ones: each
  /// has a draft, or is empty (removed, or nothing fitted).
  List<MealKey> get slots => [
    for (final day in period.days)
      for (final slot in MealSlot.values)
        if (settings.mealsOn(day).contains(slot) &&
            !_keptAt.contains((day, slot)))
          (day, slot),
  ];

  PlannedMealDraft? draftAt(MealKey key) =>
      _meals.where((m) => m.key == key).firstOrNull;

  bool isLocked(MealKey key) => _locked.contains(key);

  /// Removed by the owner: [regenerate] leaves it empty.
  bool isRemoved(MealKey key) => _removed.contains(key);

  PlannerRecipe? recipe(String? id) => id == null ? null : _byId[id];

  Day get _shop => shoppingDay ?? period.start;

  /// What keeping the fresh food for the cooked meal at [key] takes: what
  /// to freeze when you shop, what may not keep (D-048). Leftovers and
  /// empty meals need nothing.
  Storage storageAt(MealKey key) {
    final m = draftAt(key);
    if (m == null || m.mode != MealMode.cook) return const Storage();
    final r = recipe(m.recipeId);
    if (r == null) return const Storage();
    return storageFor(r.perishables, m.day.difference(_shop));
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
          ),
        for (final (day, slot) in _removed)
          KeptMeal(day: day, slot: slot, mode: MealMode.skip),
      ],
      recentMeals: recentMeals,
      shoppingDay: _shop,
      now: _now?.call(),
      seed: seed,
    );
    _meals = [...keep, ...result.meals]..sort(_byTime);
    _warnings = result.warnings;
    _offered.clear();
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

  /// Another recipe for the meal at [key], or a first one for an empty
  /// meal. The week's other meals count as repeats, and each call brings a
  /// recipe not offered for this meal yet, until they've all been offered.
  /// The new recipe goes to the meal's leftovers too; leftovers given
  /// their own recipe become a meal of their own. False when no other
  /// recipe fits.
  bool suggestAnother(MealKey key, int seed) {
    final current = draftAt(key);
    final offered = _offered.putIfAbsent(key, () => {});
    if (current?.recipeId case final id?) offered.add(id);

    // That one meal, cooked, with the day's limits and what it leaves out:
    // a rule for its date, which applies only with day rules on (whatever
    // the owner's choice). The recipes offered already are left out that
    // day. No Must include: it would come straight back.
    PlannedMealDraft? attempt() {
      final leaveOut = settings.leaveOutOn(key.$1);
      final rule = settings
          .ruleFor(key.$1)
          .copyWith(
            meals: () => {key.$2},
            people: () => settings.peopleOn(key.$1),
            leftovers: const {},
            includedRecipeIds: const {},
            leaveOut: () => leaveOut.copyWith(
              recipeIds: {...leaveOut.recipeIds, ...offered},
            ),
          );
      return generatePlan(
        settings: settings.copyWith(
          perDay: true,
          dates: {...settings.dates, key.$1: rule},
          leftovers: LeftoverRule.off,
          includedRecipeIds: const {},
        ),
        period: PlanPeriod(key.$1, key.$1),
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
        seed: seed,
      ).meals.firstOrNull;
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
    _replaceRecipe(key, pick.recipeId!, pick.variantId);
    offered.add(pick.recipeId!);
    return true;
  }

  /// The owner's pick for the meal at [key]: cooked the way that fits the
  /// day's time limits, if one does. The meal is then locked, with its
  /// leftovers.
  void setRecipe(MealKey key, String recipeId) {
    final r = _byId[recipeId];
    final variantId = r == null
        ? null
        : wayToCook(r, settings.limitsOn(key.$1)).variantId;
    _replaceRecipe(key, recipeId, variantId);
    for (final m in _group(key)) {
      _locked.add(m.key);
    }
  }

  /// Nothing at [key], even after regenerating. A cooked meal's leftovers
  /// go too (their meal opens up again); removing leftovers makes the
  /// meal they come from for fewer.
  void remove(MealKey key) {
    final m = draftAt(key);
    _removed.add(key);
    if (m == null) return;
    if (m.mode == MealMode.leftovers) {
      _shareServings(m, -m.people);
    } else {
      for (final l in _meals.where((x) => x.leftoverOf == key).toList()) {
        _meals.remove(l);
        _locked.remove(l.key);
      }
    }
    _meals.remove(m);
    _locked.remove(key);
  }

  /// Everything the owner can change, for Undo.
  PlanEditorState get state => PlanEditorState._(
    _seed,
    [..._meals],
    [..._warnings],
    {..._locked},
    {..._removed},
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
  }

  void _replaceRecipe(MealKey key, String recipeId, String? variantId) {
    _removed.remove(key);
    final current = draftAt(key);
    if (current == null) {
      _meals
        ..add(
          PlannedMealDraft(
            day: key.$1,
            slot: key.$2,
            mode: MealMode.cook,
            recipeId: recipeId,
            variantId: variantId,
            servings: settings.peopleOn(key.$1),
            people: settings.peopleOn(key.$1),
          ),
        )
        ..sort(_byTime);
      return;
    }
    final i = _meals.indexOf(current);
    if (current.mode == MealMode.leftovers) {
      _shareServings(current, -current.people);
      _locked.remove(key);
      _meals[i] = current.copyWith(
        mode: MealMode.cook,
        recipeId: recipeId,
        variantId: () => variantId,
        servings: current.people,
        leftoverOf: () => null,
      );
      return;
    }
    if (current.mode != MealMode.cook) return;
    for (var j = 0; j < _meals.length; j++) {
      final m = _meals[j];
      if (m.key == key || m.leftoverOf == key) {
        _meals[j] = m.copyWith(recipeId: recipeId, variantId: () => variantId);
      }
    }
  }

  /// The servings of the meal [leftovers] come from change [by] (its extra
  /// servings were for them), never below the people it feeds.
  void _shareServings(PlannedMealDraft leftovers, int by) {
    final i = _meals.indexWhere((m) => m.key == leftovers.leftoverOf);
    if (i < 0) return;
    final source = _meals[i];
    _meals[i] = source.copyWith(
      servings: max(source.people, source.servings + by),
    );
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
    return byDay != 0 ? byDay : a.slot.index - b.slot.index;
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
  );

  final int _seed;
  final List<PlannedMealDraft> _meals;
  final List<String> _warnings;
  final Set<MealKey> _locked;
  final Set<MealKey> _removed;
}
