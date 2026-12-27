import '../recipes/recipe_enums.dart';
import 'estimate.dart';
import 'serving_nutrition.dart';

/// The numbers a recipe shows per serving (D-080, D-085): its own, from
/// its site or typed in, where it has them; the estimate for the rest.
class ShownNutrition {
  ShownNutrition({
    required this.own,
    NutritionSource? source,
    required this.estimate,
  }) : source = own.isEmpty ? null : source ?? NutritionSource.manual;

  /// The recipe's own numbers (any may be missing).
  final ServingNutrition own;

  /// Where [own] came from; null when the recipe has none, so every number
  /// is the estimate.
  final NutritionSource? source;
  final RecipeEstimate estimate;

  double? _pick(double? mine, double estimated) =>
      mine ?? (estimate.isEmpty ? null : estimated);

  double? get kcal => _pick(own.kcal, estimate.kcal);
  double? get protein => _pick(own.protein, estimate.protein);
  double? get fat => _pick(own.fat, estimate.fat);
  double? get carbs => _pick(own.carbs, estimate.carbs);

  /// Nothing to show: no numbers of its own, and nothing the estimate
  /// could count.
  bool get isEmpty =>
      kcal == null && protein == null && fat == null && carbs == null;

  /// With numbers of its own: the ones the estimate fills in, in order
  /// ("fat", "carbs"). Empty when the recipe has none of its own.
  List<String> get estimatedNames => [
    if (source != null && !estimate.isEmpty) ...[
      if (own.kcal == null) 'calories',
      if (own.protein == null) 'protein',
      if (own.fat == null) 'fat',
      if (own.carbs == null) 'carbs',
    ],
  ];
}

/// "fat", "fat and carbs", "protein, fat and carbs".
String andList(List<String> words) => switch (words.length) {
  0 => '',
  1 => words.single,
  _ => '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}',
};
