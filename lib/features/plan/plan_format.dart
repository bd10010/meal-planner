import 'package:intl/intl.dart';

import '../../domain/format/durations.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/storage/shelf_life.dart';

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
  // Days off show as the list of weekdays; anything else a day asks for
  // (limits, other meals, leftovers, tags) as "options by day".
  bool special(DayRule r) => !r.isPlain && r.meals?.isEmpty != true;
  final parts = [
    _capitalized(mealText),
    if (planned.length < 7) planned.map(shortWeekday).join(', '),
    plural(s.people, 'person', 'people'),
    target == null
        ? 'no leftovers'
        : "leftovers for the next day's ${target.label.toLowerCase()}",
    if (s.days.values.any(special) || s.dates.values.any(special))
      'options by day',
    if (left > 0) '$left left out',
  ];
  return parts.join(' · ');
}

String _capitalized(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Whether [day] follows a rule for its weekday ("every Monday") rather
/// than one of its own.
bool followsWeekday(PlanSettings s, Day day) =>
    s.dates[day] == null && s.days[day.weekday] != null;

/// "Easy only", "Up to medium effort".
String effortLimit(Effort e) =>
    e == Effort.easy ? 'Easy only' : 'Up to ${e.label.toLowerCase()} effort';

/// One day of a plan on the settings screen (D-046): "Dinner · up to
/// 30 min", "Lunch from leftovers, dinner · no oven · every Monday",
/// "Nothing planned". [tagNames]: tag id → name as it reads in a sentence.
String describeDay(
  PlanSettings s,
  Day day, {
  Map<String, String> tagNames = const {},
}) {
  final rule = s.ruleFor(day);
  final meals = s.mealsOn(day);
  final every = followsWeekday(s, day)
      ? 'every ${weekdayName(day.weekday)}'
      : null;
  if (meals.isEmpty) return ['Nothing planned', ?every].join(' · ');
  final mealText = [
    for (final m in MealSlot.values)
      if (meals.contains(m))
        rule.leftovers.contains(m)
            ? '${m.label.toLowerCase()} from leftovers'
            : m.label.toLowerCase(),
  ].join(', ');
  final tags = [for (final id in rule.excludedTagIds) ?tagNames[id]]..sort();
  return [
    _capitalized(mealText),
    if (rule.maxMinutes case final m?) 'up to ${formatMinutes(m)}',
    if (rule.maxEffort case final e?) effortLimit(e).toLowerCase(),
    if (tags.isNotEmpty) 'no ${tags.join(', ')}',
    ?every,
  ].join(' · ');
}

/// What keeping a cooked meal's fresh food takes, in a few words for a
/// proposed meal's row (D-048): "Freeze the salmon fillets when you shop",
/// "The cucumber may not keep until then".
List<String> storageHints(Storage s) => [
  if (s.freeze.isNotEmpty)
    'Freeze ${perishableNames(s.freeze, the: true)} when you shop',
  if (s.spoils.isNotEmpty)
    '${_capitalized(perishableNames(s.spoils, the: true))} '
        'may not keep until then',
];

/// The same in full sentences for a meal's sheet, with the day to thaw
/// (the day before [day], unless that's gone).
List<String> storageSentences(
  Storage s, {
  required Day day,
  required Day today,
}) {
  final thaw = day.add(-1);
  final least = s.spoils.isEmpty
      ? 0
      : s.spoils.map((p) => p.life.days).reduce((a, b) => a < b ? a : b);
  return [
    if (s.freeze.isNotEmpty)
      thaw.isBefore(today)
          ? 'Freeze ${perishableNames(s.freeze, the: true)} when you shop.'
          : 'Freeze ${perishableNames(s.freeze, the: true)} when you shop; '
                'thaw in the fridge ${thaw == today ? 'today' : 'on ${shortDay(thaw)}'}.',
    if (s.spoils.isNotEmpty)
      '${_capitalized(perishableNames(s.spoils, the: true))} may not keep '
          'until then: about ${plural(least, 'day')} from the shop.',
  ];
}

/// A calendar meal's few words about frozen food (D-048): "Freeze when
/// you shop · thaw Wed 23" until the shop, "Frozen · thaw Wed 23" after it,
/// "Thaw today" the day before; null on the day and after, or when
/// nothing needs freezing.
String? freezeNote(
  Storage s, {
  required Day day,
  required Day shoppingDay,
  required Day today,
}) {
  if (s.freeze.isEmpty) return null;
  final thaw = day.add(-1);
  if (thaw.isBefore(today)) return null;
  if (thaw == today) return 'Thaw today';
  final when = 'thaw ${dayChip(thaw, today)}';
  return today.isAfter(shoppingDay)
      ? 'Frozen · $when'
      : 'Freeze when you shop · $when';
}
