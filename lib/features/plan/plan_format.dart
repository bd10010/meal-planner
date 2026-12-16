import 'package:intl/intl.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';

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

const _mealPlurals = {
  MealSlot.breakfast: 'breakfasts',
  MealSlot.lunch: 'lunches',
  MealSlot.dinner: 'dinners',
  MealSlot.snack: 'snacks',
};

/// "Mon", for [DateTime.monday].
String shortWeekday(int weekday) => weekdayName(weekday).substring(0, 3);

/// One line about a plan's settings: "Dinners · 1 person · leftovers for
/// the next day's dinner".
String describeSettings(PlanSettings s) {
  final meals = [
    for (final m in MealSlot.values)
      if (s.meals.contains(m)) _mealPlurals[m]!,
  ];
  final mealText = switch (meals.length) {
    0 => 'no meals',
    1 => meals.single,
    _ => '${meals.take(meals.length - 1).join(', ')} and ${meals.last}',
  };
  final left =
      s.excludedRecipeIds.length +
      s.excludedTagIds.length +
      s.excludedIngredients.length;
  final target = s.leftovers.targetFor(s.meals);
  final planned = [
    for (var w = 1; w <= 7; w++)
      if (s.days[w]?.meals?.isEmpty != true) w,
  ];
  bool limited(DayRule r) => r.maxMinutes != null || r.maxEffort != null;
  final parts = [
    '${mealText[0].toUpperCase()}${mealText.substring(1)}',
    if (planned.length < 7) planned.map(shortWeekday).join(', '),
    plural(s.people, 'person', 'people'),
    target == null
        ? 'no leftovers'
        : "leftovers for the next day's ${target.label.toLowerCase()}",
    if (s.days.values.any(limited) || s.dates.values.any(limited)) 'busy days',
    if (left > 0) '$left left out',
  ];
  return parts.join(' · ');
}
