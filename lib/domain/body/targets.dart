/// Daily calorie, protein, fat and carb targets (3c, D-102, D-103): worked
/// out from the owner's height, age, sex, activity and goal with the
/// Mifflin–St Jeor formula, or typed in. Always estimates.
library;

import 'dart:math';

enum Sex {
  male('Male'),
  female('Female');

  const Sex(this.label);
  final String label;
}

enum Activity {
  sitting('Mostly sitting', 1.2),
  light('On your feet some', 1.375),
  moderate('Exercise 3–5 days a week', 1.55),
  active('Very active', 1.725);

  const Activity(this.label, this.factor);
  final String label;

  /// What the resting calories are multiplied by.
  final double factor;
}

enum Goal {
  lose('Lose', -500),
  keep('Keep', 0),
  gain('Gain', 300);

  const Goal(this.label, this.kcal);
  final String label;

  /// Calories a day added to what keeps the weight steady.
  final int kcal;
}

T _byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

/// What the targets are worked out from, or the owner's own numbers.
class BodyProfile {
  const BodyProfile({
    this.heightCm,
    this.birthYear,
    this.sex,
    this.activity = Activity.light,
    this.goal = Goal.keep,
    this.ownKcal,
    this.ownProtein,
    this.ownFat,
    this.ownCarbs,
  });

  final double? heightCm;
  final int? birthYear;
  final Sex? sex;
  final Activity activity;
  final Goal goal;

  /// Typed in: these win over the worked-out ones.
  final int? ownKcal;
  final int? ownProtein;
  final int? ownFat;
  final int? ownCarbs;

  bool get hasOwn =>
      ownKcal != null ||
      ownProtein != null ||
      ownFat != null ||
      ownCarbs != null;

  BodyProfile copyWith({
    double? Function()? heightCm,
    int? Function()? birthYear,
    Sex? Function()? sex,
    Activity? activity,
    Goal? goal,
    int? Function()? ownKcal,
    int? Function()? ownProtein,
    int? Function()? ownFat,
    int? Function()? ownCarbs,
  }) => BodyProfile(
    heightCm: heightCm == null ? this.heightCm : heightCm(),
    birthYear: birthYear == null ? this.birthYear : birthYear(),
    sex: sex == null ? this.sex : sex(),
    activity: activity ?? this.activity,
    goal: goal ?? this.goal,
    ownKcal: ownKcal == null ? this.ownKcal : ownKcal(),
    ownProtein: ownProtein == null ? this.ownProtein : ownProtein(),
    ownFat: ownFat == null ? this.ownFat : ownFat(),
    ownCarbs: ownCarbs == null ? this.ownCarbs : ownCarbs(),
  );

  /// The same, with none of the owner's own numbers.
  BodyProfile get withoutOwn => copyWith(
    ownKcal: () => null,
    ownProtein: () => null,
    ownFat: () => null,
    ownCarbs: () => null,
  );

  Map<String, Object?> toJson() => {
    'heightCm': ?heightCm,
    'birthYear': ?birthYear,
    'sex': ?sex?.name,
    'activity': activity.name,
    'goal': goal.name,
    'ownKcal': ?ownKcal,
    'ownProtein': ?ownProtein,
    'ownFat': ?ownFat,
    'ownCarbs': ?ownCarbs,
  };

  factory BodyProfile.fromJson(Map<String, Object?> json) => BodyProfile(
    heightCm: (json['heightCm'] as num?)?.toDouble(),
    birthYear: (json['birthYear'] as num?)?.toInt(),
    sex: json['sex'] == null
        ? null
        : _byName(Sex.values, json['sex'], Sex.male),
    activity: _byName(Activity.values, json['activity'], Activity.light),
    goal: _byName(Goal.values, json['goal'], Goal.keep),
    ownKcal: (json['ownKcal'] as num?)?.toInt(),
    ownProtein: (json['ownProtein'] as num?)?.toInt(),
    ownFat: (json['ownFat'] as num?)?.toInt(),
    ownCarbs: (json['ownCarbs'] as num?)?.toInt(),
  );

