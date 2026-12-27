/// The graphs' time spans and their points (3c, D-102, D-103): one switch
/// for every chart on the Weight page; calories and macros as a line of a
/// point a day, or for 3 months and a year a point a week (that week's
/// average), with a gap where nothing was logged.
library;

import '../planner/day.dart';

/// How far back every chart on the Weight page looks.
enum GraphRange {
  week('Week', 7, weekly: false),
  month('Month', 30, weekly: false),
  threeMonths('3 mo', 91, weekly: true),
  year('Year', 365, weekly: true);

  const GraphRange(this.label, this.days, {required this.weekly});
  final String label;

  /// Days shown, today included.
  final int days;

  /// A point a week (the week's average) instead of a point a day.
  final bool weekly;

  /// The first day shown when it's [today].
  Day from(Day today) => today.add(-(days - 1));
}

/// The Sunday on or before [d]: weeks run Sunday to Saturday, as the
/// calendar's (D-090).
Day weekStart(Day d) => d.add(-(d.weekday % 7));

/// One point of a line: a day's number, or a week's average.
class SeriesPoint {
  const SeriesPoint({
    required this.day,
    required this.first,
    required this.last,
    required this.value,
    required this.count,
    this.gapBefore = false,
  });

  /// Where it sits on the chart: the day, or the middle of the week's days
  /// on the chart.
  final Day day;

  /// The days it stands for (the same day for a point a day; the week's
  /// days on the chart for a point a week).
  final Day first;
  final Day last;

  /// The day's number, or the average of the week's days that have one.
  final double value;

  /// How many days have a number.
  final int count;

  /// The line breaks before this point: the day (or week) before it has
  /// nothing.
  final bool gapBefore;

  @override
  bool operator ==(Object other) =>
      other is SeriesPoint &&
      other.day == day &&
      other.first == first &&
      other.last == last &&
      other.value == value &&
      other.count == count &&
      other.gapBefore == gapBefore;

  @override
  int get hashCode => Object.hash(day, first, last, value, count, gapBefore);

  @override
  String toString() =>
      'SeriesPoint($day, $first..$last, $value, n=$count'
      '${gapBefore ? ', gap' : ''})';
}

/// The points for [values] (a number for each day that has one) from [from]
/// to [to], oldest first. Days outside are left out.
List<SeriesPoint> seriesPoints(
  Map<Day, double> values, {
  required Day from,
  required Day to,
  required bool weekly,
}) {
  final days =
      values.keys.where((d) => !d.isBefore(from) && !d.isAfter(to)).toList()
        ..sort();
  final points = <SeriesPoint>[];
  if (!weekly) {
    Day? before;
    for (final d in days) {
      points.add(
        SeriesPoint(
          day: d,
          first: d,
          last: d,
          value: values[d]!,
          count: 1,
          gapBefore: before != null && d.difference(before) > 1,
        ),
      );
      before = d;
    }
    return points;
  }
  // A point a week: the average of its days on the chart that have one.
  final weeks = <Day, List<Day>>{};
  for (final d in days) {
    (weeks[weekStart(d)] ??= []).add(d);
  }
  Day? before;
  for (final MapEntry(key: week, value: inWeek) in weeks.entries) {
    final first = week.isBefore(from) ? from : week;
    final end = week.add(6);
    final last = end.isAfter(to) ? to : end;
    final sum = inWeek.fold(0.0, (s, d) => s + values[d]!);
    points.add(
      SeriesPoint(
        day: first.add(last.difference(first) ~/ 2),
        first: first,
        last: last,
        value: sum / inWeek.length,
        count: inWeek.length,
        gapBefore: before != null && week.difference(before) > 7,
      ),
    );
    before = week;
  }
  return points;
}

/// The average a day over the days from [from] to [to] that have a
/// number; null when none has.
double? averageOver(
  Map<Day, double> values, {
  required Day from,
  required Day to,
}) {
  var sum = 0.0;
  var n = 0;
  for (final MapEntry(key: d, value: v) in values.entries) {
    if (d.isBefore(from) || d.isAfter(to)) continue;
    sum += v;
    n++;
  }
  return n == 0 ? null : sum / n;
}
