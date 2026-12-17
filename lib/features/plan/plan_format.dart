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

/// A plan's or a day's time limits in a few words: "up to 30 min",
/// "prep up to 10 min", "cook up to 20 min".
List<String> limitWords(TimeLimits l) => [
  if (l.total case final m?) 'up to ${formatMinutes(m)}',
  if (l.prep case final m?) 'prep up to ${formatMinutes(m)}',
  if (l.cook case final m?) 'cook up to ${formatMinutes(m)}',
];

/// One line about a plan's settings: "Dinners · 1 person · leftovers for
/// the next day's dinner · up to 30 min · easy only". The days of the week
/// and "options by day" only show while day rules apply (D-057).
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
      if (!s.perDay || s.days[w]?.meals?.isEmpty != true) w,
  ];
  // Days off show as the list of weekdays; anything else a day asks for
  // (limits, other meals, leftovers, tags) as "options by day".
  bool special(DayRule r) => !r.isPlain && r.meals?.isEmpty != true;
  final effort = s.maxEffort == Effort.hard ? null : s.maxEffort;
  final parts = [
    _capitalized(mealText),
    if (planned.length < 7) planned.map(shortWeekday).join(', '),
    plural(s.people, 'person', 'people'),
    target == null
        ? 'no leftovers'
        : "leftovers for the next day's ${target.label.toLowerCase()}",
    ...limitWords(s.limits),
    if (effort != null) effortLimit(effort).toLowerCase(),
    if (s.perDay && (s.days.values.any(special) || s.dates.values.any(special)))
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

/// One day of a plan on the settings screen (D-046, D-057, D-062), with
/// what applies that day, its own or the plan's: "Dinner · up to 30 min",
/// "Lunch from leftovers, dinner · 2 people · with Chili · no oven · every
/// Monday", "Dinner · any time" (the day lifts the plan's limits),
/// "Nothing planned". More than [_namesShown] things left out are counted
/// ("4 left out"). [tagNames]: tag id → name as it reads in a sentence;
/// [recipeTitles]: recipe id → title.
String describeDay(
  PlanSettings s,
  Day day, {
  Map<String, String> tagNames = const {},
  Map<String, String> recipeTitles = const {},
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
  final people = s.peopleOn(day);
  final included = [for (final id in rule.includedRecipeIds) ?recipeTitles[id]]
    ..sort();
  final leaveOut = s.leaveOutOn(day);
  final left = [
    ...[for (final id in leaveOut.tagIds) ?tagNames[id]]..sort(),
    ...leaveOut.ingredients,
    ...[for (final id in leaveOut.recipeIds) ?recipeTitles[id]]..sort(),
  ];
  final limits = s.limitsOn(day);
  final effort = s.effortOn(day);
  final planEffort = s.maxEffort == Effort.hard ? null : s.maxEffort;
  return [
    _capitalized(mealText),
    if (people != 1) plural(people, 'person', 'people'),
    ...limitWords(limits),
    if (limits.isNone && !s.limits.isNone) 'any time',
    if (effort != null)
      effortLimit(effort).toLowerCase()
    else if (planEffort != null)
      'any effort',
    if (included.isNotEmpty) 'with ${included.join(', ')}',
    if (left.length > _namesShown)
      '${leaveOut.length} left out'
    else if (left.isNotEmpty)
      'no ${left.join(', ')}',
    ?every,
  ].join(' · ');
}

/// A day's row names up to this many things left out, else counts them.
const _namesShown = 3;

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
/// (the day before [day]). [boughtOn]: the day its food is bought
/// (`foodBoughtOn`); once that's past, the sentences say to keep it frozen
/// and when to thaw it, not to freeze it when you shop (D-050). Null: not
/// bought yet (a proposed plan).
List<String> storageSentences(
  Storage s, {
  required Day day,
  required Day today,
  Day? boughtOn,
}) {
  final thaw = day.add(-1);
  final shopped = boughtOn != null && today.isAfter(boughtOn);
  final frozen = perishableNames(s.freeze, the: true);
  final least = s.spoils.isEmpty
      ? 0
      : s.spoils.map((p) => p.life.days).reduce((a, b) => a < b ? a : b);
  final thawOn = thaw == today ? 'today' : 'on ${shortDay(thaw)}';
  return [
    if (s.freeze.isNotEmpty)
      if (!shopped)
        thaw.isBefore(today)
            ? 'Freeze $frozen when you shop.'
            : 'Freeze $frozen when you shop; thaw in the fridge $thawOn.'
      else if (thaw.isAfter(today))
        'Keep $frozen in the freezer; thaw in the fridge $thawOn.'
      else if (thaw == today)
        'Thaw $frozen in the fridge today.',
    if (s.spoils.isNotEmpty)
      '${_capitalized(perishableNames(s.spoils, the: true))} may not keep '
          'until then: about ${plural(least, 'day')} from the shop.',
  ];
}

/// A calendar meal's few words about its fresh food (D-048, D-050), one
/// line each: "Freeze when you shop" until its food is bought ([boughtOn]),
/// then "Frozen · thaw Wed 23", and "Thaw today" the day before (nothing
/// on the day); "Cucumber may not keep". Null when there's nothing to say.
String? storageNote(
  Storage s, {
  required Day day,
  required Day boughtOn,
  required Day today,
}) {
  final thaw = day.add(-1);
  final lines = [
    if (s.freeze.isNotEmpty && !thaw.isBefore(today))
      if (thaw == today)
        'Thaw today'
      else if (!today.isAfter(boughtOn))
        'Freeze when you shop'
      else
        'Frozen · thaw ${thaw.difference(today) == 1 ? 'tomorrow' : dayChip(thaw, today)}',
    if (s.spoils.isNotEmpty)
      '${_capitalized(perishableNames(s.spoils))} may not keep',
  ];
  return lines.isEmpty ? null : lines.join('\n');
}
