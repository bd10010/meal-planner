import 'package:intl/intl.dart';

import '../../domain/format/durations.dart';
import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/planner/aim.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/storage/shelf_life.dart';
import '../common/money.dart';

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

/// The food of [log]'s day that counts: eaten, or planned on a day to come.
List<LogEntry> countedOn(DayLog log) => [
  for (final e in log.entries)
    if (e.state == (log.future ? EntryState.planned : EntryState.eaten)) e,
];

/// A day's totals in one sentence (D-240), read out for the Plan tab's row
/// of numbers (`DayTotalsRow`, D-304): what the day's food comes to on the
/// owner's plate, as the Month view counts it (eaten, or planned on a day
/// to come; portions counted), each number against [targets] where there's
/// one; then the food that has no calories or no price, so a missing number
/// never passes for 0. "≈ 1,950 of 2,450 kcal · 118 of 130 g protein ·
/// 60 g fat · 240 g carbs · ≈ \$7.40 · no calories for Banana". Null when
/// nothing counts that day.
String? dayTotalsText(DayLog log, PlanTargets? targets) {
  final counted = countedOn(log);
  if (counted.isEmpty) return null;
  final t = log.total;
  final g = targets;
  String grams(double v, double? goal, String what) => goal == null
      ? '${gramsText(v)} $what'
      : '${roundGrams(v)} of ${gramsText(goal)} $what';
  final noKcal = _namesOf([
    for (final e in counted)
      if (e.perServing.kcal == null) e.title,
  ]);
  // A price is said missing only beside a cost: with no prices at all, a
  // list of every dish would say nothing new.
  final noPrice = t.cents == null
      ? null
      : _namesOf([
          for (final e in counted)
            if (e.perServing.cents == null) e.title,
        ]);
  return holdUnits(
    [
      if (t.kcal case final k?)
        g?.kcal == null
            ? '≈ ${wholeKcal(k)} kcal'
            : '≈ ${wholeKcal(k)} of ${wholeKcal(g!.kcal!)} kcal',
      if (t.protein case final p?) grams(p, g?.protein, 'protein'),
      if (t.fat case final f?) grams(f, g?.fat, 'fat'),
      if (t.carbs case final c?) grams(c, g?.carbs, 'carbs'),
      if (t.cents case final c? when c > 0) approxMoney(c),
      if (noKcal != null) 'no calories for $noKcal',
      if (noPrice != null) 'no price for $noPrice',
    ].join(' · '),
  );
}

/// "Banana", "Banana and Toast", "3 items"; null for none.
String? _namesOf(List<String> titles) {
  final names = titles.toSet().toList();
  return switch (names.length) {
    0 => null,
    1 => names.single,
    2 => '${names.first} and ${names.last}',
    _ => '${titles.length} items',
  };
}

/// "2,380": calories rounded to 10 (D-082).
String wholeKcal(double kcal) =>
    NumberFormat.decimalPattern().format(roundKcal(kcal));

const _mealPlurals = {
  MealSlot.breakfast: 'breakfasts',
  MealSlot.brunch: 'brunches',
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
    if (s.mealRules.values.any((r) => !r.isPlain)) 'custom meal settings',
    if (s.perDay && (s.days.values.any(special) || s.dates.values.any(special)))
      'custom day settings',
    if (left > 0) '$left left out',
    if (s.useHome == UseHome.off) 'ignores food you have',
    if (s.useHome == UseHome.most) 'as much food you have as possible',
  ];
  return parts.join(' · ');
}

