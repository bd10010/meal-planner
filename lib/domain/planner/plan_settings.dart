import '../recipes/recipe_enums.dart';
import 'day.dart';
import 'plan_enums.dart';

/// What one day of a plan asks for (D-040, D-046, D-057): the meals to
/// plan, how quick and easy they must be, which are leftovers, and tags to
/// leave out. Set for a weekday ("every Monday", [PlanSettings.days], kept
/// in presets) or for one date ([PlanSettings.dates], kept with the plan
/// only); a date's rule wins over its weekday's. Day rules apply only while
/// [PlanSettings.perDay] is on.
///
/// Its limits are the plan's own when null ([PlanSettings.limitsOn]), so a
/// day can be stricter or looser than the plan: [anyTime] lifts a plan's
/// time limit that day, [Effort.hard] its effort limit.
class DayRule {
  const DayRule({
    this.meals,
    this.maxMinutes,
    this.maxPrepMinutes,
    this.maxCookMinutes,
    this.maxEffort,
    this.leftovers = const {},
    this.excludedTagIds = const {},
  });

  /// Nothing planned that day.
  static const off = DayRule(meals: {});

  /// A time limit meaning "no limit that day", even when the plan has one.
  static const int anyTime = 0;

  /// The meals planned that day; null: the plan's own
  /// ([PlanSettings.meals]). Empty: nothing that day.
  final Set<MealSlot>? meals;

  /// Longest total time, in minutes ("quick Monday"); null: the plan's.
  final int? maxMinutes;

  /// Longest prep time, in minutes; null: the plan's.
  final int? maxPrepMinutes;

  /// Longest cooking time, in minutes; null: the plan's.
  final int? maxCookMinutes;

  /// Hardest effort ("easy Monday"); null: the plan's.
  final Effort? maxEffort;

  /// Meals that day eaten as leftovers: an earlier meal is cooked bigger.
  final Set<MealSlot> leftovers;

  /// Never picked that day: recipes with any of these tags ("no oven on
  /// Wednesday"), on top of the plan's own.
  final Set<String> excludedTagIds;

  /// The time limits that apply with this rule: its own, else [plan]'s;
  /// [anyTime] is no limit.
  TimeLimits limitsWith(TimeLimits plan) {
    int? limit(int? own, int? planned) => switch (own ?? planned) {
      anyTime => null,
      final m => m,
    };
    return TimeLimits(
      total: limit(maxMinutes, plan.total),
      prep: limit(maxPrepMinutes, plan.prep),
      cook: limit(maxCookMinutes, plan.cook),
    );
  }

  /// The hardest effort with this rule: its own, else [plan]; null (or
  /// [Effort.hard]): any.
  Effort? effortWith(Effort? plan) => switch (maxEffort ?? plan) {
    Effort.hard => null,
    final e => e,
  };

  /// Nothing differs from the plan's own settings.
  bool get isPlain =>
      meals == null &&
      maxMinutes == null &&
      maxPrepMinutes == null &&
      maxCookMinutes == null &&
      maxEffort == null &&
      leftovers.isEmpty &&
      excludedTagIds.isEmpty;

  DayRule copyWith({
    Set<MealSlot>? Function()? meals,
    int? Function()? maxMinutes,
    int? Function()? maxPrepMinutes,
    int? Function()? maxCookMinutes,
    Effort? Function()? maxEffort,
    Set<MealSlot>? leftovers,
    Set<String>? excludedTagIds,
  }) => DayRule(
    meals: meals == null ? this.meals : meals(),
    maxMinutes: maxMinutes == null ? this.maxMinutes : maxMinutes(),
    maxPrepMinutes: maxPrepMinutes == null
        ? this.maxPrepMinutes
        : maxPrepMinutes(),
    maxCookMinutes: maxCookMinutes == null
        ? this.maxCookMinutes
        : maxCookMinutes(),
    maxEffort: maxEffort == null ? this.maxEffort : maxEffort(),
    leftovers: leftovers ?? this.leftovers,
    excludedTagIds: excludedTagIds ?? this.excludedTagIds,
  );

