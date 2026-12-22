/// Food typed into the log ("1 apple", "2 slices bread", "1 cup milk"),
/// weighed with 1h's food table (D-090).
library;

import '../ingredients/ingredient_line_parser.dart';
import '../nutrition/grams.dart';
import 'day_log.dart';

/// What a typed line comes to: the food it matched and the numbers of the
/// whole amount typed, as the app estimates them.
class TypedFood {
  const TypedFood({required this.foodId, required this.numbers});

  /// The food table's id ("apple").
  final String foodId;
  final FoodNumbers numbers;
}

/// [text] (with words like "an" or "a dozen" already made numbers) weighed
/// with the food table: no amount means one ("apple" → 1 apple). Null when
/// no food matches, or nothing says how many grams it is.
TypedFood? readTypedFood(String text) {
  final parsed = parseIngredientLine(text);
  if (parsed is! IngredientLine) return null;
  final q = parsed.quantityMax == null
      ? parsed.quantity ?? 1
      : ((parsed.quantity ?? 0) + parsed.quantityMax!) / 2;
  if (q <= 0) return null;
  final m = measure(
    name: parsed.name,
    quantity: q,
    unit: parsed.unit,
    note: parsed.note,
  );
  if (m == null) return null;
  // An own food with no calories typed in has no numbers to log (D-241).
  final known = m.food.hasNumbers;
  return TypedFood(
    foodId: m.food.id,
    numbers: FoodNumbers(
      kcal: known ? m.kcal : null,
      protein: known ? m.protein : null,
      fat: known ? m.fat : null,
      carbs: known ? m.carbs : null,
      cents: m.cents,
    ),
  );
}
