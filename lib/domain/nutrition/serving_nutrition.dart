/// One serving's calories and grams of protein, fat and carbs, as a recipe
/// keeps them (from its site, or typed in: D-083, D-085). Any of them may
/// be unknown; the estimate fills those in when shown.
class ServingNutrition {
  const ServingNutrition({this.kcal, this.protein, this.fat, this.carbs});

  final double? kcal;
  final double? protein;
  final double? fat;
  final double? carbs;

  bool get isEmpty =>
      kcal == null && protein == null && fat == null && carbs == null;

  @override
  bool operator ==(Object other) =>
      other is ServingNutrition &&
      other.kcal == kcal &&
      other.protein == protein &&
      other.fat == fat &&
      other.carbs == carbs;

  @override
  int get hashCode => Object.hash(kcal, protein, fat, carbs);

  @override
  String toString() =>
      'ServingNutrition(kcal: $kcal, protein: $protein, fat: $fat, '
      'carbs: $carbs)';
}
