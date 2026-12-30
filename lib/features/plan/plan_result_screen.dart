import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/log/day_log.dart' show servingsText;
import '../../domain/nutrition/display.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_editor.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'home_food_parts.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_week.dart';

/// The proposed plan, to look over and tweak before saving: lock a meal,
/// ask for another dish, pick one, remove one, or new suggestions for all
/// that aren't locked. A meal with several dishes (D-110) has a row for
/// each. Back leaves without saving (another plan is one tap).
class PlanResultScreen extends ConsumerStatefulWidget {
  const PlanResultScreen({super.key, required this.plan});

  /// Null if Android restarted the app on this page: nothing to show.
  final NewPlan? plan;

  @override
  ConsumerState<PlanResultScreen> createState() => _PlanResultScreenState();
}

class _PlanResultScreenState extends ConsumerState<PlanResultScreen> {
  final _random = Random();
  bool _saving = false;

  PlanEditor get _e => widget.plan!.editor;

  /// Runs [change], with Undo when [undoText] is given.
  void _change(VoidCallback change, {String? undoText}) {
    final before = _e.state;
    setState(change);
    if (undoText != null) {
      showSnack(
        context,
        undoText,
        actionLabel: 'Undo',
        onAction: () {
          if (mounted) setState(() => _e.restore(before));
        },
      );
    }
  }

  void _regenerate() => _change(
    () => _e.regenerate(_random.nextInt(1 << 31)),
    undoText: 'Regenerated the plan',
  );

  void _another(DishKey dish, Day today) {
    final draft = _e.dishAt(dish);
    late final bool found;
    setState(() => found = _e.suggestAnother(dish, _random.nextInt(1 << 31)));
    if (!found) {
      final what = switch (draft?.course) {
        null || DishCourse.main => 'recipe',
        final c => c.label.toLowerCase(),
      };
      final meal = mealName(dish.$1, dish.$2, today);
      final formula = _e.formulaOf(draft);
      showSnack(
        context,
        formula != null
            // A swap stays within the dish's part (D-415).
            ? 'Nothing else to pick here for ${formula.name}'
            : draft == null
            ? 'No recipe fits $meal'
            : 'No other $what fits $meal',
      );
    }
  }

  /// Other dishes for the whole of a meal made from [formula] (D-415).
  void _mix(MealKey key, MealFormula formula, Day today) {
    final before = _e.state;
    late final bool changed;
    setState(() => changed = _e.mixAgain(key, _random.nextInt(1 << 31)));
    if (!changed) {
      showSnack(context, 'Nothing else to pick for ${formula.name}');
      return;
    }
    showSnack(
      context,
      'New dishes for ${mealName(key.$1, key.$2, today)}',
      actionLabel: 'Undo',
      onAction: () {
        if (mounted) setState(() => _e.restore(before));
      },
    );
  }

  Future<void> _pick(DishKey dish) async {
    final card = await pickRecipe(context);
    if (card == null || !mounted) return;
    setState(() => _e.setRecipe(dish, card.id));
  }

