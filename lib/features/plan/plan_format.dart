import 'package:intl/intl.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';

/// "Tue 15 Dec".
String shortDay(Day d) => DateFormat('EEE d MMM').format(d.localMidnight);

/// A day's heading on the calendar: "Today · Tue 15 Dec",
/// "Tomorrow · Wed 16 Dec", "Thu 17 Dec".
String dayHeading(Day d, Day today) => switch (d.difference(today)) {
  0 => 'Today · ${shortDay(d)}',
  1 => 'Tomorrow · ${shortDay(d)}',
  _ => shortDay(d),
};

/// A day chip in a picker: "Today", "Tomorrow", "Thu 17".
String dayChip(Day d, Day today) => switch (d.difference(today)) {
  0 => 'Today',
  1 => 'Tomorrow',
  _ => DateFormat('EEE d').format(d.localMidnight),
};

/// A meal in a sentence: "today's dinner", "tomorrow's lunch",
/// "Thursday's dinner" within the week, else "dinner on Thu 24 Dec".
String mealName(Day d, MealSlot slot, Day today) {
  final meal = slot.label.toLowerCase();
  return switch (d.difference(today)) {
    0 => "today's $meal",
    1 => "tomorrow's $meal",
    final n when n > 1 && n < 7 => "${weekdayName(d.weekday)}'s $meal",
    _ => '$meal on ${shortDay(d)}',
  };
}

/// "Tue 15 – Sun 20" for a plan's days.
String periodRange(PlanPeriod p) {
  String f(Day d) => DateFormat('EEE d').format(d.localMidnight);
  return p.length == 1 ? f(p.start) : '${f(p.start)} – ${f(p.end)}';
}

String plural(int n, String one, [String? many]) =>
    n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';
