/// Shopping periods (D-040): spans of days the owner makes, each shopped
/// for on its first day. A meal belongs to the period its day is in.
/// Periods never overlap; days between them have no meals.
library;

import 'day.dart';

/// The longest a period may be, in days (D-040).
const maxPeriodDays = 28;

/// A shopping period: [start] to [end], both included. The shopping is
/// done on [start], for every meal through [end].
class ShoppingPeriod {
  ShoppingPeriod(this.id, this.start, this.end) : assert(!end.isBefore(start));

  final String id;
  final Day start;
  final Day end;

  /// The day the shopping for the period is done: its first.
  Day get shoppingDay => start;

  /// Its days as a [PlanPeriod], for what plans and lists work on.
  PlanPeriod get range => PlanPeriod(start, end);

  int get length => end.difference(start) + 1;

  List<Day> get days => range.days;

  bool contains(Day d) => !d.isBefore(start) && !d.isAfter(end);

  @override
  bool operator ==(Object other) =>
      other is ShoppingPeriod &&
      other.id == id &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(id, start, end);

  @override
  String toString() => 'ShoppingPeriod($id, $start..$end)';
}

/// Whether [a]…[b] and [c]…[d] share a day.
bool _overlap(Day a, Day b, Day c, Day d) => !c.isAfter(b) && !a.isAfter(d);

/// The first of [periods] (by start) that shares a day with [start]…[end],
/// leaving out the period [exceptId]; null if none.
ShoppingPeriod? overlapping(
  Iterable<ShoppingPeriod> periods,
  Day start,
  Day end, {
  String? exceptId,
}) {
  for (final p in _sorted(periods)) {
    if (p.id != exceptId && _overlap(p.start, p.end, start, end)) return p;
  }
  return null;
}

List<ShoppingPeriod> _sorted(Iterable<ShoppingPeriod> periods) =>
    periods.toList()..sort((a, b) => a.start.compareTo(b.start));

/// The dates a new period starts with (D-040): from the day after the last
/// period ends, or from [today] if that's past or there are no periods;
/// a week long.
PlanPeriod defaultNewPeriod(Iterable<ShoppingPeriod> periods, Day today) {
  var start = today;
  for (final p in periods) {
    if (!p.end.isBefore(start)) start = p.end.add(1);
  }
  return PlanPeriod(start, start.add(6));
}

/// The period with [today] in it ([current]) and the first to start after
/// today ([next]). Either may be null.
({ShoppingPeriod? current, ShoppingPeriod? next}) periodsAround(
  Iterable<ShoppingPeriod> periods,
  Day today,
) {
  ShoppingPeriod? current, next;
  for (final p in _sorted(periods)) {
    if (p.contains(today)) current = p;
    if (next == null && p.start.isAfter(today)) next = p;
  }
  return (current: current, next: next);
}

/// The period the Plan tab opens on: the one with [today] in it, else the
/// next one, else the last one before today. Null when there are none.
ShoppingPeriod? periodShown(Iterable<ShoppingPeriod> periods, Day today) {
  final (:current, :next) = periodsAround(periods, today);
  if (current != null || next != null) return current ?? next;
  final past = _sorted(periods);
  return past.isEmpty ? null : past.last;
}

/// The parts of [range] that none of [periods] covers, each as one span.
/// Saving a plan gives these days periods of their own, so every planned
/// meal is on a shopping list.
List<PlanPeriod> gapsIn(Iterable<ShoppingPeriod> periods, PlanPeriod range) {
  final gaps = <PlanPeriod>[];
  Day? gapStart;
  for (final d in range.days) {
    final covered = periods.any((p) => p.contains(d));
    if (!covered) {
      gapStart ??= d;
    } else if (gapStart != null) {
      gaps.add(PlanPeriod(gapStart, d.add(-1)));
      gapStart = null;
    }
  }
  if (gapStart != null) gaps.add(PlanPeriod(gapStart, range.end));
  return gaps;
}

/// The periods the schema v4 upgrade makes from what was planned before
/// (D-040), so no meal is left without a shopping list:
/// - each saved plan's days, plans that overlap merged into one;
/// - for each of [days] (days with meals or shopping-list items) that no
///   plan covers, the weekly trip it was on (D-036: shop on
///   [shoppingWeekday], for the seven days after), cut short where it
///   would run into a plan's days.
///
/// The weekly trips end where D-036's did, so ticks keep their trip.
/// Sorted by start; none overlap.
List<PlanPeriod> periodsFromHistory({
  required Iterable<PlanPeriod> plans,
  required Iterable<Day> days,
  required int shoppingWeekday,
}) {
  final merged = <PlanPeriod>[];
  for (final p in plans.toList()..sort((a, b) => a.start.compareTo(b.start))) {
    final last = merged.isEmpty ? null : merged.last;
    if (last != null && _overlap(last.start, last.end, p.start, p.end)) {
      merged.last = PlanPeriod(
        last.start,
        p.end.isAfter(last.end) ? p.end : last.end,
      );
    } else {
      merged.add(p);
    }
  }

  final weekly = <PlanPeriod>{};
  for (final d in days) {
    if (merged.any((p) => p.contains(d))) continue;
    // The last shopping day before d; its trip is the seven days after.
    final shop = d.add(-((d.weekday - shoppingWeekday - 1) % 7 + 1));
    var start = shop.add(1), end = shop.add(7);
    for (final p in merged) {
      if (p.end.isBefore(d) && !p.end.isBefore(start)) start = p.end.add(1);
      if (p.start.isAfter(d) && !p.start.isAfter(end)) end = p.start.add(-1);
    }
    weekly.add(PlanPeriod(start, end));
  }

  return [...merged, ...weekly]..sort((a, b) => a.start.compareTo(b.start));
}
