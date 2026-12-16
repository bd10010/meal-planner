import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart';
import '../common/recipe_photo.dart';
import '../common/sheets.dart';
import 'plan_format.dart';
import 'plan_providers.dart';

/// Asks which day (the next two weeks) and which meal, in one sheet. Used
/// to add a meal, move one, and by "Add to plan" on a recipe.
Future<MealKey?> pickMealTime(
  BuildContext context, {
  required Day today,
  required String title,
  required String action,
  Day? day,
  MealSlot slot = MealSlot.dinner,
}) => showAppSheet<MealKey>(
  context,
  scrollControlled: true,
  builder: (ctx) => _MealTimeSheet(
    today: today,
    title: title,
    action: action,
    day: day == null || day.isBefore(today) ? today : day,
    slot: slot,
  ),
);

class _MealTimeSheet extends StatefulWidget {
  const _MealTimeSheet({
    required this.today,
    required this.title,
    required this.action,
    required this.day,
    required this.slot,
  });

  final Day today;
  final String title;
  final String action;
  final Day day;
  final MealSlot slot;

  @override
  State<_MealTimeSheet> createState() => _MealTimeSheetState();
}

class _MealTimeSheetState extends State<_MealTimeSheet> {
  late Day _day = widget.day;
  late MealSlot _slot = widget.slot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = [
      for (var i = 0; i < 14; i++) widget.today.add(i),
      if (widget.day.difference(widget.today) >= 14) widget.day,
    ];
    return SheetScaffold(
      title: widget.title,
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, (_day, _slot)),
          child: Text(widget.action),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Day', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in days)
                ChoiceChip(
                  label: Text(dayChip(d, widget.today)),
                  selected: d == _day,
                  onSelected: (_) => setState(() => _day = d),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Meal', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in MealSlot.values)
                ChoiceChip(
                  label: Text(s.label),
                  selected: s == _slot,
                  onSelected: (_) => setState(() => _slot = s),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A recipe from the library, found by searching its title or
/// ingredients. Null when closed.
Future<RecipeCard?> pickRecipe(BuildContext context, {String? title}) =>
    showAppSheet<RecipeCard>(
      context,
      scrollControlled: true,
      builder: (ctx) => _RecipePickerSheet(title: title ?? 'Pick a recipe'),
    );

class _RecipePickerSheet extends ConsumerStatefulWidget {
  const _RecipePickerSheet({required this.title});

  final String title;

  @override
  ConsumerState<_RecipePickerSheet> createState() => _RecipePickerSheetState();
}

class _RecipePickerSheetState extends ConsumerState<_RecipePickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cards = ref.watch(recipeSearchProvider(_search.text.trim())).value;
    final media = MediaQuery.of(context);
    return Padding(
      // Above the keyboard while searching.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(widget.title, style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search recipes or ingredients',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Expanded(
              child: switch (cards) {
                null => const SizedBox.shrink(),
                [] => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _search.text.trim().isEmpty
                          ? 'No recipes yet. Add some in the Library first.'
                          : 'No recipes match',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                final list => ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final c = list[i];
                    return ListTile(
                      leading: SizedBox.square(
                        dimension: 40,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: RecipePhoto(
                            path: c.coverPhoto,
                            title: c.title,
                            colorKey: c.cuisine,
                          ),
                        ),
                      ),
                      title: Text(c.title),
                      subtitle: c.totalMinutes == null
                          ? null
                          : Text(formatMinutes(c.totalMinutes!)),
                      onTap: () => Navigator.pop(context, c),
                    );
                  },
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}