String _capitalized(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Whether [day] follows a rule for its weekday ("every Monday") rather
/// than one of its own.
bool followsWeekday(PlanSettings s, Day day) =>
    s.dates[day] == null && s.days[day.weekday] != null;

/// "Easy only", "Easy or medium".
String effortLimit(Effort e) =>
    e == Effort.easy ? 'Easy only' : 'Easy or ${e.label.toLowerCase()}';

/// A meal's dishes in a few words (D-110): "2 mains, 2 sides, 1 dessert";
/// null for the usual (one main with its own sides, and a drink but at a
/// snack, D-210: [slot]'s). Sides at random say so; a main's own number of
/// sides says nothing, nor does the usual number of drinks.
String? dishesText(Dishes d, [MealSlot? slot]) {
  final usual = slot == null ? Dishes.usual : Dishes.usualAt(slot);
  if (d == usual) return null;
  final byFormula = d.mains > 0 && d.mainFrom == MainFrom.formulas;
  // Simple foods in place of the main (D-108): "3 simple foods",
  // "simple foods to fill calories", "1 main or 3 simple foods".
  final items = d.items == null
      ? 'simple foods to fill calories'
      : plural(d.items!, 'simple food');
  final parts = [
    // Its parts say how many sides (D-415).
    if (byFormula)
      'a meal formula'
    else if (d.mains > 0 && d.mainFrom == MainFrom.items)
      items
    else if (d.mains > 0 && d.mainFrom == MainFrom.either)
      '${plural(d.mains, 'main')} or $items'
    else if (d.mains > 0 || d.isNone)
      plural(d.mains, 'main'),
    if (!byFormula) ...[
      if (d.sides case final n? when n > 0) plural(n, 'side'),
      if (d.sides == 0 && d.mains > 0) 'no sides',
      if (d.sides == null && !d.sidesFromList && d.mains > 0)
        'any sides'
      else if ((d.sides ?? 0) > 0 && !d.sidesFromList)
        'any kind',
    ],
    if (d.desserts > 0) plural(d.desserts, 'dessert'),
    if (d.drinks != usual.drinks)
      d.drinks > 0 ? plural(d.drinks, 'drink') : 'no drinks',
  ];
  return parts.join(', ');
}

/// A meal's own leftover choice in a few words (D-110): "extra for the
/// next day's lunch", "extra for lunch 2 days later", "from leftovers",
/// "from leftovers up to 1 day old", "no leftovers".
String leftoversText(MealLeftovers l) => switch (l.choice) {
  LeftoverChoice.cookExtra =>
    l.days == 1
        ? "extra for the next day's ${l.slot!.label.toLowerCase()}"
        : 'extra for ${l.slot!.label.toLowerCase()} ${l.days} days later',
  LeftoverChoice.eatHere =>
    l.days >= leftoverDays
        ? 'from leftovers'
        : 'from leftovers up to ${plural(l.days, 'day')} old',
  LeftoverChoice.never => 'no leftovers',
};

/// What applies to one meal in a few words: people (when not 1), time and
/// effort limits ("any time" / "any effort" where it lifts the plan's),
/// dishes, and what it leaves out, named up to [_namesShown] ("no oven,
/// mushrooms, Stew"), else counted ("4 left out").
List<String> _askWords(
  PlanSettings s,
  MealAsk ask,
  MealSlot slot, {
  required Map<String, String> tagNames,
  required Map<String, String> recipeTitles,
}) {
  final planEffort = s.maxEffort == Effort.hard ? null : s.maxEffort;
  final leaveOut = ask.leaveOut;
  final left = [
    ...[for (final id in leaveOut.tagIds) ?tagNames[id]]..sort(),
    ...leaveOut.ingredients,
    ...[for (final id in leaveOut.recipeIds) ?recipeTitles[id]]..sort(),
  ];
  return [
    if (ask.people != 1) plural(ask.people, 'person', 'people'),
    ...limitWords(ask.limits),
    if (ask.limits.isNone && !s.limits.isNone) 'no time limit',
    if (ask.effort case final e?)
      effortLimit(e).toLowerCase()
    else if (planEffort != null)
      'any effort',
    ?dishesText(ask.dishes, slot),
    // The meal's own drinks (D-210): "Milk to drink".
    if (_titles(ask.drinkIds, recipeTitles) case final d when d.isNotEmpty)
      '${d.join(', ')} to drink',
    if (left.length > _namesShown)
      '${leaveOut.length} left out'
    else if (left.isNotEmpty)
      'no ${left.join(', ')}',
  ];
}

List<String> _titles(Iterable<String> ids, Map<String, String> titles) =>
    [for (final id in ids) ?titles[id]]..sort();

/// A meal's row under "All days at once" (D-110): what every [slot] asks
/// for, from the plan and the meal's own settings: "2 people · up to 45
/// min · 1 main, 2 sides · extra for the next day's lunch · with Chili ·
/// no mushrooms". Empty when there's nothing to say.
String describeMeal(
  PlanSettings s,
  MealSlot slot, {
  Map<String, String> tagNames = const {},
  Map<String, String> recipeTitles = const {},
}) => _describeMeal(
  s,
  slot,
  s.askEvery(slot),
  s.mealRules[slot]?.includedRecipeIds ?? const {},
  tagNames: tagNames,
  recipeTitles: recipeTitles,
);

/// The same for [slot] on one [day] ("Each day on its own").
String describeMealOn(
  PlanSettings s,
  Day day,
  MealSlot slot, {
  Map<String, String> tagNames = const {},
  Map<String, String> recipeTitles = const {},
}) => _describeMeal(
  s,
  slot,
  s.askAt(day, slot),
  s.ruleFor(day).mealRules[slot]?.includedRecipeIds ?? const {},
  tagNames: tagNames,
  recipeTitles: recipeTitles,
);

String _describeMeal(
  PlanSettings s,
  MealSlot slot,
  MealAsk ask,
  Set<String> included, {
  required Map<String, String> tagNames,
  required Map<String, String> recipeTitles,
}) {
  final words = _askWords(
    s,
    ask,
    slot,
    tagNames: tagNames,
    recipeTitles: recipeTitles,
  );
  final withs = _titles(included, recipeTitles);
  return [
    ...words.where((w) => !w.startsWith('no ') && !w.endsWith('left out')),
    if (ask.leftovers case final l?) leftoversText(l),
    if (withs.isNotEmpty) 'with ${withs.join(', ')}',
    ...words.where((w) => w.startsWith('no ') || w.endsWith('left out')),
  ].join(' · ');
}

/// One day of a plan on the settings screen (D-046, D-057, D-062, D-110),
/// with what applies to its meals, their own or the plan's: "Dinner · up to
/// 30 min", "Lunch from leftovers, dinner · 2 people · with Chili · no
/// oven · every Monday", "Dinner · any time" (the day lifts the plan's
/// limits), "Nothing planned". When the day's meals differ, each says its
/// own: "Lunch, dinner · dinner: 3 people, up to 45 min". More than
/// [_namesShown] things left out are counted ("4 left out"). [tagNames]:
/// tag id → name as it reads in a sentence; [recipeTitles]: recipe id →
/// title.
String describeDay(
  PlanSettings s,
  Day day, {
  Map<String, String> tagNames = const {},
  Map<String, String> recipeTitles = const {},
}) {
  final rule = s.ruleFor(day);
  final meals = [
    for (final m in MealSlot.values)
      if (s.mealsOn(day).contains(m)) m,
  ];
  final every = followsWeekday(s, day)
      ? 'every ${weekdayName(day.weekday)}'
      : null;
  if (meals.isEmpty) return ['Nothing planned', ?every].join(' · ');
  final asks = {for (final m in meals) m: s.askAt(day, m)};
  final mealText = [
    for (final m in meals)
      asks[m]!.leftovers?.choice == LeftoverChoice.eatHere
          ? '${m.label.toLowerCase()} from leftovers'
          : m.label.toLowerCase(),
  ].join(', ');
  List<String> wordsOf(MealSlot m) => [
    ..._askWords(
      s,
      asks[m]!,
      m,
      tagNames: tagNames,
      recipeTitles: recipeTitles,
    ),
    if (asks[m]!.leftovers case final l?
        when l.choice != LeftoverChoice.eatHere)
      leftoversText(l),
  ];
  final words = {for (final m in meals) m: wordsOf(m)};
  final same = words.values.every(
    (w) => w.join('|') == words[meals.first]!.join('|'),
  );
  List<String> body(List<String> w) => [
    ...w.where((x) => !x.startsWith('no ') && !x.endsWith('left out')),
    ...w.where((x) => x.startsWith('no ') || x.endsWith('left out')),
  ];
  final included = _titles({
    ...rule.includedRecipeIds,
    for (final r in rule.mealRules.values) ...r.includedRecipeIds,
  }, recipeTitles);
  final withText = included.isEmpty ? null : 'with ${included.join(', ')}';
  if (same) {
    final w = body(words[meals.first]!);
    final firstLeft = w.indexWhere(
      (x) => x.startsWith('no ') || x.endsWith('left out'),
    );
    return [
      _capitalized(mealText),
      ...firstLeft < 0 ? w : w.take(firstLeft),
      ?withText,
      if (firstLeft >= 0) ...w.skip(firstLeft),
      ?every,
    ].join(' · ');
  }
  return [
    _capitalized(mealText),
    for (final m in meals)
      if (words[m]!.isNotEmpty)
        '${m.label.toLowerCase()}: ${body(words[m]!).join(', ')}',
    ?withText,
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
