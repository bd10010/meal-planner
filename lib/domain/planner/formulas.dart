import 'dart:convert';

import 'plan_enums.dart';
import 'planner.dart';

/// Meal formulas (D-105, D-415): a meal described by its parts, "1 sandwich
/// and 3 lunch sides", from which a plan makes a different meal each time.

/// One part of a [MealFormula]: [count] different dishes picked from its
/// choices, which are recipes and simple foods by name ([recipeIds]; a
/// simple food by its one-line recipe, D-108), every recipe with a tag
/// ([tagIds]), and [anySide].
class FormulaPart {
  const FormulaPart({
    this.count = 1,
    this.recipeIds = const [],
    this.tagIds = const [],
    this.anySide = false,
  });

  /// The most dishes one part picks.
  static const most = 6;

  final int count;

  /// In the order they were chosen, for showing them.
  final List<String> recipeIds;
  final List<String> tagIds;

  /// Anything a plan may use as a side at the meal: recipes tagged Side,
  /// and simple foods marked for that meal.
  final bool anySide;

  /// Nothing to pick from.
  bool get isEmpty => recipeIds.isEmpty && tagIds.isEmpty && !anySide;

  /// Whether [r] is one of its choices at a [slot] meal. A dish named here,
  /// or by a tag, may be one the planner never picks on its own
  /// ([PlannerRecipe.autoPlan] off): butter toast isn't a dinner, but it can
  /// be a chicken dinner's grain. Never restaurant food (D-180).
  bool takes(PlannerRecipe r, MealSlot slot) =>
      !r.eatenOut &&
      (recipeIds.contains(r.id) ||
          r.tagIds.any(tagIds.contains) ||
          (anySide &&
              r.isSide &&
              r.autoPlan &&
              (!r.isItem || itemFits(r, slot))));

  FormulaPart copyWith({
    int? count,
    List<String>? recipeIds,
    List<String>? tagIds,
    bool? anySide,
  }) => FormulaPart(
    count: count ?? this.count,
    recipeIds: recipeIds ?? this.recipeIds,
    tagIds: tagIds ?? this.tagIds,
    anySide: anySide ?? this.anySide,
  );

  Map<String, Object?> toJson() => {
    'count': count,
    if (recipeIds.isNotEmpty) 'recipeIds': recipeIds,
    if (tagIds.isNotEmpty) 'tagIds': tagIds,
    if (anySide) 'anySide': true,
  };

  /// Reads [toJson]'s output; null when it isn't one.
  static FormulaPart? fromJson(Object? json) {
    if (json is! Map) return null;
    List<String> ids(Object? v) => [
      if (v is List) ...{...v.whereType<String>()},
    ];
    return FormulaPart(
      count: switch (json['count']) {
        final num n => n.toInt().clamp(1, most),
        _ => 1,
      },
      recipeIds: ids(json['recipeIds']),
      tagIds: ids(json['tagIds']),
      anySide: json['anySide'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FormulaPart &&
      other.count == count &&
      other.anySide == anySide &&
      _same(other.recipeIds, recipeIds) &&
      _same(other.tagIds, tagIds);

  @override
  int get hashCode => Object.hash(
    count,
    anySide,
    Object.hashAll(recipeIds),
    Object.hashAll(tagIds),
  );

  @override
  String toString() => 'FormulaPart(${toJson()})';
}

/// A meal made of parts. The first part is its main dish; the others go
/// with it. No dish is in a meal twice.
class MealFormula {
  const MealFormula({
    required this.id,
    required this.name,
    this.meals = const {},
    this.parts = const [],
  });

  /// Empty for one not saved yet.
  final String id;

  /// "Sandwich lunch".
  final String name;

  /// The meals a plan may use it for; none: never planned.
  final Set<MealSlot> meals;
  final List<FormulaPart> parts;

  /// Whether a plan may use it at a [slot] meal. A brunch takes what's for
  /// Brunch, Breakfast or Lunch, as simple foods do ([itemFits]).
  bool isFor(MealSlot slot) =>
      parts.isNotEmpty &&
      (meals.contains(slot) ||
          (slot == MealSlot.brunch &&
              (meals.contains(MealSlot.breakfast) ||
                  meals.contains(MealSlot.lunch))));

  MealFormula copyWith({
    String? id,
    String? name,
    Set<MealSlot>? meals,
    List<FormulaPart>? parts,
  }) => MealFormula(
    id: id ?? this.id,
    name: name ?? this.name,
    meals: meals ?? this.meals,
    parts: parts ?? this.parts,
  );

  @override
  bool operator ==(Object other) =>
      other is MealFormula &&
      other.id == id &&
      other.name == name &&
      other.meals.length == meals.length &&
      other.meals.containsAll(meals) &&
      _same(other.parts, parts);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    Object.hashAllUnordered(meals),
    Object.hashAll(parts),
  );

  @override
  String toString() => 'MealFormula($id, $name, $meals, $parts)';
}

/// Parts as saved, and back ([MealFormula.parts]). Unreadable text is no
/// parts, so one bad row never stops a plan.
String partsToText(List<FormulaPart> parts) =>
    jsonEncode([for (final p in parts) p.toJson()]);

List<FormulaPart> partsFromText(String text) {
  try {
    final json = jsonDecode(text);
    return [
      if (json is List)
        for (final p in json) ?FormulaPart.fromJson(p),
    ];
  } on FormatException {
    return const [];
  }
}

/// A formula's name when the owner gives none: its first two parts,
/// "Sandwich and Any side".
String formulaNameFrom(List<String> partNames) => switch (partNames) {
  [] => 'Meal formula',
  [final one] => one,
  [final a, final b, ...] => '$a and ${b[0].toLowerCase()}${b.substring(1)}',
};

bool _same<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
