import 'dart:math';

import 'plan_enums.dart';

/// Daily targets a plan aims at (D-109, D-140): calories, protein, fat and
/// carbs, each null when there's no target for it. Close, not exact: they
/// weigh the picks among what the other rules allow, and set portions.
class PlanTargets {
  const PlanTargets({this.kcal, this.protein, this.fat, this.carbs});

  final double? kcal;
  final double? protein;
  final double? fat;
  final double? carbs;

  /// No target at all.
  bool get isEmpty =>
      kcal == null && protein == null && fat == null && carbs == null;

  /// Each target times [f]: a day's goal for some of its meals.
  PlanTargets operator *(double f) => PlanTargets(
    kcal: kcal == null ? null : kcal! * f,
    protein: protein == null ? null : protein! * f,
    fat: fat == null ? null : fat! * f,
    carbs: carbs == null ? null : carbs! * f,
  );

  Map<String, Object?> toJson() => {
    'kcal': ?kcal,
    'protein': ?protein,
    'fat': ?fat,
    'carbs': ?carbs,
  };

  static PlanTargets? fromJson(Object? json) {
    if (json is! Map) return null;
    double? n(Object? v) => v is num && v > 0 ? v.toDouble() : null;
    return PlanTargets(
      kcal: n(json['kcal']),
      protein: n(json['protein']),
      fat: n(json['fat']),
      carbs: n(json['carbs']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlanTargets &&
      other.kcal == kcal &&
      other.protein == protein &&
      other.fat == fat &&
      other.carbs == carbs;

  @override
  int get hashCode => Object.hash(kcal, protein, fat, carbs);

  @override
  String toString() => 'PlanTargets(${toJson()})';
}

/// Calories and grams of protein, fat and carbs: of a serving, a meal or a
/// day. A number not known is 0 here; whoever adds them up keeps count of
/// what wasn't known.
class Nutrients {
  const Nutrients({
    this.kcal = 0,
    this.protein = 0,
    this.fat = 0,
    this.carbs = 0,
  });

  static const zero = Nutrients();

  final double kcal;
  final double protein;
  final double fat;
  final double carbs;

  Nutrients operator +(Nutrients o) => Nutrients(
    kcal: kcal + o.kcal,
    protein: protein + o.protein,
    fat: fat + o.fat,
    carbs: carbs + o.carbs,
  );

  Nutrients operator *(double f) => Nutrients(
    kcal: kcal * f,
    protein: protein * f,
    fat: fat * f,
    carbs: carbs * f,
  );

  @override
  String toString() =>
      'Nutrients(${kcal.round()} kcal, ${protein.round()} p, '
      '${fat.round()} f, ${carbs.round()} c)';
}

/// Each meal's usual share of a day's food, in % (D-109, D-140): the
/// owner can change them in Adjust → Targets ([Aim.shares]).
const defaultShares = {
  MealSlot.breakfast: 25,
  MealSlot.brunch: 35,
  MealSlot.lunch: 30,
  MealSlot.dinner: 35,
  MealSlot.snack: 10,
};

/// The portions a plan may give the owner (D-140): ½ to 2 servings, by
/// halves. 1 first, so a tie keeps the usual serving.
const portionSteps = [1.0, 1.5, 0.5, 2.0];

/// Adjust → Targets (D-140): whether plans aim at targets, which numbers,
/// how a day splits between its meals, and a weekly budget. Kept with the
/// plan settings, so presets and "Last used" keep it.
class Aim {
  const Aim({
    this.on = true,
    this.own,
    this.budgetCents,
    this.shares = const {},
    this.eatenUnplanned = const {},
  });

  /// "Aim at these targets": picks, portions and extra sides steer toward
  /// them. Off: the dishes as set, a serving each.
  final bool on;

  /// "Just for planning": these numbers, never written to Weight and
  /// graphs. Null: the targets from Weight and graphs (D-102).
  final PlanTargets? own;

  /// What a week of plans may cost, in cents; null: no budget. Applies
  /// whether or not [on] is.
  final int? budgetCents;

  /// Each meal's share of the day in %, where the owner changed it
  /// ([defaultShares] otherwise).
  final Map<MealSlot, int> shares;

  /// For a meal not ticked on a day: true, it's eaten anyway (room is left
  /// for it); false, it's skipped. Where the owner chose ([eatenWhenNotPlanned]).
  final Map<MealSlot, bool> eatenUnplanned;

  int shareOf(MealSlot slot) => shares[slot] ?? defaultShares[slot]!;

  /// Whether [slot], when no plan has it on a day, is still eaten:
  /// everything but brunch unless the owner said otherwise.
  bool eatenWhenNotPlanned(MealSlot slot) =>
      eatenUnplanned[slot] ?? slot != MealSlot.brunch;

  /// The part of a day's targets the meals in [planned] should bring:
  /// their shares over the shares of every meal eaten that day (they and
  /// the meals eaten anyway). Meals in [skipped] (removed from this day)
  /// aren't eaten. 1 when nothing is eaten.
  double goalShare(Set<MealSlot> planned, {Set<MealSlot> skipped = const {}}) {
    var all = 0, mine = 0;
    for (final s in MealSlot.values) {
      if (planned.contains(s)) {
        mine += shareOf(s);
        all += shareOf(s);
      } else if (!skipped.contains(s) && eatenWhenNotPlanned(s)) {
        all += shareOf(s);
      }
    }
    return all <= 0 ? 1 : mine / all;
  }

  /// The meals eaten on a day that the plan doesn't have, in order:
  /// "breakfast not planned".
  List<MealSlot> eatenElsewhere(
    Set<MealSlot> planned, {
    Set<MealSlot> skipped = const {},
  }) => [
    for (final s in MealSlot.values)
      if (!planned.contains(s) &&
          !skipped.contains(s) &&
          eatenWhenNotPlanned(s) &&
          shareOf(s) > 0)
        s,
  ];

  Aim copyWith({
    bool? on,
    PlanTargets? Function()? own,
    int? Function()? budgetCents,
    Map<MealSlot, int>? shares,
    Map<MealSlot, bool>? eatenUnplanned,
  }) => Aim(
    on: on ?? this.on,
    own: own == null ? this.own : own(),
    budgetCents: budgetCents == null ? this.budgetCents : budgetCents(),
    shares: shares ?? this.shares,
    eatenUnplanned: eatenUnplanned ?? this.eatenUnplanned,
  );

  /// The same with [slot]'s share at [percent] (its default drops the
  /// override).
  Aim withShare(MealSlot slot, int percent) => copyWith(
    shares: {
      for (final e in shares.entries)
        if (e.key != slot) e.key: e.value,
      if (percent != defaultShares[slot]) slot: percent,
    },
  );

  Aim withEatenWhenNotPlanned(MealSlot slot, bool eaten) => copyWith(
    eatenUnplanned: {
      for (final e in eatenUnplanned.entries)
        if (e.key != slot) e.key: e.value,
      if (eaten != (slot != MealSlot.brunch)) slot: eaten,
    },
  );

  bool get isPlain => this == const Aim();

  Map<String, Object?> toJson() => {
    'on': on,
    'own': ?own?.toJson(),
    'budgetCents': ?budgetCents,
    'shares': {for (final s in MealSlot.values) s.name: ?shares[s]},
    'eatenUnplanned': {
      for (final s in MealSlot.values) s.name: ?eatenUnplanned[s],
    },
  };

  /// Reads [toJson]'s output; anything missing or unknown is the default.
  factory Aim.fromJson(Object? json) {
    if (json is! Map) return const Aim();
    MealSlot? slot(Object? name) =>
        MealSlot.values.where((s) => s.name == name).firstOrNull;
    return Aim(
      on: json['on'] is bool ? json['on']! as bool : true,
      own: PlanTargets.fromJson(json['own']),
      budgetCents: switch (json['budgetCents']) {
        final num c when c > 0 => c.toInt(),
        _ => null,
      },
      shares: {
        if (json['shares'] case final Map m)
          for (final e in m.entries)
            if ((slot(e.key), e.value) case (
              final s?,
              final num p,
            ) when p >= 0 && p <= 100)
              s: p.toInt(),
      },
      eatenUnplanned: {
        if (json['eatenUnplanned'] case final Map m)
          for (final e in m.entries)
            if ((slot(e.key), e.value) case (final s?, final bool b)) s: b,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Aim &&
      other.on == on &&
      other.own == own &&
      other.budgetCents == budgetCents &&
      _sameMap(other.shares, shares) &&
      _sameMap(other.eatenUnplanned, eatenUnplanned);

  @override
  int get hashCode => Object.hash(
    on,
    own,
    budgetCents,
    Object.hashAllUnordered(shares.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(
      eatenUnplanned.entries.map((e) => (e.key, e.value)),
    ),
  );

  @override
  String toString() => 'Aim(${toJson()})';
}

bool _sameMap<K, V>(Map<K, V> a, Map<K, V> b) =>
    a.length == b.length &&
    a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);

/// One meal of a day, for [balancePortions]: what a serving of all its
/// dishes holds, and its portion now. A [fixed] meal keeps it. [people]
/// and [cents] (a serving of all its dishes) say what a bigger portion
/// costs: the whole servings more it takes to cook.
class PortionMeal {
  const PortionMeal(
    this.perServing, {
    this.portion = 1,
    this.fixed = false,
    this.people = 1,
    this.cents = 0,
  });

  final Nutrients perServing;
  final double portion;
  final bool fixed;
  final int people;
  final double cents;

  /// What cooking for portion [p] costs more than for 1 serving.
  double extraCents(double p) =>
      (wholeServings(eaters(people, p)) - wholeServings(eaters(people, 1))) *
      cents;
}

/// How far a day of [total] is from [goal] (D-140): calories count most,
/// protein only when short, fat and carbs only to break ties. A portion
/// scales all four alike, so a heavy weight on one of the others would
/// trade calories for it: with protein 40 % short, 0.25 lets calories go
/// about 10 % over, fat or carbs at 0.1 about 5 % (L-151). 0 is spot on.
double goalDistance(Nutrients total, PlanTargets goal) {
  double term(
    double have,
    double? want,
    double weight, {
    bool onlyShort = false,
  }) {
    if (want == null || want <= 0) return 0;
    if (onlyShort && have >= want) return 0;
    // Nothing at all against a target: as far as a tenth of it.
    final x = log(max(have, want / 10) / want);
    return weight * x * x;
  }

  return term(total.kcal, goal.kcal, 1) +
      term(total.protein, goal.protein, 0.25, onlyShort: true) +
      term(total.fat, goal.fat, 0.1) +
      term(total.carbs, goal.carbs, 0.1);
}

/// What a portion half a serving away from 1 costs in [balancePortions]:
/// about what being 8 % off the calories does, so portions change only
/// when that helps clearly. It grows with the square of the steps (2
/// servings cost 4 times 1½), so two meals of 1½ come before one of 2.
const _stepCost = 0.006;

/// The owner's portion of each of [meals] (D-140), among [portionSteps]
/// (only up to 1 without [growOk]; bigger ones only while what they cost
/// more ([PortionMeal.extraCents]) stays within [spare] cents, when
/// given): the one that brings the day closest to
/// [goal] by [goalDistance], each portion away from 1 costing a little
/// ([_stepCost]). Fixed
/// meals keep theirs. Grams of a target no meal knows (protein 0 in every
/// meal) don't count.
List<double> balancePortions(
  List<PortionMeal> meals,
  PlanTargets goal, {
  bool growOk = true,
  double? spare,
}) {
  final free = [
    for (final (i, m) in meals.indexed)
      if (!m.fixed) i,
  ];
  final result = [for (final m in meals) m.portion];
  if (free.isEmpty) return result;
  final known = meals.fold(Nutrients.zero, (s, m) => s + m.perServing);
  final aim = PlanTargets(
    kcal: known.kcal > 0 ? goal.kcal : null,
    protein: known.protein > 0 ? goal.protein : null,
    fat: known.fat > 0 ? goal.fat : null,
    carbs: known.carbs > 0 ? goal.carbs : null,
  );
  if (aim.isEmpty) return result;
  final steps = [
    for (final p in portionSteps)
      if (growOk || p <= 1) p,
  ];
  var fixedSum = Nutrients.zero;
  for (final m in meals) {
    if (m.fixed) fixedSum += m.perServing * m.portion;
  }

  var best = double.infinity;
  final pick = List.filled(free.length, 0);
  final current = List.filled(free.length, 0);
  void search(int at, Nutrients sum, double away, double extra) {
    // Over budget already (spare below 0): smaller portions still may be.
    if (spare != null && extra > max(0.0, spare) + 1e-9) return;
    if (at == free.length) {
      final d = goalDistance(sum, aim) + away * _stepCost;
      if (d < best - 1e-12) {
        best = d;
        pick.setAll(0, current);
      }
      return;
    }
    final m = meals[free[at]];
    for (final (j, p) in steps.indexed) {
      current[at] = j;
      final half = (p - 1) / 0.5;
      search(
        at + 1,
        sum + m.perServing * p,
        away + half * half,
        extra + max(0.0, m.extraCents(p)),
      );
    }
  }

  search(0, fixedSum, 0, 0);
  for (final (k, i) in free.indexed) {
    result[i] = steps[pick[k]];
  }
  return result;
}

/// The servings to cook for a dish eaten by [people] with the owner's
/// [portion] (D-140): the others eat 1 each. Whole servings, rounded up.
double eaters(int people, double portion) => max(0, people - 1) + portion;

int wholeServings(double servings) => max(1, (servings - 1e-9).ceil());