  @override
  bool operator ==(Object other) =>
      other is BodyProfile &&
      other.heightCm == heightCm &&
      other.birthYear == birthYear &&
      other.sex == sex &&
      other.activity == activity &&
      other.goal == goal &&
      other.ownKcal == ownKcal &&
      other.ownProtein == ownProtein &&
      other.ownFat == ownFat &&
      other.ownCarbs == ownCarbs;

  @override
  int get hashCode => Object.hash(
    heightCm,
    birthYear,
    sex,
    activity,
    goal,
    ownKcal,
    ownProtein,
    ownFat,
    ownCarbs,
  );
}

/// A day's targets. [worked]: from the formula, not typed.
class Targets {
  const Targets({
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
    required this.worked,
  });

  /// Calories, and protein, fat and carbs in grams.
  final int? kcal;
  final int? protein;
  final int? fat;
  final int? carbs;
  final bool worked;

  @override
  bool operator ==(Object other) =>
      other is Targets &&
      other.kcal == kcal &&
      other.protein == protein &&
      other.fat == fat &&
      other.carbs == carbs &&
      other.worked == worked;

  @override
  int get hashCode => Object.hash(kcal, protein, fat, carbs, worked);

  @override
  String toString() =>
      'Targets($kcal kcal, $protein g protein, $fat g fat, $carbs g carbs, '
      'worked: $worked)';
}

/// Resting calories a day (Mifflin–St Jeor).
double restingKcal({
  required double kg,
  required double cm,
  required int age,
  required Sex sex,
}) => 10 * kg + 6.25 * cm - 5 * age + (sex == Sex.male ? 5 : -161);

/// The fewest calories a day the app suggests.
int floorKcal(Sex sex) => sex == Sex.male ? 1500 : 1200;

/// The share of the calories the worked-out fat target gives fat (D-103).
const fatShare = 0.30;

int _to5(double g) => (g / 5).round() * 5;

/// The targets from [p], at [kg] (the trend) in [year]. The owner's own
/// numbers win (only those typed: a blank one has no target). Null when
/// there's nothing to go on: no numbers of their own, and the profile or
/// the weight missing.
///
/// Worked out: protein by weight; fat [fatShare] of the calories (9 kcal a
/// gram); carbs what's left (4 kcal a gram, as protein).
Targets? targetsFor(BodyProfile? p, {double? kg, required int year}) {
  if (p == null) return null;
  if (p.hasOwn) {
    return Targets(
      kcal: p.ownKcal,
      protein: p.ownProtein,
      fat: p.ownFat,
      carbs: p.ownCarbs,
      worked: false,
    );
  }
  final (cm, born, sex) = (p.heightCm, p.birthYear, p.sex);
  if (kg == null || cm == null || born == null || sex == null) return null;
  final keep =
      restingKcal(kg: kg, cm: cm, age: year - born, sex: sex) *
      p.activity.factor;
  final kcal = max(floorKcal(sex).toDouble(), keep + p.goal.kcal);
  final perKg = p.goal == Goal.keep ? 1.2 : 1.6;
  final total = (kcal / 50).round() * 50;
  final protein = _to5(kg * perKg);
  final fat = _to5(total * fatShare / 9);
  return Targets(
    kcal: total,
    protein: protein,
    fat: fat,
    carbs: max(0, _to5((total - 4 * protein - 9 * fat) / 4)),
    worked: true,
  );
}

/// Feet and inches to centimetres.
double cmOf(int feet, double inches) => (feet * 12 + inches) * 2.54;

/// Centimetres to whole feet and inches: 175.3 → (5, 9).
(int, int) feetInchesOf(double cm) {
  final inches = (cm / 2.54).round();
  return (inches ~/ 12, inches % 12);
}
