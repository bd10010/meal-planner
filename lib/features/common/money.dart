import 'package:intl/intl.dart';

import '../../domain/nutrition/display.dart';

/// Money in the phone's currency format ("\$2.50").
String formatCents(int cents) =>
    NumberFormat.simpleCurrency().format(cents / 100);

/// An estimated amount of money, rounded to 10¢ (D-082): "≈ \$2.10",
/// "<\$0.10" for a little.
String approxMoney(double cents) {
  final c = roundCents(cents);
  if (c == 0 && cents > 0) return '<${formatCents(10)}';
  return '≈ ${formatCents(c)}';
}

/// An estimated total (the shopping list's, D-086): whole dollars from
/// \$10 ("≈ \$34"), to 10¢ below that ("≈ \$4.30").
String approxTotal(double cents) {
  if (roundCents(cents) < 1000) return approxMoney(cents);
  final dollars = (cents / 100).round();
  return '≈ ${NumberFormat.simpleCurrency(decimalDigits: 0).format(dollars)}';
}
