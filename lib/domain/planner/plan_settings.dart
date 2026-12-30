import '../recipes/recipe_enums.dart';
import '../recipes/versions.dart';
import 'aim.dart';
import 'day.dart';
import 'plan_enums.dart';

/// What a plan, or one day of it, never picks (D-062): these recipes by
/// name ("had it last week"), recipes with any of these tags ("no Indian",
/// "nothing that needs the oven"), and recipes with an ingredient
/// containing any of these words ("mushroom").
class LeaveOut {
  const LeaveOut({
    this.recipeIds = const {},
    this.tagIds = const {},
    this.ingredients = const [],
  });

  static const none = LeaveOut();

  final Set<String> recipeIds;
  final Set<String> tagIds;
  final List<String> ingredients;

  /// How many things are left out.
  int get length => recipeIds.length + tagIds.length + ingredients.length;

  bool get isEmpty => length == 0;

  /// Everything this or [other] leaves out.
  LeaveOut plus(LeaveOut other) => LeaveOut(
    recipeIds: {...recipeIds, ...other.recipeIds},
    tagIds: {...tagIds, ...other.tagIds},
    ingredients: [
      ...ingredients,
      for (final w in other.ingredients)
        if (!ingredients.contains(w)) w,
    ],
  );

  LeaveOut copyWith({
    Set<String>? recipeIds,
    Set<String>? tagIds,
    List<String>? ingredients,
  }) => LeaveOut(
    recipeIds: recipeIds ?? this.recipeIds,
    tagIds: tagIds ?? this.tagIds,
    ingredients: ingredients ?? this.ingredients,
  );

  Map<String, Object?> toJson() => {
    'recipeIds': [...recipeIds]..sort(),
    'tagIds': [...tagIds]..sort(),
    'ingredients': ingredients,
  };

  factory LeaveOut.fromJson(Map<String, Object?> json) => LeaveOut(
    recipeIds: {..._list(json['recipeIds']).whereType<String>()},
    tagIds: {..._list(json['tagIds']).whereType<String>()},
    ingredients: [..._list(json['ingredients']).whereType<String>()],
  );

  @override
  bool operator ==(Object other) =>
      other is LeaveOut &&
      _sameSet(other.recipeIds, recipeIds) &&
      _sameSet(other.tagIds, tagIds) &&
      other.ingredients.length == ingredients.length &&
      other.ingredients.toSet().containsAll(ingredients);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(recipeIds),
    Object.hashAllUnordered(tagIds),
    Object.hashAllUnordered(ingredients),
  );

  @override
  String toString() => 'LeaveOut($recipeIds, $tagIds, $ingredients)';
}

/// The most days apart a meal's leftovers can be from the meal that made
/// them (D-046, D-110): "Cook extra for" up to 3 days later, "Eat
/// leftovers here" from up to 3 days before.
const leftoverDays = 3;

/// What a meal does about leftovers, on its sheet (D-110).
enum LeftoverChoice {
  /// Cooked with extra servings for a later meal ([MealLeftovers.slot],
  /// [MealLeftovers.days] later).
  cookExtra,

  /// Eaten from the extra servings of an earlier meal, at most
  /// [MealLeftovers.days] before.
  eatHere,

  /// Always cooked fresh, and never makes extra.
  never,
}

/// A meal's own leftover choice (D-110). A meal without one ("As usual")
/// follows the plan's Leftovers rule ([PlanSettings.leftovers], D-030).
class MealLeftovers {
  const MealLeftovers.cookExtra(MealSlot this.slot, {this.days = 1})
    : choice = LeftoverChoice.cookExtra;
  const MealLeftovers.eatHere({this.days = leftoverDays})
    : choice = LeftoverChoice.eatHere,
      slot = null;
  const MealLeftovers._never()
    : choice = LeftoverChoice.never,
      slot = null,
      days = 0;

  static const never = MealLeftovers._never();

  final LeftoverChoice choice;

  /// For [LeftoverChoice.cookExtra]: the meal the leftovers are eaten at.
  final MealSlot? slot;

  /// For [LeftoverChoice.cookExtra]: how many days later (1 is the next
  /// day). For [LeftoverChoice.eatHere]: at most how many days before.
  final int days;

  Map<String, Object?> toJson() => {
    'choice': choice.name,
    'slot': ?slot?.name,
    if (choice != LeftoverChoice.never) 'days': days,
  };

