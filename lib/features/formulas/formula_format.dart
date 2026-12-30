import '../../data/providers.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart';
import '../recipe/sides_parts.dart' show anyTagLabel;

/// The words for a meal formula (D-415).

const anySideLabel = 'Any side';

/// The names of what [part] picks from, in the order the chips show them;
/// deleted ones are left out.
List<String> partChoices(FormulaPart part, FormulaChoices c) => [
  if (part.anySide) anySideLabel,
  for (final id in part.tagIds)
    if (c.tagNames[id] case final name?) anyTagLabel(name),
  for (final id in part.recipeIds) ?c.titles[id],
];

/// The most names [partText] lists before "and 3 more".
const _namesShown = 4;

/// "Any Sandwich", "3 × Any side", "Rice or Toast", "3 of Chips, Raisins,
/// Yogurt", "3 of Chips, Raisins, Yogurt and 4 more".
String partText(FormulaPart part, FormulaChoices c) {
  final names = partChoices(part, c);
  final n = part.count;
  if (names.isEmpty) return 'Nothing left to pick';
  if (names.length == 1) {
    return n == 1 ? names.single : '$n × ${names.single}';
  }
  final cut = names.length > _namesShown;
  final shown = cut ? names.take(_namesShown - 1).toList() : names;
  final list = cut
      ? '${shown.join(', ')} and ${names.length - shown.length} more'
      : n > 1
      ? shown.join(', ')
      : '${shown.take(shown.length - 1).join(', ')} or ${shown.last}';
  return n == 1 ? list : '$n of $list';
}

/// "Any Sandwich + 3 × Any side".
String formulaText(MealFormula f, FormulaChoices c) =>
    [for (final p in f.parts) partText(p, c)].join(' + ');

/// Said by a part no plan can fill.
String tooFewText(FormulaPart part, FormulaChoices c) =>
    switch (c.countOf(part)) {
      0 => 'Nothing to pick from',
      1 => 'Only 1 dish to pick from',
      final n => 'Only $n dishes to pick from',
    };

/// The meals in the order of a day.
final mealsInOrder = [...MealSlot.values]
  ..sort((a, b) => a.usualHour - b.usualHour);

/// "Lunch, Dinner".
String formulaMeals(MealFormula f) => [
  for (final s in mealsInOrder)
    if (f.meals.contains(s)) s.label,
].join(', ');
