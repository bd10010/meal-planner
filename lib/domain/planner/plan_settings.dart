import '../recipes/recipe_enums.dart';
import 'plan_enums.dart';

/// What a plan is generated from: the wizard's choices, saved in presets as
/// JSON (D-009). Everything is relative to the week (weekdays), never fixed
/// dates, so a preset works for any week. Defaults are the owner's (D-030).
class PlanSettings {
  const PlanSettings({
    this.shoppingDay = DateTime.sunday,
    this.meals = const {MealSlot.dinner},
    this.weekdays = const {1, 2, 3, 4, 5, 6, 7},
    this.people = 1,
    this.leftovers = LeftoverRule.auto,
    this.maxMinutes = const {},
    this.maxEffort = const {},
    this.excludedRecipeIds = const {},
    this.excludedTagIds = const {},
    this.excludedIngredients = const [],
    this.cuisineWeights = const {},
    this.noRepeatDays = 7,
    this.favoritesFirst = true,
    this.allowAdvancePrep = true,
  });

  /// [DateTime.monday] (1) to [DateTime.sunday] (7). A plan covers the
  /// week after it.
  final int shoppingDay;

  /// Which meals of the day to plan.
  final Set<MealSlot> meals;

  /// Which days of the week to plan (1–7); the others are left empty.
  final Set<int> weekdays;

  /// How many people each meal is for.
  final int people;

  final LeftoverRule leftovers;

  /// Longest total time per weekday, in minutes ("quick Mondays").
  final Map<int, int> maxMinutes;

  /// Hardest effort per weekday ("easy Mondays").
  final Map<int, Effort> maxEffort;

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

  PlanSettings copyWith({
    int? shoppingDay,
    Set<MealSlot>? meals,
    Set<int>? weekdays,
    int? people,
    LeftoverRule? leftovers,
    Map<int, int>? maxMinutes,
    Map<int, Effort>? maxEffort,
    Set<String>? excludedRecipeIds,
    Set<String>? excludedTagIds,
    List<String>? excludedIngredients,
    Map<String, double>? cuisineWeights,
    int? noRepeatDays,
    bool? favoritesFirst,
    bool? allowAdvancePrep,
  }) => PlanSettings(
    shoppingDay: shoppingDay ?? this.shoppingDay,
    meals: meals ?? this.meals,
    weekdays: weekdays ?? this.weekdays,
    people: people ?? this.people,
    leftovers: leftovers ?? this.leftovers,
    maxMinutes: maxMinutes ?? this.maxMinutes,
    maxEffort: maxEffort ?? this.maxEffort,
    excludedRecipeIds: excludedRecipeIds ?? this.excludedRecipeIds,
    excludedTagIds: excludedTagIds ?? this.excludedTagIds,
    excludedIngredients: excludedIngredients ?? this.excludedIngredients,
    cuisineWeights: cuisineWeights ?? this.cuisineWeights,
    noRepeatDays: noRepeatDays ?? this.noRepeatDays,
    favoritesFirst: favoritesFirst ?? this.favoritesFirst,
    allowAdvancePrep: allowAdvancePrep ?? this.allowAdvancePrep,
  );

  Map<String, Object?> toJson() => {
    'shoppingDay': shoppingDay,
    'meals': [
      for (final m in MealSlot.values)
        if (meals.contains(m)) m.name,
    ],
    'weekdays': [...weekdays]..sort(),
    'people': people,
    'leftovers': leftovers.name,
    'maxMinutes': {for (final e in maxMinutes.entries) '${e.key}': e.value},
    'maxEffort': {for (final e in maxEffort.entries) '${e.key}': e.value.name},
    'excludedRecipeIds': [...excludedRecipeIds],
    'excludedTagIds': [...excludedTagIds],
    'excludedIngredients': excludedIngredients,
    'cuisineWeights': cuisineWeights,
    'noRepeatDays': noRepeatDays,
    'favoritesFirst': favoritesFirst,
    'allowAdvancePrep': allowAdvancePrep,
  };

  /// Reads [toJson]'s output. Unknown or missing values fall back to the
  /// defaults, so presets saved by older versions still load.
  factory PlanSettings.fromJson(Map<String, Object?> json) {
    const d = PlanSettings();
    T? enumByName<T extends Enum>(List<T> values, Object? name) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return null;
    }

    Iterable<Object?> list(Object? v) => v is List ? v : const [];
    Map<String, Object?> map(Object? v) =>
        v is Map ? v.cast<String, Object?>() : const {};
    int? integer(Object? v) => v is num ? v.toInt() : null;

    return PlanSettings(
      shoppingDay: switch (integer(json['shoppingDay'])) {
        final w? when w >= 1 && w <= 7 => w,
        _ => d.shoppingDay,
      },
      meals: json.containsKey('meals')
          ? {
              for (final n in list(json['meals']))
                ?enumByName(MealSlot.values, n),
            }
          : d.meals,
      weekdays: json.containsKey('weekdays')
          ? {
              for (final w in list(json['weekdays']).map(integer))
                if (w != null && w >= 1 && w <= 7) w,
            }
          : d.weekdays,
      people: switch (integer(json['people'])) {
        final p? when p >= 1 => p,
        _ => d.people,
      },
      leftovers:
          enumByName(LeftoverRule.values, json['leftovers']) ?? d.leftovers,
      maxMinutes: {
        for (final e in map(json['maxMinutes']).entries)
          if ((int.tryParse(e.key), integer(e.value)) case (final w?, final m?))
            w: m,
      },
      maxEffort: {
        for (final e in map(json['maxEffort']).entries)
          if ((int.tryParse(e.key), enumByName(Effort.values, e.value)) case (
            final w?,
            final effort?,
          ))
            w: effort,
      },
      excludedRecipeIds: {
        ...list(json['excludedRecipeIds']).whereType<String>(),
      },
      excludedTagIds: {...list(json['excludedTagIds']).whereType<String>()},
      excludedIngredients: [
        ...list(json['excludedIngredients']).whereType<String>(),
      ],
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
    );
  }
}
