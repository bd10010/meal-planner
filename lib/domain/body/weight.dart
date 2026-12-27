/// Weight (3c, D-102): units, what's typed, and when the daily weigh-in
/// reminder comes. Stored as whole grams (D-020's permanent units), so the
/// owner's unit only changes how it's shown.
library;

import '../planner/day.dart';

/// The unit the owner reads their scale in.
enum WeightUnit {
  lb('lb', 453.59237),
  kg('kg', 1000);

  const WeightUnit(this.label, this.grams);

  final String label;

  /// Grams in one of this unit.
  final double grams;

  static WeightUnit byName(String? name) =>
      values.firstWhere((u) => u.name == name, orElse: () => lb);
}

/// Where a weigh-in was typed.
enum WeightSource { app, notification }

/// One day's weight.
class WeighIn {
  const WeighIn(this.day, this.grams);

  final Day day;
  final int grams;

  double get kg => grams / 1000;

  @override
  bool operator ==(Object other) =>
      other is WeighIn && other.day == day && other.grams == grams;

  @override
  int get hashCode => Object.hash(day, grams);

  @override
  String toString() => 'WeighIn($day, $grams g)';
}

/// The lightest and heaviest weights that are saved: anything else is a
/// typo.
const minWeightGrams = 25000;
const maxWeightGrams = 350000;

final _typed = RegExp(
  r'^\s*(\d{1,3}(?:[.,]\d{1,2})?)\s*'
  r'(lbs?|pounds?|#|kgs?|kilos?|kilograms?)?\.?\s*$',
  caseSensitive: false,
);

/// What was typed, as grams: "172.4", "172,4", "172.4 lb", "78 kg". A unit
/// typed wins over [unit]. Null when it isn't a weight.
int? parseWeight(String text, WeightUnit unit) {
  final m = _typed.firstMatch(text);
  if (m == null) return null;
  final n = double.parse(m.group(1)!.replaceAll(',', '.'));
  final typed = m.group(2)?.toLowerCase();
  final u = typed == null
      ? unit
      : typed.startsWith('k')
      ? WeightUnit.kg
      : WeightUnit.lb;
  final grams = (n * u.grams).round();
  if (grams < minWeightGrams || grams > maxWeightGrams) return null;
  return grams;
}

/// "172.4" in [unit], to one decimal.
String weightNumber(int grams, WeightUnit unit) =>
    (grams / unit.grams).toStringAsFixed(1);

/// "172.4 lb".
String weightText(int grams, WeightUnit unit) =>
    '${weightNumber(grams, unit)} ${unit.label}';

/// The weigh-in reminder's usual time: 7:30 am (the owner's answer).
const defaultWeighInMinutes = 7 * 60 + 30;

/// How many days ahead weigh-in reminders are scheduled.
const weighInDays = 14;

/// When the weigh-in reminder comes, from [now] for [days] days, at
/// [minutes] after midnight each day: none today once it has passed, or if
/// today already has a weigh-in.
List<DateTime> weighInTimes({
  required int minutes,
  required DateTime now,
  required bool weighedToday,
  int days = weighInDays,
}) {
  final today = Day.of(now);
  return [
    for (var i = 0; i < days; i++)
      if (_at(today.add(i), minutes) case final at
          when at.isAfter(now) && !(i == 0 && weighedToday))
        at,
  ];
}

DateTime _at(Day d, int minutes) =>
    DateTime(d.year, d.month, d.day, minutes ~/ 60, minutes % 60);

/// A day's weigh-in reminder's notification id: its own range, apart from
/// the timers (0x01…), the timers' ring (0x02000000) and meal reminders
/// (0x40000000 up).
int weighInNotificationId(Day d) =>
    weighInIdBase + d.difference(Day(2020, 1, 1));

const weighInIdBase = 0x03000000;
