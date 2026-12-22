/// A recipe's nutrition and cost per serving, worked out from its
/// ingredient lines (D-080, D-082). Never stored: worked out when shown,
/// so it follows changes to the ingredients and the food table (D-083).
library;

import '../recipes/recipe_draft.dart';
import 'grams.dart';

/// One ingredient line of an estimate: what it was measured as, or null
/// when it wasn't counted (no food matches, or no grams fit).
class LineEstimate {
  const LineEstimate(this.line, this.measured);
  final IngredientDraft line;
  final Measured? measured;

  bool get counted => measured != null;
}

class RecipeEstimate {
  RecipeEstimate(this.lines, int servings)
    : servings = servings < 1 ? 1 : servings;

  /// The lines with an amount that aren't optional, counted or not. A line
  /// with no amount ("salt to taste") counts as nothing and isn't here.
  final List<LineEstimate> lines;
  final int servings;

  Iterable<Measured> get _measured => lines.map((l) => l.measured).nonNulls;

  double _perServing(double Function(Measured m) of) =>
      _measured.fold(0.0, (sum, m) => sum + of(m)) / servings;

  /// Per serving.
  late final double kcal = _perServing((m) => m.kcal);
  late final double protein = _perServing((m) => m.protein);
  late final double fat = _perServing((m) => m.fat);
  late final double carbs = _perServing((m) => m.carbs);

  /// Per serving: only the share of each ingredient used (D-080).
  late final double cents = _perServing((m) => m.cents);

  /// True when nothing could be counted: show no numbers.
  bool get isEmpty => _measured.isEmpty;

  /// The names of the lines that weren't counted, once each, in order:
  /// "Not counted: fenugreek".
  late final List<String> notCounted = [
    ...{
      for (final l in lines)
        if (!l.counted) l.line.name,
    },
  ];

  /// True when some of the cost comes from a guessed price rather than a
  /// government price survey (D-081).
  late final bool priceIsEstimate = _measured.any(
    (m) => m.food.priceIsEstimate && m.cents > 0,
  );
}

/// The estimate for a recipe of [servings] with these ingredient [lines]
/// (a variant's own when it has them). Optional lines are left out; a line
/// with no amount counts as nothing; a range counts as its middle.
RecipeEstimate estimateRecipe(List<IngredientDraft> lines, int servings) =>
    RecipeEstimate([
      for (final l in lines)
        if (!l.optional && (l.quantity ?? 0) > 0)
          LineEstimate(
            l,
            measure(
              name: l.name,
              quantity: l.quantityMax == null
                  ? l.quantity!
                  : (l.quantity! + l.quantityMax!) / 2,
              unit: l.unit,
              note: l.note,
            ),
          ),
    ], servings);
