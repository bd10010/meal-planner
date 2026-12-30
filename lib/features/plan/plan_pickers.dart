import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/looks.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart';
import '../common/recipe_photo.dart';
import '../common/sheets.dart';
import 'period_sheets.dart';
import 'plan_format.dart';
import 'plan_providers.dart';

/// Asks which day and which meal, in one sheet. Used to add a meal, move
/// one, and by "Add to plan" on a recipe. The days are those of shopping
/// periods from today on (D-040), plus [day] (where it starts); "New
/// shopping period…" makes another one there and then. With [days] (a
/// shared plan's, 5c-1), only those are offered.
Future<MealKey?> pickMealTime(
  BuildContext context, {
  required Day today,
  required String title,
  required String action,
  Day? day,
  MealSlot slot = MealSlot.dinner,
  List<Day>? days,
}) => showAppSheet<MealKey>(
  context,
  scrollControlled: true,
  builder: (ctx) => _MealTimeSheet(
    today: today,
    title: title,
    action: action,
    day: day,
    slot: slot,
    days: days,
  ),
);

class _MealTimeSheet extends ConsumerStatefulWidget {
  const _MealTimeSheet({
    required this.today,
    required this.title,
    required this.action,
    required this.day,
    required this.slot,
    this.days,
  });

  final Day today;
  final String title;
  final String action;
  final Day? day;
  final MealSlot slot;
  final List<Day>? days;

  @override
  ConsumerState<_MealTimeSheet> createState() => _MealTimeSheetState();
}

class _MealTimeSheetState extends ConsumerState<_MealTimeSheet> {
  /// The day chosen; null until the owner picks one (see [_dayIn]).
  Day? _day;
  late MealSlot _slot = widget.slot;

  /// The chosen day if it's on offer, else where the sheet started, else
  /// today, else the first day on offer.
  Day? _dayIn(List<Day> offered) {
    for (final d in [_day, widget.day, widget.today]) {
      if (d != null && offered.contains(d)) return d;
    }
    return offered.firstOrNull;
  }

  Future<void> _newPeriod() async {
    final period = await newPeriodInteractive(
      context,
      repo: ref.read(periodRepositoryProvider),
      today: widget.today,
    );
    if (period == null || !mounted) return;
    setState(
      () => _day = period.start.isBefore(widget.today)
          ? widget.today
          : period.start,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = widget.today, start = widget.day;
    final periods = ref.watch(periodsProvider).value ?? const [];
    final fixed = widget.days;
    final List<(String?, List<Day>)> groups = fixed != null
        ? [(null, fixed)]
        : [
            for (final p in periods)
              if (!p.end.isBefore(today) ||
                  (start != null && p.contains(start)))
                (
                  periodRange(p.range),
                  [
                    for (final d in p.days)
                      if (!d.isBefore(today) || d == start) d,
                  ],
                ),
          ];
    final day = _dayIn([for (final (_, days) in groups) ...days]);

    return SheetScaffold(
      title: widget.title,
      actions: [
        FilledButton(
          onPressed: day == null
              ? null
              : () => Navigator.pop(context, (day, _slot)),
          child: Text(widget.action),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Day', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (groups.isEmpty)
            Text(
              'No shopping period from today on. Make one to plan its '
              'meals.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          for (final (label, days) in groups) ...[
            if (groups.length > 1 && label != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in days)
                  ChoiceChip(
                    label: Text(dayChip(d, today)),
                    selected: d == day,
                    onSelected: (_) => setState(() => _day = d),
                  ),
              ],
            ),
          ],
          if (fixed == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _newPeriod,
                icon: const Icon(Icons.add),
                label: const Text('New shopping period…'),
              ),
            )
          else
            const SizedBox(height: 8),
          const SizedBox(height: 8),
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
/// ingredients. Null when closed. [except]: recipes not to offer (a dish's
/// own versions, D-230).
Future<RecipeCard?> pickRecipe(
  BuildContext context, {
  String? title,
  Set<String> except = const {},
}) => showAppSheet<RecipeCard>(
  context,
  scrollControlled: true,
  builder: (ctx) =>
      _RecipePickerSheet(title: title ?? 'Pick a recipe', except: except),
);

class _RecipePickerSheet extends ConsumerStatefulWidget {
  const _RecipePickerSheet({required this.title, this.except = const {}});

  final String title;
  final Set<String> except;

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
    final cards = ref
        .watch(recipeSearchProvider(_search.text.trim()))
        .value
        ?.where((c) => !widget.except.contains(c.id))
        .toList();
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
                ).borderless,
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
                      subtitle: switch ([
                        if (c.totalMinutes case final m?) formatMinutes(m),
                        if (c.versions > 1) '${c.versions} versions',
                      ]) {
                        [] => null,
                        final parts => Text(parts.join(' · ')),
                      },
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