  static MealLeftovers? fromJson(Object? json) {
    if (json is! Map) return null;
    final days = switch (json['days']) {
      final num d => d.toInt().clamp(1, leftoverDays),
      _ => null,
    };
    return switch (_enumByName(LeftoverChoice.values, json['choice'])) {
      LeftoverChoice.cookExtra => switch (_enumByName(
        MealSlot.values,
        json['slot'],
      )) {
        final s? => MealLeftovers.cookExtra(s, days: days ?? 1),
        null => null,
      },
      LeftoverChoice.eatHere => MealLeftovers.eatHere(
        days: days ?? leftoverDays,
      ),
      LeftoverChoice.never => never,
      null => null,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is MealLeftovers &&
      other.choice == choice &&
      other.slot == slot &&
      other.days == days;

  @override
  int get hashCode => Object.hash(choice, slot, days);

  @override
  String toString() => 'MealLeftovers(${toJson()})';
}

/// How many dishes of each kind a meal has (D-110). Sides follow the
/// sides session's rules (D-115 on): [sides] null is each main's own
/// suggested number; [sidesFromList] picks from each main's "Goes with"
/// list, else at random.
/// Where a meal's main dish comes from (D-108).
enum MainFrom {
  /// A recipe, as always.
  recipe('Recipe'),

  /// A recipe or single items, as it happens (half the time each).
  either('Either'),

  /// Single items only: a banana and a yogurt for breakfast.
  items('Simple foods'),

  /// Meal formulas only (D-415). With [recipe] and [either] the formulas
  /// for the meal come up among the recipes.
  formulas('Meal formulas');

  const MainFrom(this.label);
  final String label;
}

class Dishes {
  const Dishes({
    this.mains = 1,
    this.sides,
    this.sidesFromList = true,
    this.desserts = 0,
    this.drinks = 1,
    this.mainFrom = MainFrom.recipe,
    this.items,
  });

  /// One main, its own sides and a drink (D-210).
  static const usual = Dishes();

  /// A snack's: one main, no drink (D-210).
  static const usualSnack = Dishes(drinks: 0);

  /// What a [slot] meal has when nothing says otherwise: a drink with
  /// every meal but a snack (the owner, D-210).
  static Dishes usualAt(MealSlot slot) =>
      slot == MealSlot.snack ? usualSnack : usual;

  /// The most of one kind a meal can ask for.
  static const most = 3;

  /// The most single items a meal is made of.
  static const mostItems = 6;

  final int mains;
  final int? sides;
  final bool sidesFromList;
  final int desserts;
  final int drinks;

  /// Where the main dish comes from (with [mains] above 0): a recipe,
  /// single items, either (D-108), or only meal formulas (D-415), which
  /// bring their own sides.
  final MainFrom mainFrom;

  /// How many single items make the main, when it's single items; null:
  /// as many as bring the meal to its share of the day's calorie target
  /// (D-108), or [defaultItems] without targets.
  final int? items;

  /// Single items in a meal of them when neither a number nor targets say.
  static const defaultItems = 2;

  /// No dish at all: the meal isn't planned.
  bool get isNone =>
      mains == 0 && (sides ?? 0) == 0 && desserts == 0 && drinks == 0;

  Dishes copyWith({
    int? mains,
    int? Function()? sides,
    bool? sidesFromList,
    int? desserts,
    int? drinks,
    MainFrom? mainFrom,
    int? Function()? items,
  }) => Dishes(
    mains: mains ?? this.mains,
    sides: sides == null ? this.sides : sides(),
    sidesFromList: sidesFromList ?? this.sidesFromList,
    desserts: desserts ?? this.desserts,
    drinks: drinks ?? this.drinks,
    mainFrom: mainFrom ?? this.mainFrom,
    items: items == null ? this.items : items(),
  );

  Map<String, Object?> toJson() => {
    'mains': mains,
    'sides': ?sides,
    'sidesFromList': sidesFromList,
    'desserts': desserts,
    // Not "drinks": that key's 0 was written before drinks had a default
    // ([fromJson]).
    'drinkCount': drinks,
    if (mainFrom != MainFrom.recipe) 'mainFrom': mainFrom.name,
    'items': ?items,
  };

  /// [usual]: the meal's own ([usualAt]), whose drinks a meal saved
  /// before D-210 gets: its "drinks" was 0 whether asked for or not. A
  /// number above 0 was asked for, and a meal with no other dish (one not
  /// planned) stays without a drink.
  static Dishes? fromJson(Object? json, {Dishes usual = Dishes.usual}) {
    if (json is! Map) return null;
    int count(Object? v, int fallback) =>
        v is num ? v.toInt().clamp(0, most) : fallback;
    final mains = count(json['mains'], 1);
    final sides = json['sides'] is num ? count(json['sides'], 0) : null;
    final desserts = count(json['desserts'], 0);
    final drinks = switch ((json['drinkCount'], json['drinks'])) {
      (final num n, _) => count(n, usual.drinks),
      (_, final num n) when n > 0 => count(n, 0),
      _ when mains == 0 && (sides ?? 0) == 0 && desserts == 0 => 0,
      _ => usual.drinks,
    };
    return Dishes(
      mains: mains,
      sides: sides,
      sidesFromList: json['sidesFromList'] is bool
          ? json['sidesFromList']! as bool
          : true,
      desserts: desserts,
      drinks: drinks,
      mainFrom:
          _enumByName(MainFrom.values, json['mainFrom']) ?? MainFrom.recipe,
      items: switch (json['items']) {
        final num n when n >= 1 => n.toInt().clamp(1, mostItems),
        _ => null,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Dishes &&
      other.mains == mains &&
      other.sides == sides &&
      other.sidesFromList == sidesFromList &&
      other.desserts == desserts &&
      other.drinks == drinks &&
      other.mainFrom == mainFrom &&
      other.items == items;

  @override
  int get hashCode => Object.hash(
    mains,
    sides,
    sidesFromList,
    desserts,
    drinks,
    mainFrom,
    items,
  );

  @override
  String toString() => 'Dishes(${toJson()})';
}

/// What one meal asks for (D-110): on every day ([PlanSettings.mealRules])
/// or on one day ([DayRule.mealRules]). Null is "as above": a day's meal
/// takes what every day's meal says, which takes the plan's own settings
/// ([PlanSettings.askAt]). [anyTime] lifts a time limit from above,
/// [Effort.hard] an effort limit. Must include is the meal's own only:
/// every day's lunch rule puts it on every lunch (D-120).
class MealRule {
  const MealRule({
    this.people,
    this.maxMinutes,
    this.maxPrepMinutes,
    this.maxCookMinutes,
    this.maxEffort,
    this.includedRecipeIds = const {},
    this.leaveOut,
    this.dishes,
    this.leftovers,
    this.drinkIds,
  });

  /// A time limit meaning "no limit for this meal", whatever is above.
  static const int anyTime = 0;

  /// How many people eat it.
  final int? people;

  /// Longest total, prep and cooking time of each dish, in minutes.
  final int? maxMinutes;
  final int? maxPrepMinutes;
  final int? maxCookMinutes;

  /// Hardest effort of each dish.
  final Effort? maxEffort;

  /// "Must include": each of these on this meal: on every day's (every
  /// lunch, D-120), or on one day's (D-110). Past the meal's number of
  /// mains if need be.
  final Set<String> includedRecipeIds;

  /// What it never picks, in place of what's above.
  final LeaveOut? leaveOut;
  final Dishes? dishes;

  /// Its own leftover choice; null: the plan's Leftovers rule.
  final MealLeftovers? leftovers;

  /// The drinks it must have (D-210): single items or recipes tagged
  /// Drink, each on every such meal, past its number of drinks if need
  /// be. Null: as above (a day's meal takes every day's); empty: none.
  final Set<String>? drinkIds;

  /// Nothing set: everything as above.
  bool get isPlain =>
      people == null &&
      maxMinutes == null &&
      maxPrepMinutes == null &&
      maxCookMinutes == null &&
      maxEffort == null &&
      includedRecipeIds.isEmpty &&
      leaveOut == null &&
      dishes == null &&
      leftovers == null &&
      drinkIds == null;

  /// What a meal asks for with this rule over [above] (what applies a
  /// level up): each field set here wins; [anyTime] and [Effort.hard] lift
  /// a limit.
  MealAsk applyTo(MealAsk above) {
    int? limit(int? own, int? up) => switch (own) {
      null => up,
      anyTime => null,
      final m => m,
    };
    return MealAsk(
      people: people ?? above.people,
      limits: TimeLimits(
        total: limit(maxMinutes, above.limits.total),
        prep: limit(maxPrepMinutes, above.limits.prep),
        cook: limit(maxCookMinutes, above.limits.cook),
      ),
      effort: switch (maxEffort) {
        null => above.effort,
        Effort.hard => null,
        final e => e,
      },
      leaveOut: leaveOut ?? above.leaveOut,
      dishes: dishes ?? above.dishes,
      leftovers: leftovers ?? above.leftovers,
      drinkIds: drinkIds ?? above.drinkIds,
    );
  }

  MealRule copyWith({
    int? Function()? people,
    int? Function()? maxMinutes,
    int? Function()? maxPrepMinutes,
    int? Function()? maxCookMinutes,
    Effort? Function()? maxEffort,
    Set<String>? includedRecipeIds,
    LeaveOut? Function()? leaveOut,
    Dishes? Function()? dishes,
    MealLeftovers? Function()? leftovers,
    Set<String>? Function()? drinkIds,
  }) => MealRule(
    people: people == null ? this.people : people(),
    maxMinutes: maxMinutes == null ? this.maxMinutes : maxMinutes(),
    maxPrepMinutes: maxPrepMinutes == null
        ? this.maxPrepMinutes
        : maxPrepMinutes(),
    maxCookMinutes: maxCookMinutes == null
        ? this.maxCookMinutes
        : maxCookMinutes(),
    maxEffort: maxEffort == null ? this.maxEffort : maxEffort(),
    includedRecipeIds: includedRecipeIds ?? this.includedRecipeIds,
    leaveOut: leaveOut == null ? this.leaveOut : leaveOut(),
    dishes: dishes == null ? this.dishes : dishes(),
    leftovers: leftovers == null ? this.leftovers : leftovers(),
    drinkIds: drinkIds == null ? this.drinkIds : drinkIds(),
  );

  Map<String, Object?> toJson() => {
    'people': ?people,
    'maxMinutes': ?maxMinutes,
    'maxPrepMinutes': ?maxPrepMinutes,
    'maxCookMinutes': ?maxCookMinutes,
    'maxEffort': ?maxEffort?.name,
    if (includedRecipeIds.isNotEmpty)
      'includedRecipeIds': [...includedRecipeIds]..sort(),
    'leaveOut': ?leaveOut?.toJson(),
    'dishes': ?dishes?.toJson(),
    'leftovers': ?leftovers?.toJson(),
    if (drinkIds case final d?) 'drinkIds': [...d]..sort(),
  };

  /// [slot]: the meal it's for, whose usual dishes an old save gets
  /// ([Dishes.fromJson]).
  factory MealRule.fromJson(Map<String, Object?> json, {MealSlot? slot}) =>
      MealRule(
        people: switch (json['people']) {
          final num p when p >= 1 => p.toInt(),
          _ => null,
        },
        maxMinutes: _dayMinutes(json['maxMinutes']),
        maxPrepMinutes: _dayMinutes(json['maxPrepMinutes']),
        maxCookMinutes: _dayMinutes(json['maxCookMinutes']),
        maxEffort: _enumByName(Effort.values, json['maxEffort']),
        includedRecipeIds: {
          ..._list(json['includedRecipeIds']).whereType<String>(),
        },
        leaveOut: switch (json['leaveOut']) {
          final Map<Object?, Object?> m => LeaveOut.fromJson(
            m.cast<String, Object?>(),
          ),
          _ => null,
        },
        dishes: Dishes.fromJson(
          json['dishes'],
          usual: slot == null ? Dishes.usual : Dishes.usualAt(slot),
        ),
        leftovers: MealLeftovers.fromJson(json['leftovers']),
        drinkIds: switch (json['drinkIds']) {
          final List<Object?> l => {...l.whereType<String>()},
          _ => null,
        },
      );

  @override
  bool operator ==(Object other) =>
      other is MealRule &&
      other.people == people &&
      other.maxMinutes == maxMinutes &&
      other.maxPrepMinutes == maxPrepMinutes &&
      other.maxCookMinutes == maxCookMinutes &&
      other.maxEffort == maxEffort &&
      _sameSet(other.includedRecipeIds, includedRecipeIds) &&
      other.leaveOut == leaveOut &&
      other.dishes == dishes &&
      other.leftovers == leftovers &&
      _sameSet(other.drinkIds, drinkIds);

  @override
  int get hashCode => Object.hash(
    people,
    maxMinutes,
    maxPrepMinutes,
    maxCookMinutes,
    maxEffort,
    Object.hashAllUnordered(includedRecipeIds),
    leaveOut,
    dishes,
    leftovers,
    drinkIds == null ? null : Object.hashAllUnordered(drinkIds!),
  );

  @override
  String toString() => 'MealRule(${toJson()})';
}

/// What applies to one meal of one day, from the plan, every day's meal
/// and that day's meal ([PlanSettings.askAt], D-110).
class MealAsk {
  const MealAsk({
    this.people = 1,
    this.limits = TimeLimits.none,
    this.effort,
    this.leaveOut = LeaveOut.none,
    this.dishes = Dishes.usual,
    this.leftovers,
    this.drinkIds = const {},
  });

  final int people;

  /// Each dish's time limits.
  final TimeLimits limits;

  /// Each dish's hardest effort; null: any.
  final Effort? effort;
  final LeaveOut leaveOut;
  final Dishes dishes;

  /// The meal's own leftover choice; null: the plan's rule.
  final MealLeftovers? leftovers;

  /// The drinks it must have ([MealRule.drinkIds], D-210).
  final Set<String> drinkIds;
}

/// What one day of a plan asks for (D-040, D-046, D-062, D-110): the meals
/// to plan, what it must include, and what each of its meals asks for.
/// Set for a weekday ("every Monday", [PlanSettings.days], kept in
/// presets) or for one date ([PlanSettings.dates], kept with the plan
/// only); a date's rule wins over its weekday's, whole. Day rules apply
/// only while [PlanSettings.perDay] is on ("Each day on its own").
///
/// Before D-110 a day had its own People, Time, Effort, Leave out and
/// "Lunch from leftovers"; those are read into each of its meals now
/// ([DayRule.fromJson]).
class DayRule {
  const DayRule({
    this.meals,
    this.includedRecipeIds = const {},
    this.mealRules = const {},
  });

  /// Nothing planned that day.
  static const off = DayRule(meals: {});

  /// The meals planned that day; null: the plan's own
  /// ([PlanSettings.meals]). Empty: nothing that day.
  final Set<MealSlot>? meals;

  /// "Must include" that day: each of these recipes once, on a meal of
  /// that day it fits ("Chili on Wednesday").
  final Set<String> includedRecipeIds;

  /// What each meal that day asks for, over every day's ([D-110]).
  final Map<MealSlot, MealRule> mealRules;

  /// Nothing differs from the plan's own settings.
  bool get isPlain =>
      meals == null &&
      includedRecipeIds.isEmpty &&
      mealRules.values.every((r) => r.isPlain);

  /// This rule with [slot]'s meal asking for [rule] (a plain one is
  /// dropped).
  DayRule withMeal(MealSlot slot, MealRule rule) =>
      copyWith(mealRules: _withRule(mealRules, slot, rule));

  DayRule copyWith({
    Set<MealSlot>? Function()? meals,
    Set<String>? includedRecipeIds,
    Map<MealSlot, MealRule>? mealRules,
  }) => DayRule(
    meals: meals == null ? this.meals : meals(),
    includedRecipeIds: includedRecipeIds ?? this.includedRecipeIds,
    mealRules: mealRules ?? this.mealRules,
  );

  Map<String, Object?> toJson() => {
    if (meals case final m?) 'meals': _slotNames(m),
    if (includedRecipeIds.isNotEmpty)
      'includedRecipeIds': [...includedRecipeIds]..sort(),
    if (_mealRulesJson(mealRules) case final m when m.isNotEmpty)
      'mealRules': m,
  };

  /// A day whose every meal asks the same: what a day was before D-110
  /// (a day-wide People, Time, Effort and Leave out, and the meals eaten as
  /// [leftovers]), as meal rules.
  factory DayRule.everyMeal({
    Set<MealSlot>? meals,
    Set<String> includedRecipeIds = const {},
    int? people,
    int? maxMinutes,
    int? maxPrepMinutes,
    int? maxCookMinutes,
    Effort? maxEffort,
    LeaveOut? leaveOut,
    Set<MealSlot> leftovers = const {},
  }) {
    final base = MealRule(
      people: people,
      maxMinutes: maxMinutes,
      maxPrepMinutes: maxPrepMinutes,
      maxCookMinutes: maxCookMinutes,
      maxEffort: maxEffort,
      leaveOut: leaveOut,
    );
    return DayRule(
      meals: meals,
      includedRecipeIds: includedRecipeIds,
      mealRules: {
        for (final s in MealSlot.values)
          if (leftovers.contains(s)
                  ? base.copyWith(
                      leftovers: () => const MealLeftovers.eatHere(),
                    )
                  : base
              case final r when !r.isPlain)
            s: r,
      },
    );
  }

  /// Reads [toJson]'s output; anything unknown is left out.
  ///
  /// Older days had day-wide settings: `people`, the time limits,
  /// `maxEffort`, `leaveOut` (D-062; before it, `excludedTagIds` on top of
  /// the [plan]'s leave-outs) and `leftovers` (the meals eaten as
  /// leftovers). Each becomes that setting on every meal of the day
  /// ([DayRule.everyMeal]), so the day plans as before.
  factory DayRule.fromJson(
    Map<String, Object?> json, {
    LeaveOut plan = LeaveOut.none,
  }) {
    final oldTags = {..._list(json['excludedTagIds']).whereType<String>()};
    final dayWide = MealRule.fromJson(json);
    final old = DayRule.everyMeal(
      meals: json.containsKey('meals') ? _slots(json['meals']) : null,
      includedRecipeIds: {
        ..._list(json['includedRecipeIds']).whereType<String>(),
      },
      people: dayWide.people,
      maxMinutes: dayWide.maxMinutes,
      maxPrepMinutes: dayWide.maxPrepMinutes,
      maxCookMinutes: dayWide.maxCookMinutes,
      maxEffort: dayWide.maxEffort,
      leaveOut:
          dayWide.leaveOut ??
          (oldTags.isEmpty
              ? null
              : plan.copyWith(tagIds: {...plan.tagIds, ...oldTags})),
      leftovers: _slots(json['leftovers']),
    );
    final own = _mealRulesFromJson(json['mealRules']);
    return old.copyWith(mealRules: {...old.mealRules, ...own});
  }

  @override
  bool operator ==(Object other) =>
      other is DayRule &&
      _sameSet(other.meals, meals) &&
      _sameSet(other.includedRecipeIds, includedRecipeIds) &&
      _sameRules(other.mealRules, mealRules);

  @override
  int get hashCode => Object.hash(
    meals == null ? null : Object.hashAllUnordered(meals!),
    Object.hashAllUnordered(includedRecipeIds),
    Object.hashAllUnordered([
      for (final e in mealRules.entries)
        if (!e.value.isPlain) Object.hash(e.key, e.value),
    ]),
  );

  @override
  String toString() => 'DayRule(${toJson()})';
}

bool _sameSet<T>(Set<T>? a, Set<T>? b) => a == null
    ? b == null
    : b != null && a.length == b.length && a.containsAll(b);

/// Meal rules equal when every meal asks the same (a plain rule is the
/// same as none).
bool _sameRules(Map<MealSlot, MealRule> a, Map<MealSlot, MealRule> b) =>
    MealSlot.values.every(
      (s) => (a[s] ?? const MealRule()) == (b[s] ?? const MealRule()),
    );

Map<MealSlot, MealRule> _withRule(
  Map<MealSlot, MealRule> rules,
  MealSlot slot,
  MealRule rule,
) => {
  for (final e in rules.entries)
    if (e.key != slot) e.key: e.value,
  if (!rule.isPlain) slot: rule,
};

Map<String, Object?> _mealRulesJson(Map<MealSlot, MealRule> rules) => {
  for (final s in MealSlot.values)
    if (rules[s] case final r? when !r.isPlain) s.name: r.toJson(),
};

Map<MealSlot, MealRule> _mealRulesFromJson(Object? json) => {
  if (json is Map)
    for (final e in json.entries)
      if ((_enumByName(MealSlot.values, e.key), e.value) case (
        final s?,
        final Map<Object?, Object?> m,
      ))
        s: MealRule.fromJson(m.cast<String, Object?>(), slot: s),
};

/// A meal's time limit from JSON: minutes, or [MealRule.anyTime] (0).
int? _dayMinutes(Object? v) => switch (v) {
  final num m when m >= 0 => m.toInt(),
  _ => null,
};

/// A plan-wide time limit from JSON. Before 1c4 (D-046's legacy format)
/// `maxMinutes` was a map by weekday: that reads as no plan-wide limit.
int? _planMinutes(Object? v) => switch (v) {
  final num m when m > 0 => m.toInt(),
  _ => null,
};

/// Time limits in minutes for one meal (D-057); null: no limit. A time a
/// recipe doesn't give always fits.
class TimeLimits {
  const TimeLimits({this.total, this.prep, this.cook});

  static const none = TimeLimits();

  final int? total;
  final int? prep;
  final int? cook;

  bool get isNone => total == null && prep == null && cook == null;

  bool allows({int? total, int? prep, int? cook}) =>
      _within(total, this.total) &&
      _within(prep, this.prep) &&
      _within(cook, this.cook);

  static bool _within(int? minutes, int? limit) =>
      limit == null || minutes == null || minutes <= limit;

  @override
  bool operator ==(Object other) =>
      other is TimeLimits &&
      other.total == total &&
      other.prep == prep &&
      other.cook == cook;

  @override
  int get hashCode => Object.hash(total, prep, cook);

  @override
  String toString() => 'TimeLimits(total: $total, prep: $prep, cook: $cook)';
}

List<String> _slotNames(Set<MealSlot> slots) => [
  for (final s in MealSlot.values)
    if (slots.contains(s)) s.name,
];

Set<MealSlot> _slots(Object? names) => {
  for (final n in _list(names)) ?_enumByName(MealSlot.values, n),
};

Iterable<Object?> _list(Object? v) => v is List ? v : const [];

T? _enumByName<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

/// A Must include recipe ([PlanSettings.includesIn]) and where it goes:
/// on [day] (null: any day), at [slot] (null: any meal).
typedef Include = ({String id, Day? day, MealSlot? slot});

/// What a plan is generated from: the wizard's choices, saved in presets as
/// JSON (D-009). Presets are relative to the week (weekdays), never fixed
/// dates, so a preset works for any week: [dates] and [includedRecipeIds]
/// stay with the plan ([forPreset]). Defaults are the owner's (D-030).
class PlanSettings {
  const PlanSettings({
    this.shoppingDay = DateTime.sunday,
    this.meals = const {MealSlot.dinner},
    this.people = 1,
    this.leftovers = LeftoverRule.auto,
    this.maxMinutes,
    this.maxPrepMinutes,
    this.maxCookMinutes,
    this.maxEffort,
    this.mealRules = const {},
    this.perDay = false,
    this.days = const {},
    this.dates = const {},
    this.includedRecipeIds = const {},
    this.excludedRecipeIds = const {},
    this.excludedTagIds = const {},
    this.excludedIngredients = const [],
    this.cuisineWeights = const {},
    this.noRepeatDays = 7,
    this.favoritesFirst = true,
    this.allowAdvancePrep = true,
    this.versionChoice = VersionChoice.bestTasting,
    this.useHome = UseHome.prefer,
    this.aim = const Aim(),
  });

  /// No longer used: a shopping period's first day is its shopping day
  /// (D-040). Kept because the v3 → v4 upgrade reads it.
  final int shoppingDay;

  /// Which meals of the day to plan, unless a day's rule says otherwise.
  final Set<MealSlot> meals;

  /// How many people each meal is for.
  final int people;

  /// Where a dinner's extra servings go, besides the meals a day's rule
  /// asks to be leftovers.
  final LeftoverRule leftovers;

  /// Longest total time of every meal, in minutes; null: no limit.
  final int? maxMinutes;

  /// Longest prep time of every meal, in minutes; null: no limit.
  final int? maxPrepMinutes;

  /// Longest cooking time of every meal, in minutes; null: no limit.
  final int? maxCookMinutes;

  /// Hardest effort of every meal; null: any.
  final Effort? maxEffort;

  /// What each meal asks for on every day, over the settings above
  /// (D-110): "every lunch: 15 min", "every dinner: 2 people, a main and
  /// 2 sides".
  final Map<MealSlot, MealRule> mealRules;

  /// "Set each day on its own" (D-057): only while on do [days] and
  /// [dates] apply. Off, they stay saved, so switching it on again brings
  /// them back.
  final bool perDay;

  /// Rules for every Monday, Tuesday… ([DateTime.monday] (1) to
  /// [DateTime.sunday] (7)).
  final Map<int, DayRule> days;

  /// Rules for single dates, which win over [days]. Never in presets.
  final Map<Day, DayRule> dates;

  /// "Must include": each of these recipes is planned once, on a meal it
  /// fits (D-057). For this plan only: never in presets. Only while
  /// [perDay] is off: on, each day has its own (D-062).
  final Set<String> includedRecipeIds;

  /// Never picked: these recipes ("had it last week").
  final Set<String> excludedRecipeIds;

  /// Never picked: recipes with any of these tags ("no Indian", "nothing
  /// that needs the oven").
  final Set<String> excludedTagIds;

  /// Never picked: recipes with an ingredient containing any of these
  /// words ("mushroom").
  final List<String> excludedIngredients;

  /// Cuisine tag id → weight. Missing means 1; 2 is twice as likely; 0
  /// means never.
  final Map<String, double> cuisineWeights;

  /// The same recipe isn't planned again within this many days (also
  /// counting what was planned before this plan).
  final int noRepeatDays;

  /// Favorites and well-rated recipes come up more often.
  final bool favoritesFirst;

  /// Recipes that need prep ahead (marinating, thawing) may be picked.
  final bool allowAdvancePrep;

  /// Which version of a dish with several (Chili A, B, C) is planned
  /// (D-230): the best tasting, the quickest, or any.
  final VersionChoice versionChoice;

  /// How much the plan leans on the food at home: the pantry's and the
  /// leftovers list's (D-420).
  final UseHome useHome;

  /// Adjust → Targets (D-140): aiming at targets, which numbers, how a
  /// day splits, a weekly budget. Presets keep it.
  final Aim aim;

  /// The rule for [day] while [perDay] is on: its date's, else its
  /// weekday's, else none. Off: none.
  DayRule ruleFor(Day day) => perDay
      ? dates[day] ?? days[day.weekday] ?? const DayRule()
      : const DayRule();

  /// The meals to plan on [day].
  Set<MealSlot> mealsOn(Day day) => ruleFor(day).meals ?? meals;

  /// The plan-wide time limits.
  TimeLimits get limits =>
      TimeLimits(total: maxMinutes, prep: maxPrepMinutes, cook: maxCookMinutes);

  /// What the whole plan leaves out.
  LeaveOut get leaveOut => LeaveOut(
    recipeIds: excludedRecipeIds,
    tagIds: excludedTagIds,
    ingredients: excludedIngredients,
  );

  /// These settings leaving out [l] for the whole plan.
  PlanSettings withLeaveOut(LeaveOut l) => copyWith(
    excludedRecipeIds: l.recipeIds,
    excludedTagIds: l.tagIds,
    excludedIngredients: l.ingredients,
  );

  /// What [slot] on [day] asks for (D-110): that day's meal's own (with
  /// [perDay] on), else every day's meal's ([mealRules]), else the plan's.
  /// A Leave out replaces the one above whole; [MealRule.anyTime] and
  /// [Effort.hard] lift a limit from above.
  MealAsk askAt(Day day, MealSlot slot) =>
      _ask(slot, ruleFor(day).mealRules[slot]);

  /// What [slot] asks for on every day, before any day's own: what the
  /// meal's sheet under "All days at once" shows.
  MealAsk askEvery(MealSlot slot) => _ask(slot, null);

  MealAsk _ask(MealSlot slot, MealRule? own) {
    final plan = planAskAt(slot);
    final every = mealRules[slot]?.applyTo(plan) ?? plan;
    return own?.applyTo(every) ?? every;
  }

  /// What a [slot] meal asks for from the plan's own settings alone,
  /// before any meal's: its usual dishes ([Dishes.usualAt]).
  MealAsk planAskAt(MealSlot slot) => MealAsk(
    people: people,
    limits: limits,
    effort: maxEffort == Effort.hard ? null : maxEffort,
    leaveOut: leaveOut,
    dishes: Dishes.usualAt(slot),
  );

  /// These settings with every day's [slot] asking for [rule].
  PlanSettings withMealRule(MealSlot slot, MealRule rule) =>
      copyWith(mealRules: _withRule(mealRules, slot, rule));

  /// The recipes Must include puts in the plan, each with the day and the
  /// meal it goes on (null: any; a meal without a day is every such meal,
  /// D-120). With [perDay] off: the plan's own and
  /// every day's meals' ([mealRules]); on: each day's and its meals'
  /// (D-062, D-110). Never both. A recipe in a meal's list as well as in
  /// the plan's (or the day's) goes on that meal only.
  List<Include> includesIn(PlanPeriod period) {
    List<Include> from(
      Set<String> any,
      Map<MealSlot, MealRule> meals,
      Day? day,
    ) {
      final byMeal = [
        for (final s in MealSlot.values)
          for (final id in [...?meals[s]?.includedRecipeIds]..sort())
            (id: id, day: day, slot: s),
      ];
      final onMeals = {for (final i in byMeal) i.id};
      return [
        for (final id in [...any]..sort())
          if (!onMeals.contains(id)) (id: id, day: day, slot: null),
        ...byMeal,
      ];
    }

    return perDay
        ? [
            for (final day in period.days)
              ...from(
                ruleFor(day).includedRecipeIds,
                ruleFor(day).mealRules,
                day,
              ),
          ]
        : from(includedRecipeIds, mealRules, null);
  }

  /// These settings with nothing planned on the weekdays not in
  /// [weekdays] (and day rules on, so that applies).
  PlanSettings onlyOn(Set<int> weekdays) => copyWith(
    perDay: true,
    days: {
      ...days,
      for (var w = 1; w <= 7; w++)
        if (!weekdays.contains(w)) w: DayRule.off,
    },
  );

  /// What a preset and "Last used" keep: everything but the rules for
  /// single dates and Must include, which are for one plan.
  PlanSettings get forPreset => copyWith(
    dates: const {},
    includedRecipeIds: const {},
    mealRules: {
      for (final e in mealRules.entries)
        if (e.value.copyWith(includedRecipeIds: const {}) case final r
            when !r.isPlain)
          e.key: r,
    },
  );

  PlanSettings copyWith({
    int? shoppingDay,
    Set<MealSlot>? meals,
    int? people,
    LeftoverRule? leftovers,
    int? Function()? maxMinutes,
    int? Function()? maxPrepMinutes,
    int? Function()? maxCookMinutes,
    Effort? Function()? maxEffort,
    Map<MealSlot, MealRule>? mealRules,
    bool? perDay,
    Map<int, DayRule>? days,
    Map<Day, DayRule>? dates,
    Set<String>? includedRecipeIds,
    Set<String>? excludedRecipeIds,
    Set<String>? excludedTagIds,
    List<String>? excludedIngredients,
    Map<String, double>? cuisineWeights,
    int? noRepeatDays,
    bool? favoritesFirst,
    bool? allowAdvancePrep,
    VersionChoice? versionChoice,
    UseHome? useHome,
    Aim? aim,
  }) => PlanSettings(
    shoppingDay: shoppingDay ?? this.shoppingDay,
    meals: meals ?? this.meals,
    people: people ?? this.people,
    leftovers: leftovers ?? this.leftovers,
    maxMinutes: maxMinutes == null ? this.maxMinutes : maxMinutes(),
    maxPrepMinutes: maxPrepMinutes == null
        ? this.maxPrepMinutes
        : maxPrepMinutes(),
    maxCookMinutes: maxCookMinutes == null
        ? this.maxCookMinutes
        : maxCookMinutes(),
    maxEffort: maxEffort == null ? this.maxEffort : maxEffort(),
    mealRules: mealRules ?? this.mealRules,
    perDay: perDay ?? this.perDay,
    days: days ?? this.days,
    dates: dates ?? this.dates,
    includedRecipeIds: includedRecipeIds ?? this.includedRecipeIds,
    excludedRecipeIds: excludedRecipeIds ?? this.excludedRecipeIds,
    excludedTagIds: excludedTagIds ?? this.excludedTagIds,
    excludedIngredients: excludedIngredients ?? this.excludedIngredients,
    cuisineWeights: cuisineWeights ?? this.cuisineWeights,
    noRepeatDays: noRepeatDays ?? this.noRepeatDays,
    favoritesFirst: favoritesFirst ?? this.favoritesFirst,
    allowAdvancePrep: allowAdvancePrep ?? this.allowAdvancePrep,
    versionChoice: versionChoice ?? this.versionChoice,
    useHome: useHome ?? this.useHome,
    aim: aim ?? this.aim,
  );

  Map<String, Object?> toJson() => {
    'shoppingDay': shoppingDay,
    'meals': _slotNames(meals),
    'people': people,
    'leftovers': leftovers.name,
    'maxMinutes': ?maxMinutes,
    'maxPrepMinutes': ?maxPrepMinutes,
    'maxCookMinutes': ?maxCookMinutes,
    'maxEffort': ?maxEffort?.name,
    'mealRules': _mealRulesJson(mealRules),
    'perDay': perDay,
    'days': {
      for (final w in [...days.keys]..sort())
        if (!days[w]!.isPlain) '$w': days[w]!.toJson(),
    },
    // A plain rule for a date still counts: that day is as usual, whatever
    // its weekday's rule says.
    'dates': {
      for (final d in [...dates.keys]..sort()) d.iso: dates[d]!.toJson(),
    },
    'includedRecipeIds': [...includedRecipeIds]..sort(),
    'excludedRecipeIds': [...excludedRecipeIds],
    'excludedTagIds': [...excludedTagIds],
    'excludedIngredients': excludedIngredients,
    'cuisineWeights': cuisineWeights,
    'noRepeatDays': noRepeatDays,
    'favoritesFirst': favoritesFirst,
    'allowAdvancePrep': allowAdvancePrep,
    'versionChoice': versionChoice.name,
    'useHome': useHome.name,
    if (!aim.isPlain) 'aim': aim.toJson(),
  };

  /// Reads [toJson]'s output. Unknown or missing values fall back to the
  /// defaults, so presets saved by older versions still load: before
  /// [days], they had `weekdays`, and `maxMinutes` and `maxEffort` as maps
  /// by weekday (the same keys now hold the plan-wide limits: a map reads
  /// as none). Before [perDay], day rules always applied, so it's on when
  /// missing and there are any.
  factory PlanSettings.fromJson(Map<String, Object?> json) {
    const d = PlanSettings();
    const enumByName = _enumByName;
    const list = _list;
    Map<String, Object?> map(Object? v) =>
        v is Map ? v.cast<String, Object?>() : const {};
    int? integer(Object? v) => v is num ? v.toInt() : null;
    int? weekday(String key) => switch (int.tryParse(key)) {
      final w? when w >= 1 && w <= 7 => w,
      _ => null,
    };

    // A day's leave-outs from before D-062 add to the plan's.
    final leaveOut = LeaveOut(
      recipeIds: {...list(json['excludedRecipeIds']).whereType<String>()},
      tagIds: {...list(json['excludedTagIds']).whereType<String>()},
      ingredients: [...list(json['excludedIngredients']).whereType<String>()],
    );
    DayRule rule(Object? v) => DayRule.fromJson(map(v), plan: leaveOut);

    final Map<int, DayRule> days;
    if (json.containsKey('days')) {
      days = {
        for (final e in map(json['days']).entries)
          ?weekday(e.key): rule(e.value),
      };
    } else {
      final planned = json.containsKey('weekdays')
          ? {
              for (final w in list(json['weekdays']).map(integer))
                if (w != null && w >= 1 && w <= 7) w,
            }
          : {1, 2, 3, 4, 5, 6, 7};
      final minutes = {
        for (final e in map(json['maxMinutes']).entries)
          if ((weekday(e.key), integer(e.value)) case (final w?, final m?))
            w: m,
      };
      final effort = {
        for (final e in map(json['maxEffort']).entries)
          if ((weekday(e.key), enumByName(Effort.values, e.value)) case (
            final w?,
            final x?,
          ))
            w: x,
      };
      days = {
        for (var w = 1; w <= 7; w++)
          if (DayRule.fromJson({
                if (!planned.contains(w)) 'meals': const <String>[],
                'maxMinutes': ?minutes[w],
                'maxEffort': ?effort[w]?.name,
              })
              case final rule when !rule.isPlain)
            w: rule,
      };
    }

    final dates = {
      for (final e in map(json['dates']).entries)
        ?_tryDay(e.key): rule(e.value),
    };

    return PlanSettings(
      shoppingDay: switch (integer(json['shoppingDay'])) {
        final w? when w >= 1 && w <= 7 => w,
        _ => d.shoppingDay,
      },
      meals: json.containsKey('meals') ? _slots(json['meals']) : d.meals,
      people: switch (integer(json['people'])) {
        final p? when p >= 1 => p,
        _ => d.people,
      },
      leftovers:
          enumByName(LeftoverRule.values, json['leftovers']) ?? d.leftovers,
      maxMinutes: _planMinutes(json['maxMinutes']),
      maxPrepMinutes: _planMinutes(json['maxPrepMinutes']),
      maxCookMinutes: _planMinutes(json['maxCookMinutes']),
      maxEffort: enumByName(Effort.values, json['maxEffort']),
      mealRules: _mealRulesFromJson(json['mealRules']),
      perDay: switch (json['perDay']) {
        final bool on => on,
        _ => days.isNotEmpty || dates.isNotEmpty,
      },
      days: days,
      dates: dates,
      includedRecipeIds: {
        ...list(json['includedRecipeIds']).whereType<String>(),
      },
      excludedRecipeIds: leaveOut.recipeIds,
      excludedTagIds: leaveOut.tagIds,
      excludedIngredients: leaveOut.ingredients,
      cuisineWeights: {
        for (final e in map(json['cuisineWeights']).entries)
          if (e.value case final num w) e.key: w.toDouble(),
      },
      noRepeatDays: integer(json['noRepeatDays']) ?? d.noRepeatDays,
      favoritesFirst: json['favoritesFirst'] is bool
          ? json['favoritesFirst']! as bool
          : d.favoritesFirst,
      allowAdvancePrep: json['allowAdvancePrep'] is bool
          ? json['allowAdvancePrep']! as bool
          : d.allowAdvancePrep,
      versionChoice:
          enumByName(VersionChoice.values, json['versionChoice']) ??
          d.versionChoice,
      useHome: enumByName(UseHome.values, json['useHome']) ?? d.useHome,
      aim: Aim.fromJson(json['aim']),
    );
  }
}

Day? _tryDay(String iso) {
  try {
    return Day.parse(iso);
  } on FormatException {
    return null;
  } on RangeError {
    return null;
  }
}
