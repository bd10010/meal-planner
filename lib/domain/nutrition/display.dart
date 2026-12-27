/// How the estimates are shown (D-082): always rounded, never more precise
/// than the data: kcal to 10, grams to 1, cents to 10.
library;

int roundKcal(double kcal) => (kcal / 10).round() * 10;

int roundGrams(double grams) => grams.round();

int roundCents(double cents) => (cents / 10).round() * 10;

/// "520"; "<10" for a little that would round to nothing.
String kcalNumber(double kcal) {
  final k = roundKcal(kcal);
  return k == 0 && kcal > 0 ? '<10' : '$k';
}

/// "520 kcal", "<10 kcal".
String kcalText(double kcal) => '${kcalNumber(kcal)} kcal';

/// "32 g"; "<1 g" for a little.
String gramsText(double grams) {
  final g = roundGrams(grams);
  return g == 0 && grams > 0 ? '<1 g' : '$g g';
}