  Future<void> _mealSheet(DishKey dish, Day today) async {
    final key = (dish.$1, dish.$2);
    final draft = _e.dishAt(dish);
    final several = _e.dishesAt(key).length > 1;
    final formula = _e.formulaOf(draft);
    final home = _e.homeUse();
    final details = [
      shortDay(key.$1),
      key.$2.label,
      ?formula?.name,
      if (draft != null && draft.course != DishCourse.main) draft.course.label,
      if (draft?.mode == MealMode.leftovers) 'Leftovers',
    ];
    // An action, or the portion picked (a double).
    final action = await showAppSheet<Object>(
      context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        ListTile item(IconData icon, String title, _Action a, [String? sub]) =>
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon),
              title: Text(title),
              subtitle: sub == null ? null : Text(sub),
              onTap: () => Navigator.pop(ctx, a),
            );
        return SheetScaffold(
          title: draft == null
              ? 'Nothing planned'
              : _e.recipe(draft.recipeId)?.title ?? '?',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                details.join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              for (final line in storageSentences(
                toBuyOnly(_e.storageAt(dish), home.enough[dish] ?? const []),
                day: key.$1,
                today: today,
              ))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(line, style: theme.textTheme.bodyMedium),
                ),
              const SizedBox(height: 8),
              if (draft != null)
                _e.isLocked(key)
                    ? item(Icons.lock_open, 'Unlock', _Action.lock)
                    : item(
                        Icons.lock_outline,
                        'Lock',
                        _Action.lock,
                        "Regenerate won't replace it",
                      ),
              item(
                draft == null ? Icons.auto_awesome : Icons.swap_horiz,
                draft == null
                    ? 'Suggest a meal'
                    : draft.mode == MealMode.leftovers
                    ? 'Cook something else'
                    : draft.course == DishCourse.main
                    ? 'Swap'
                    : 'Swap ${draft.course.label.toLowerCase()}',
                _Action.another,
              ),
              if (formula != null && several)
                item(
                  Icons.shuffle,
                  'Swap all dishes',
                  _Action.mix,
                  'Picks ${formula.name} again',
                ),
              item(Icons.search, 'Pick a recipe', _Action.pick),
              if (draft != null && several)
                item(
                  Icons.remove_circle_outline,
                  'Remove dish',
                  _Action.removeDish,
                ),
              if (draft != null)
                item(
                  Icons.remove_circle_outline,
                  several ? 'Remove meal' : 'Remove',
                  _Action.remove,
                  draft.mode == MealMode.cook &&
                          _e.meals.any((m) => m.leftoverOf == key)
                      ? 'Its leftovers go too'
                      : null,
                ),
              if (draft != null && draft.course != DishCourse.item)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Text('Your portion', style: theme.textTheme.bodyMedium),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          children: [
                            for (final p in const [0.5, 1.0, 1.5, 2.0])
                              ChoiceChip(
                                label: Text(portionLabel(p)),
                                selected: _e.portionAt(key) == p,
                                onSelected: (_) => Navigator.pop(ctx, p),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (action == null || !mounted) return;
    switch (action) {
      case final double p:
        if (p != _e.portionAt(key)) {
          _change(
            () => _e.setPortion(key, p),
            undoText:
                'Your portion: ${servingsText(p)} of '
                '${mealName(key.$1, key.$2, today)}',
          );
        }
      case _Action.lock:
        setState(() => _e.toggleLock(key));
      case _Action.another:
        _another(dish, today);
      case _Action.mix:
        _mix(key, formula!, today);
      case _Action.pick:
        await _pick(dish);
      case _Action.removeDish:
        _change(
          () => _e.removeDish(dish),
          undoText: 'Removed ${_e.recipe(draft?.recipeId)?.title ?? 'a dish'}',
        );
      case _Action.remove:
        _change(
          () => _e.remove(key),
          undoText: 'Removed ${mealName(key.$1, key.$2, today)}',
        );
    }
  }

  /// "≈ $54 of $60 for these 7 days" with a budget (D-140); null without.
  String? _costLine() {
    final c = _e.planCost();
    final budget = c.budget;
    if (budget == null) return null;
    return [
      '${approxTotal(c.cents)} of ${wholeDollars(budget)} for '
          '${switch (_e.period.length) {
            1 => 'this day',
            7 => 'this week',
            final n => 'these $n days',
          }}',
      if (c.unknown > 0)
        '${plural(c.unknown, 'dish', 'dishes')} without a price',
    ].join(' · ');
  }

  Future<void> _save() async {
    final plan = widget.plan!;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    await ref
        .read(planRepositoryProvider)
        .savePlan(
          period: _e.period,
          shoppingDay: plan.shoppingDay,
          settings: _e.settings,
          seed: _e.seed,
          presetId: plan.presetId,
          meals: _e.meals,
          locked: _e.locked,
        );
    if (!mounted) return;
    context.go(Paths.plan);
    showSnackOn(messenger, 'Plan saved: ${periodRange(_e.period)}');
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    if (plan == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Plan meals again from the Plan tab.')),
      );
    }
    final today = Day.of(ref.watch(clockProvider)());
    final theme = Theme.of(context);
    final slots = _e.slots;
    final home = _e.homeUse();
    final days = [
      for (final d in _e.period.days)
        if (slots.any((s) => s.$1 == d) || _e.kept.any((k) => k.day == d)) d,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(periodRange(_e.period))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(
            '${plural(_e.period.length, 'day')}'
            '${_e.period.start == today ? ' from today' : ''}. Tap a dish '
            'to change it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (_costLine() case final line?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(holdUnits(line), style: theme.textTheme.bodyMedium),
            ),
          HomeFoodSummary(use: home, editor: _e, today: today),
          if (_e.warnings.isNotEmpty)
            Card.filled(
              color: theme.colorScheme.tertiaryContainer,
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final w in _e.warnings)
                      Text(
                        w,
                        style: TextStyle(
                          color: theme.colorScheme.onTertiaryContainer,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          for (final day in days) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Text(
                dayHeading(day, today),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (_e.dayGoal(day) case final goal?)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  dayTargetText(
                    _e.dayNutrition(day),
                    goal,
                    roomFor: _e.eatenElsewhere(day),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Card.filled(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  // A thin line between one meal and the next.
                  for (final (i, rows) in [
                    for (final slot in MealSlot.values)
                      if (_rows(day, slot, slots, today, home) case final r
                          when r.isNotEmpty)
                        r,
                  ].indexed) ...[
                    if (i > 0)
                      const Divider(height: 1, indent: 16, endIndent: 16),
                    ...rows,
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              // Half the row each, as Settings and Generate before this.
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.refresh),
                  // One word: with a big text size it shrinks to fit.
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Regenerate'),
                  ),
                  onPressed: _saving ? null : _regenerate,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Save plan'),
                  onPressed: _saving ? null : _save,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The rows of one meal: meals already on the calendar (dimmed), then
  /// the proposed one, or an empty row.
  List<Widget> _rows(
    Day day,
    MealSlot slot,
    List<MealKey> slots,
    Day today,
    HomeFoodUse home,
  ) {
    final key = (day, slot);
    return [
      for (final k in _e.kept)
        if (k.day == day && k.slot == slot) _KeptRow(meal: k, editor: _e),
      if (slots.contains(key))
        if (_e.dishesAt(key) case final dishes when dishes.isNotEmpty)
          for (final draft in dishes)
            _DraftRow(
              draft: draft,
              // The formula's name, once: on its first dish.
              formula:
                  draft ==
                      dishes.where((d) => _e.formulaOf(d) != null).firstOrNull
                  ? _e.formulaOf(draft)?.name
                  : null,
              title: _e.recipe(draft.recipeId)?.title ?? '?',
              variant: _e
                  .recipe(draft.recipeId)
                  ?.variants
                  .where((v) => v.id == draft.variantId)
                  .firstOrNull
                  ?.name,
              locked: _e.isLocked(key),
              hints: [
                ?usesText(home.uses[draft.dish] ?? const []),
                ...storageHints(
                  toBuyOnly(
                    _e.storageAt(draft.dish),
                    home.enough[draft.dish] ?? const [],
                  ),
                ),
              ],
              onTap: () => _mealSheet(draft.dish, today),
              onLock: () => setState(() => _e.toggleLock(key)),
              onAnother: () => _another(draft.dish, today),
            )
        else
          ListTile(
            title: Text(
              _e.isRemoved(key) ? 'Removed' : 'Nothing planned',
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
            subtitle: Text(slot.label),
            trailing: IconButton(
              tooltip: 'Suggest a meal',
              icon: const Icon(Icons.auto_awesome),
              onPressed: () => _another((day, slot, 0), today),
            ),
            onTap: () => _mealSheet((day, slot, 0), today),
          ),
    ];
  }
}

enum _Action { lock, another, mix, pick, removeDish, remove }

/// "≈ 1,950 of 2,100 kcal · 118 of 130 g protein · 60 of 70 g fat · 240
/// of 260 g carbs" for a planned day against its goal (D-109, D-140): the
/// owner's plate, portions counted; then the meals it leaves room for
/// ([roomFor]) and the dishes not counted. A quiet line, never a warning.
@visibleForTesting
String dayTargetText(
  ({Nutrients total, int unknown}) n,
  PlanTargets goal, {
  List<MealSlot> roomFor = const [],
}) => holdUnits(
  [
    if (goal.kcal case final k?) '≈ ${_k(n.total.kcal)} of ${_k(k)} kcal',
    if (goal.protein case final p?)
      '${roundGrams(n.total.protein)} of ${gramsText(p)} protein',
    if (goal.fat case final f?)
      '${roundGrams(n.total.fat)} of ${gramsText(f)} fat',
    if (goal.carbs case final c?)
      '${roundGrams(n.total.carbs)} of ${gramsText(c)} carbs',
    if (roomFor.isNotEmpty)
      'leaves room for ${listText([for (final s in roomFor) s.label.toLowerCase()])}',
    if (n.unknown > 0) '${plural(n.unknown, 'dish', 'dishes')} not counted',
  ].join(' · '),
);

/// "½", "1", "1½", "2": a portion in servings.
String portionLabel(double p) =>
    servingsText(p).replaceFirst(RegExp(r' servings?$'), '');

/// "breakfast", "breakfast and snack", "breakfast, lunch and snack".
String listText(List<String> items) => items.length <= 1
    ? items.join()
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

String _k(double kcal) => NumberFormat.decimalPattern().format(roundKcal(kcal));

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    required this.draft,
    this.formula,
    required this.title,
    required this.variant,
    required this.locked,
    this.hints = const [],
    required this.onTap,
    required this.onLock,
    required this.onAnother,
  });

  final PlannedMealDraft draft;

  /// The meal formula to name in this row (D-415).
  final String? formula;
  final String title;
  final String? variant;
  final bool locked;

  /// What it uses from home ([usesText]), what to freeze, what may not
  /// keep ([storageHints]), each on a line.
  final List<String> hints;
  final VoidCallback onTap;
  final VoidCallback onLock;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final leftovers = draft.mode == MealMode.leftovers;
    final details = [
      draft.slot.label,
      ?formula,
      if (draft.course != DishCourse.main) draft.course.label,
      if (leftovers)
        draft.madeMealId == null ? 'Leftovers' : 'Leftovers you have',
      ?variant,
      if (!leftovers && draft.servings != draft.people)
        plural(draft.servings, 'serving'),
      if (draft.portion != 1) 'you eat ${portionLabel(draft.portion)}',
    ];
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([details.join(' · '), ...hints].join('\n')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: locked ? 'Unlock' : 'Lock',
            isSelected: locked,
            icon: const Icon(Icons.lock_open_outlined),
            selectedIcon: const Icon(Icons.lock),
            onPressed: onLock,
          ),
          IconButton(
            tooltip: leftovers
                ? 'Cook something else'
                : draft.course == DishCourse.main
                ? 'Swap'
                : 'Swap ${draft.course.label.toLowerCase()}',
            icon: const Icon(Icons.swap_horiz),
            onPressed: onAnother,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// A meal already on the calendar that the plan keeps.
class _KeptRow extends StatelessWidget {
  const _KeptRow({required this.meal, required this.editor});

  final KeptMeal meal;
  final PlanEditor editor;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.outline;
    return ListTile(
      title: Text(
        editor.recipe(meal.recipeId)?.title ?? meal.title ?? meal.mode.label,
        style: TextStyle(color: muted),
      ),
      subtitle: Text(
        '${meal.slot.label} · Already planned',
        style: TextStyle(color: muted),
      ),
      trailing: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Icon(Icons.event_available, color: muted),
      ),
    );
  }
}
