import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_editor.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_providers.dart';
import 'plan_week.dart';

/// The proposed plan, to look over and tweak before saving: lock a meal,
/// ask for another, pick one, remove one, or new suggestions for all that
/// aren't locked. Back leaves without saving (another plan is one tap).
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
    undoText: 'New suggestions',
  );

  void _another(MealKey key, Day today) {
    final empty = _e.draftAt(key) == null;
    late final bool found;
    setState(() => found = _e.suggestAnother(key, _random.nextInt(1 << 31)));
    if (!found) {
      showSnack(
        context,
        empty
            ? 'No recipe fits ${mealName(key.$1, key.$2, today)}'
            : 'No other recipe fits ${mealName(key.$1, key.$2, today)}',
      );
    }
  }

  Future<void> _pick(MealKey key) async {
    final card = await pickRecipe(context);
    if (card == null || !mounted) return;
    setState(() => _e.setRecipe(key, card.id));
  }

  Future<void> _mealSheet(MealKey key, Day today) async {
    final draft = _e.draftAt(key);
    final details = [
      shortDay(key.$1),
      key.$2.label,
      if (draft?.mode == MealMode.leftovers) 'Leftovers',
    ];
    final action = await showAppSheet<_Action>(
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
                _e.storageAt(key),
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
                        'Keep it when you ask for new suggestions',
                      ),
              item(
                Icons.shuffle,
                draft == null
                    ? 'Suggest a meal'
                    : draft.mode == MealMode.leftovers
                    ? 'Cook something else'
                    : 'Another suggestion',
                _Action.another,
              ),
              item(Icons.search, 'Pick a recipe', _Action.pick),
              if (draft != null)
                item(
                  Icons.remove_circle_outline,
                  'Remove',
                  _Action.remove,
                  draft.mode == MealMode.cook &&
                          _e.meals.any((m) => m.leftoverOf == key)
                      ? 'Its leftovers go too'
                      : 'Nothing planned for this meal',
                ),
            ],
          ),
        );
      },
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _Action.lock:
        setState(() => _e.toggleLock(key));
      case _Action.another:
        _another(key, today);
      case _Action.pick:
        await _pick(key);
      case _Action.remove:
        _change(
          () => _e.remove(key),
          undoText: 'Removed ${mealName(key.$1, key.$2, today)}',
        );
    }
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
    final days = [
      for (final d in _e.period.days)
        if (slots.any((s) => s.$1 == d) || _e.kept.any((k) => k.day == d)) d,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(periodRange(_e.period)),
        actions: [
          IconButton(
            tooltip: 'New suggestions',
            icon: const Icon(Icons.refresh),
            onPressed: _regenerate,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(
            '${plural(_e.period.length, 'day')}'
            '${_e.period.start == today ? ' from today' : ''}. Tap a meal '
            'to lock it, swap it or remove it, or ask for new suggestions at '
            'the top.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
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
            Card.filled(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final slot in MealSlot.values)
                    ..._rows(day, slot, slots, today),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton.icon(
            icon: const Icon(Icons.check),
            label: const Text('Save plan'),
            onPressed: _saving ? null : _save,
          ),
        ),
      ),
    );
  }

  /// The rows of one meal: meals already on the calendar (dimmed), then
  /// the proposed one, or an empty row.
  List<Widget> _rows(Day day, MealSlot slot, List<MealKey> slots, Day today) {
    final key = (day, slot);
    return [
      for (final k in _e.kept)
        if (k.day == day && k.slot == slot) _KeptRow(meal: k, editor: _e),
      if (slots.contains(key))
        if (_e.draftAt(key) case final draft?)
          _DraftRow(
            draft: draft,
            title: _e.recipe(draft.recipeId)?.title ?? '?',
            variant: _e
                .recipe(draft.recipeId)
                ?.variants
                .where((v) => v.id == draft.variantId)
                .firstOrNull
                ?.name,
            locked: _e.isLocked(key),
            storage: storageHints(_e.storageAt(key)),
            onTap: () => _mealSheet(key, today),
            onLock: () => setState(() => _e.toggleLock(key)),
            onAnother: () => _another(key, today),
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
              icon: const Icon(Icons.shuffle),
              onPressed: () => _another(key, today),
            ),
            onTap: () => _mealSheet(key, today),
          ),
    ];
  }
}

enum _Action { lock, another, pick, remove }

class _DraftRow extends StatelessWidget {
  const _DraftRow({
    required this.draft,
    required this.title,
    required this.variant,
    required this.locked,
    this.storage = const [],
    required this.onTap,
    required this.onLock,
    required this.onAnother,
  });

  final PlannedMealDraft draft;
  final String title;
  final String? variant;
  final bool locked;

  /// What to freeze, what may not keep ([storageHints]), each on a line.
  final List<String> storage;
  final VoidCallback onTap;
  final VoidCallback onLock;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final leftovers = draft.mode == MealMode.leftovers;
    final details = [
      draft.slot.label,
      if (leftovers) 'Leftovers',
      ?variant,
      if (!leftovers && draft.servings != draft.people)
        plural(draft.servings, 'serving'),
    ];
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([details.join(' · '), ...storage].join('\n')),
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
            tooltip: leftovers ? 'Cook something else' : 'Another suggestion',
            icon: const Icon(Icons.shuffle),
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