  Map<String, Object?> toJson() => {
    if (meals case final m?) 'meals': _slotNames(m),
    'maxMinutes': ?maxMinutes,
    'maxPrepMinutes': ?maxPrepMinutes,
    'maxCookMinutes': ?maxCookMinutes,
    'maxEffort': ?maxEffort?.name,
    if (leftovers.isNotEmpty) 'leftovers': _slotNames(leftovers),
    if (excludedTagIds.isNotEmpty)
      'excludedTagIds': [...excludedTagIds]..sort(),
  };

  /// Reads [toJson]'s output; anything unknown is left out.
  factory DayRule.fromJson(Map<String, Object?> json) => DayRule(
    meals: json.containsKey('meals') ? _slots(json['meals']) : null,
    maxMinutes: _dayMinutes(json['maxMinutes']),
    maxPrepMinutes: _dayMinutes(json['maxPrepMinutes']),
    maxCookMinutes: _dayMinutes(json['maxCookMinutes']),
    maxEffort: _enumByName(Effort.values, json['maxEffort']),
    leftovers: _slots(json['leftovers']),
    excludedTagIds: {..._list(json['excludedTagIds']).whereType<String>()},
  );

  @override
  bool operator ==(Object other) =>
      other is DayRule &&
      _sameSet(other.meals, meals) &&
      other.maxMinutes == maxMinutes &&
      other.maxPrepMinutes == maxPrepMinutes &&
      other.maxCookMinutes == maxCookMinutes &&
      other.maxEffort == maxEffort &&
      _sameSet(other.leftovers, leftovers) &&
      _sameSet(other.excludedTagIds, excludedTagIds);

  @override
  int get hashCode => Object.hash(
    meals == null ? null : Object.hashAllUnordered(meals!),
    maxMinutes,
    maxPrepMinutes,
    maxCookMinutes,
    maxEffort,
    Object.hashAllUnordered(leftovers),
    Object.hashAllUnordered(excludedTagIds),
  );

  static bool _sameSet<T>(Set<T>? a, Set<T>? b) => a == null
      ? b == null
      : b != null && a.length == b.length && a.containsAll(b);
}

/// A day's time limit from JSON: minutes, or [DayRule.anyTime] (0).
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
  /// fits (D-057). For this plan only: never in presets.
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

  /// The time limits on [day]: the day's own, else the plan's.
  TimeLimits limitsOn(Day day) => ruleFor(day).limitsWith(limits);

  /// The hardest effort on [day]: the day's own, else the plan's; null:
  /// any.
  Effort? effortOn(Day day) => ruleFor(day).effortWith(maxEffort);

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
  PlanSettings get forPreset =>
      copyWith(dates: const {}, includedRecipeIds: const {});

  PlanSettings copyWith({
    int? shoppingDay,
    Set<MealSlot>? meals,
    int? people,
    LeftoverRule? leftovers,
    int? Function()? maxMinutes,
    int? Function()? maxPrepMinutes,
    int? Function()? maxCookMinutes,
    Effort? Function()? maxEffort,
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

    final Map<int, DayRule> days;
    if (json.containsKey('days')) {
      days = {
        for (final e in map(json['days']).entries)
          ?weekday(e.key): DayRule.fromJson(map(e.value)),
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
          if (DayRule(
                meals: planned.contains(w) ? null : const {},
                maxMinutes: minutes[w],
                maxEffort: effort[w],
              )
              case final rule when !rule.isPlain)
            w: rule,
      };
    }

    final dates = {
      for (final e in map(json['dates']).entries)
        ?_tryDay(e.key): DayRule.fromJson(map(e.value)),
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
      perDay: switch (json['perDay']) {
        final bool on => on,
        _ => days.isNotEmpty || dates.isNotEmpty,
      },
      days: days,
      dates: dates,
      includedRecipeIds: {
        ...list(json['includedRecipeIds']).whereType<String>(),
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

Day? _tryDay(String iso) {
  try {
    return Day.parse(iso);
  } on FormatException {
    return null;
  } on RangeError {
    return null;
  }
}
