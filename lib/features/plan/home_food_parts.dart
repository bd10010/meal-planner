import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/home_food.dart';
import '../../domain/planner/plan_editor.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/storage/shelf_life.dart';
import '../common/settings_parts.dart';
import '../leftovers/leftover_providers.dart';
import '../pantry/pantry_providers.dart';
import 'plan_format.dart';

/// Planning around the food at home (D-420): its setting, and what a
/// proposed plan says about it.

const _info =
    'Plans use the food in your pantry and the dishes under Leftovers '
    '(both in Shopping), what goes off first before the rest.\n'
    'Prefer: recipes that use what you have come up more often, and '
    'leftovers go on the plan before anything new is cooked.\n'
    'As much as possible: the recipes that use the most of it, and '
    'leftovers from the freezer too.\n'
    'Off: plans ignore what you have.';

/// Plan settings → Food you have.
class HomeFoodSetting extends ConsumerWidget {
  const HomeFoodSetting({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final UseHome value;
  final ValueChanged<UseHome> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final note = value == UseHome.off ? null : _nothingThere(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 4),
          child: SectionHeading('Food you have', info: _info),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final u in UseHome.values)
              ChoiceChip(
                label: Text(u.label),
                selected: value == u,
                onSelected: (_) => onChanged(u),
              ),
          ],
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  /// Why the setting changes nothing now; null when there's food to use,
  /// or while loading.
  static String? _nothingThere(WidgetRef ref) {
    final items = ref.watch(pantryItemsProvider).value;
    final picks = ref.watch(pantryChoicesProvider).value;
    final dishes = ref.watch(leftoversProvider).value;
    if (items == null || picks == null || dishes == null) return null;
    if (dishes.isNotEmpty || items.any(picks.own.has)) return null;
    return picks.own.isNone
        ? "Your meals don't use a pantry now, and there are no leftovers."
        : 'Nothing there now. Add food in Shopping, under Pantry.';
  }
}

/// What the proposed plan does with the food at home: how much of it it
/// uses, and what won't keep and isn't in it. Nothing when there's none.
class HomeFoodSummary extends StatelessWidget {
  const HomeFoodSummary({
    super.key,
    required this.use,
    required this.editor,
    required this.today,
  });

  final HomeFoodUse use;
  final PlanEditor editor;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final lines = homeFoodLines(
      use,
      today: today,
      titleOf: (id) => editor.recipe(id)?.title ?? 'a dish',
      leftoverMeals: {
        for (final m in editor.meals)
          if (m.madeMealId != null) m.key,
      }.length,
    );
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, line) in lines.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Text(line, style: Theme.of(context).textTheme.bodyMedium),
            ),
        ],
      ),
    );
  }
}

/// "Uses 5 foods and 2 meals of leftovers you have." and "Won't keep and
/// not in this plan: milk (use by Fri 25)."
@visibleForTesting
List<String> homeFoodLines(
  HomeFoodUse use, {
  required Day today,
  required String Function(String recipeId) titleOf,
  int leftoverMeals = 0,
}) {
  final foods = {
    for (final items in use.uses.values)
      for (final i in items) i.id,
  }.length;
  String by(Day day) => switch (day.difference(today)) {
    0 => 'use by today',
    1 => 'use by tomorrow',
    _ => 'use by ${dayChip(day, today)}',
  };
  final wasted = [
    for (final i in use.unused) '${inSentence(i.name)} (${by(i.expiresOn!)})',
    for (final l in use.uneaten)
      'leftover ${titleOf(l.recipeId)} (${by(l.until!)})',
  ];
  return [
    if (foods > 0 || leftoverMeals > 0)
      'Uses ${[if (foods > 0) plural(foods, 'food'), if (leftoverMeals > 0) '${plural(leftoverMeals, 'meal')} of leftovers'].join(' and ')} you have.',
    if (wasted.isNotEmpty)
      "Won't keep and not in this plan: ${_shortList(wasted, most: 4)}.",
  ];
}

/// A dish's row: "Uses your spinach, eggs and rice"; null for nothing.
String? usesText(List<PantryItem> items) => items.isEmpty
    ? null
    : 'Uses your ${_shortList([for (final i in items) inSentence(i.name)])}';

/// "a, b and c"; past [most], "a, b, c and 2 more".
String _shortList(List<String> names, {int most = 3}) {
  final shown = names.length <= most + 1 ? names : names.sublist(0, most);
  final rest = names.length - shown.length;
  final parts = [...shown, if (rest > 0) '$rest more'];
  return parts.length == 1
      ? parts.single
      : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
}

/// "Chicken thighs" → "chicken thighs"; "BBQ sauce" stays.
@visibleForTesting
String inSentence(String name) =>
    name.length < 2 || name[1] != name[1].toLowerCase()
    ? name
    : name[0].toLowerCase() + name.substring(1);

/// [storage] without the food that's at home and enough for the dish
/// ([enough]): there's nothing to freeze when you shop.
Storage toBuyOnly(Storage storage, List<PantryItem> enough) {
  if (enough.isEmpty) return storage;
  bool buy(Perishable p) => !enough.any((i) => sameFood(i, p.name));
  return Storage(
    freeze: [...storage.freeze.where(buy)],
    spoils: [...storage.spoils.where(buy)],
  );
}
