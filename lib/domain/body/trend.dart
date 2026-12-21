/// Weight's trend (3c, D-063, D-102). Weight goes up and down by a kilo or
/// two from day to day with water and salt, so what's shown is a smoothed
/// trend, and the change a week from a straight line through the last
/// weeks, never one day against the day before.
library;

import 'dart:math';

import '../planner/day.dart';
import 'weight.dart';

/// A weigh-in with the trend as it stood that day.
class TrendPoint {
  const TrendPoint(this.day, this.grams, this.trend);

  final Day day;

  /// That day's weight.
  final int grams;

  /// The smoothed weight, in grams.
  final double trend;

  @override
  String toString() => 'TrendPoint($day, $grams, ${trend.round()})';
}

/// How far each day pulls the trend towards the weight (10%).
const trendPull = 0.1;

/// The trend at each of [weighIns] (any order; one a day): each pulls the
/// trend `1 − 0.9^days` of the way towards it, days since the one before,
/// so a gap of a week counts as much as a week of weigh-ins.
List<TrendPoint> weightTrend(Iterable<WeighIn> weighIns) {
  final sorted = [...weighIns]..sort((a, b) => a.day.compareTo(b.day));
  final out = <TrendPoint>[];
  for (final w in sorted) {
    if (out.isEmpty) {
      out.add(TrendPoint(w.day, w.grams, w.grams.toDouble()));
      continue;
    }
    final last = out.last;
    final days = max(1, w.day.difference(last.day));
    final pull = 1 - pow(1 - trendPull, days);
    out.add(
      TrendPoint(w.day, w.grams, last.trend + pull * (w.grams - last.trend)),
    );
  }
  return out;
}

/// The change a week, and over how many weeks it was measured.
class WeeklyChange {
  const WeeklyChange(this.gramsPerWeek, this.weeks);

  final double gramsPerWeek;
  final int weeks;
}

/// How many days back the change a week looks.
const changeDays = 28;

/// The change a week over the last [changeDays] days up to [today]: the
/// slope of a least-squares line through those weigh-ins. Null with fewer
/// than 3 of them, or less than a week between the first and the last.
WeeklyChange? weeklyChange(Iterable<WeighIn> weighIns, Day today) {
  final from = today.add(-(changeDays - 1));
  final recent = [
    for (final w in weighIns)
      if (!w.day.isBefore(from) && !w.day.isAfter(today)) w,
  ];
  if (recent.length < 3) return null;
  final xs = [for (final w in recent) w.day.difference(from).toDouble()];
  final span = xs.reduce(max) - xs.reduce(min);
  if (span < 7) return null;
  final n = recent.length;
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = recent.fold<double>(0, (s, w) => s + w.grams) / n;
  var sxy = 0.0;
  var sxx = 0.0;
  for (var i = 0; i < n; i++) {
    sxy += (xs[i] - mx) * (recent[i].grams - my);
    sxx += (xs[i] - mx) * (xs[i] - mx);
  }
  return WeeklyChange(sxy / sxx * 7, max(1, min(4, (span / 7).round())));
}

/// Under this much a week (0.1 lb) counts as steady.
const steadyGramsPerWeek = 45;

/// "−0.4 lb a week over the last 4 weeks", "Steady over the last 2 weeks".
String weeklyChangeText(WeeklyChange c, WeightUnit unit) {
  final weeks = c.weeks == 1 ? 'the last week' : 'the last ${c.weeks} weeks';
  if (c.gramsPerWeek.abs() < steadyGramsPerWeek) return 'Steady over $weeks';
  final n = (c.gramsPerWeek.abs() / unit.grams).toStringAsFixed(1);
  final sign = c.gramsPerWeek < 0 ? '−' : '+';
  return '$sign$n ${unit.label} a week over $weeks';
}
