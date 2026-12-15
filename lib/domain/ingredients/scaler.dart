/// Rescaling ingredient amounts to a different number of servings, and
/// writing amounts the way a cook reads them ("1½ cups", "2–3 cloves").
library;

import 'units.dart';

/// How much to multiply amounts by to go from [base] servings to [target].
double scaleFactor(int base, int target) => base <= 0 ? 1 : target / base;

const _fractionGlyphs = <(double, String)>[
  (1 / 8, '⅛'),
  (1 / 4, '¼'),
  (1 / 3, '⅓'),
  (3 / 8, '⅜'),
  (1 / 2, '½'),
  (5 / 8, '⅝'),
  (2 / 3, '⅔'),
  (3 / 4, '¾'),
  (7 / 8, '⅞'),
];

/// Writes a quantity: metric amounts as rounded decimals ("337.5" →
/// "338"), everything else with kitchen fractions ("1.5" → "1½",
/// "0.33" → "⅓"). Amounts that don't fit a fraction fall back to decimals.
String formatQuantity(double q, {bool metric = false}) {
  if (q <= 0) return '0';
  if (metric) {
    if (q >= 100) return q.round().toString();
    if (q >= 10) return _trim(q.toStringAsFixed(1));
    return _trim(q.toStringAsFixed(2));
  }
  final whole = q.floor();
  final frac = q - whole;
  if (frac < 0.04) return '$whole';
  if (frac > 0.96) return '${whole + 1}';
  for (final (value, glyph) in _fractionGlyphs) {
    if ((frac - value).abs() <= 0.03) {
      return whole == 0 ? glyph : '$whole$glyph';
    }
  }
  return _trim(q.toStringAsFixed(2));
}

String _trim(String fixed) =>
    fixed.contains('.') ? fixed.replaceFirst(RegExp(r'\.?0+$'), '') : fixed;

/// The amount part of an ingredient line, scaled by [factor]: "1½ cups",
/// "2–3 cloves", "3". Empty when there's no quantity.
String formatAmount({
  required double? quantity,
  double? quantityMax,
  String? unitKey,
  double factor = 1,
}) {
  if (quantity == null) return '';
  final unit = unitByKey(unitKey);
  final metric = unit?.metric ?? false;
  final low = quantity * factor;
  final high = quantityMax == null ? null : quantityMax * factor;
  final number = high == null
      ? formatQuantity(low, metric: metric)
      : '${formatQuantity(low, metric: metric)}–'
            '${formatQuantity(high, metric: metric)}';
  if (unit == null) return number;
  return '$number ${unit.label(high ?? low)}';
}

/// A whole ingredient line for display: "1½ cups flour", or just "salt".
String formatIngredient({
  required String name,
  double? quantity,
  double? quantityMax,
  String? unitKey,
  double factor = 1,
}) {
  final amount = formatAmount(
    quantity: quantity,
    quantityMax: quantityMax,
    unitKey: unitKey,
    factor: factor,
  );
  return amount.isEmpty ? name : '$amount $name';
}
