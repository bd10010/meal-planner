import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/body/targets.dart';
import '../../domain/body/trend.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_editor.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/planner/planner.dart';
import '../../domain/storage/shelf_life.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../weight/weight_providers.dart';
import 'period_sheets.dart';
import 'plan_format.dart';
import 'plan_providers.dart';

/// The days "Plan meals" fills in [period]: from [today] on (D-040). Null
/// once the period is over.
PlanPeriod? daysToPlan(ShoppingPeriod period, Day today) {
  if (period.end.isBefore(today)) return null;
  return PlanPeriod(
    period.start.isBefore(today) ? today : period.start,
    period.end,
  );
}

/// A proposed plan on its way to the result screen.
class NewPlan {
  const NewPlan({
    required this.editor,
    required this.shoppingDay,
    this.presetId,
  });

  /// Holds the days planned ([PlanEditor.period]) and the proposed meals.
  final PlanEditor editor;

  /// Saved with the plan: its shopping period's first day (D-040), even
  /// when the plan starts later (from today). The editor counts food
  /// storage from the day the food is bought instead (D-050).
  final Day shoppingDay;
  final String? presetId;
}

/// Plans [days] from the library with [settings]. Null when the library
/// is empty.
Future<NewPlan?> makePlan(
  PlanRepository repo, {
  required PlanSettings settings,
  required PlanPeriod days,
  required Day shoppingDay,
  required DateTime Function() now,
  String? presetId,
  PlanTargets? targets,
}) async {
  final recipes = await repo.plannerRecipes();
  if (recipes.isEmpty) return null;
  final editor = PlanEditor(
    settings: settings,
    period: days,
    recipes: recipes,
    kept: await repo.keptMeals(days),
    recentMeals: await repo.recentMeals(days.start, settings.noRepeatDays),
    // Planned after the shop, its food is bought now: the first day
    // planned is today then (D-047, D-050).
    shoppingDay: foodBoughtOn(shoppingDay, days.start),
    // No marinade that should have started already (D-051).
    now: now,
    targets: targets,
    home: settings.useHome == UseHome.off ? null : await repo.homeFood(days),
    seed: Random().nextInt(1 << 31),
  );
  return NewPlan(editor: editor, shoppingDay: shoppingDay, presetId: presetId);
}

/// Makes the plan and opens the result screen, or says the library is
/// empty.
Future<void> generateInteractive(
  BuildContext context, {
  required PlanRepository repo,
  required PlanSettings settings,
  required PlanPeriod days,
  required Day shoppingDay,
  required DateTime Function() now,
  String? presetId,
  PlanTargets? targets,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final plan = await makePlan(
    repo,
    settings: settings,
    days: days,
    shoppingDay: shoppingDay,
    now: now,
    presetId: presetId,
    targets: targets,
  );
  if (plan == null) {
    showSnackOn(
      messenger,
      'Add some recipes first: plans are made from your library',
    );
    return;
  }
  if (context.mounted) context.push(Paths.planWeek, extra: plan);
}

/// The daily targets a plan with [settings] aims at (D-109, D-140): the
/// numbers typed in Adjust → Targets "just for planning", else Weight and
/// graphs' (D-102, D-103: the owner's own or worked out), read now rather
/// than from `targetsProvider`, which may have no listener (L-028). Null
/// without any.
Future<PlanTargets?> loadPlanTargets(
  WidgetRef ref,
  PlanSettings settings,
) async {
  if (settings.aim.own case final own?) return own.isEmpty ? null : own;
  return weightGraphTargets(ref);
}

/// The daily targets the Plan tab's days are shown against (D-240): the
/// ones the next "Plan meals" aims at, as [loadPlanTargets] reads them,
/// kept up to date; null without any or while loading.
final dayTargetsProvider = Provider.autoDispose<PlanTargets?>((ref) {
  final presets = ref.watch(presetsProvider).value;
  if (presets == null) return null;
  final own = PlanRepository.startingSettingsOf(presets).aim.own;
  if (own != null) return own.isEmpty ? null : own;
  return planTargetsOf(ref.watch(targetsProvider));
});

/// Weight and graphs' targets (D-102, D-103), as a plan takes them; null
/// without any.
Future<PlanTargets?> weightGraphTargets(WidgetRef ref) async {
  final profile = await ref.read(settingsRepositoryProvider).profile();
  final trend = weightTrend(await ref.read(weightRepositoryProvider).all());
  final t = targetsFor(
    profile,
    kg: trend.isEmpty ? null : trend.last.trend / 1000,
    year: ref.read(clockProvider)().year,
  );
  return planTargetsOf(t);
}

/// Weight and graphs' [t] as a plan's targets; null without any.
PlanTargets? planTargetsOf(Targets? t) {
  if (t == null) return null;
  final p = PlanTargets(
    kcal: t.kcal?.toDouble(),
    protein: t.protein?.toDouble(),
    fat: t.fat?.toDouble(),
    carbs: t.carbs?.toDouble(),
  );
  return p.isEmpty ? null : p;
}

/// What the owner chose in the "Plan meals" sheet.
class _Choice {
  const _Choice(
    this.settings,
    this.days,
    this.shoppingDay,
    this.presetId, {
    this.adjust = false,
  });

  final PlanSettings settings;
  final PlanPeriod days;
  final Day shoppingDay;
  final String? presetId;

  /// Open the settings first.
  final bool adjust;
}

/// The Plan tab's button (shown by `HomeShell`, L-018).
class PlanFab extends ConsumerWidget {
  const PlanFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FloatingActionButton.extended(
      onPressed: () => planMealsInteractive(context, ref),
      icon: const Icon(Icons.auto_awesome),
      label: const Text('Plan meals'),
    );
  }
}

/// The period "Plan meals" fills: the one the Plan tab shows, unless it's
/// over; then the one under way or the next. Null when there's none.
ShoppingPeriod? _periodToPlan(WidgetRef ref, Day today) {
  bool open(ShoppingPeriod? p) => p != null && !p.end.isBefore(today);
  final shown = ref.read(shownPeriodProvider);
  if (open(shown)) return shown;
  final usual = periodShown(ref.read(periodsProvider).value ?? const [], today);
  return open(usual) ? usual : null;
}

/// "Plan meals" (D-040): fills the shown shopping period from today on.
/// With no period to plan, the new-period sheet comes first. Then the
/// sheet: the dates, a preset, Generate (or Adjust the settings first).
Future<void> planMealsInteractive(BuildContext context, WidgetRef ref) async {
  final today = Day.of(ref.read(clockProvider)());
  var period = _periodToPlan(ref, today);
  if (period == null) {
    period = await newPeriodInteractive(
      context,
      repo: ref.read(periodRepositoryProvider),
      today: today,
    );
    if (period == null || !context.mounted) return;
  }
  // The tab shows what's being planned.
  ref.read(pickedPeriodProvider.notifier).pick(period.id);
  final choice = await showAppSheet<_Choice>(
    context,
    scrollControlled: true,
    builder: (ctx) => _PlanSheet(period: period!, today: today),
  );
  if (choice == null || !context.mounted) return;
  if (choice.adjust) {
    context.push(
      Paths.planSettings,
      extra: PlanSettingsArgs(
        settings: choice.settings,
        days: choice.days,
        shoppingDay: choice.shoppingDay,
        today: today,
        presetId: choice.presetId,
      ),
    );
    return;
  }
  final targets = await loadPlanTargets(ref, choice.settings);
  if (!context.mounted) return;
  await generateInteractive(
    context,
    repo: ref.read(planRepositoryProvider),
    settings: choice.settings,
    days: choice.days,
    shoppingDay: choice.shoppingDay,
    now: ref.read(clockProvider),
    presetId: choice.presetId,
    targets: targets,
  );
}

/// What the settings screen starts from.
class PlanSettingsArgs {
  const PlanSettingsArgs({
    required this.settings,
    required this.days,
    required this.shoppingDay,
    required this.today,
    this.presetId,
  });

  final PlanSettings settings;

  /// The days being planned, and their period's shopping day.
  final PlanPeriod days;
  final Day shoppingDay;
  final Day today;

  /// The preset they came from, which "Save to …" updates.
  final String? presetId;
}

class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet({required this.period, required this.today});

  /// As it was when the sheet opened; the sheet follows its changes.
  final ShoppingPeriod period;
  final Day today;

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  /// Null: the first preset (the default, else "Last used").
  String? _presetId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = widget.today;
    // Change dates (below) changes it while the sheet is open.
    final period =
        ref
            .watch(periodsProvider)
            .value
            ?.where((p) => p.id == widget.period.id)
            .firstOrNull ??
        widget.period;
    final days = daysToPlan(period, today);
    final meals =
        ref.watch(calendarProvider((period.start, period.end))).value ??
        const [];
    final presets = ref.watch(presetsProvider).value ?? const <PlanPreset>[];
    final preset =
        presets.where((p) => p.id == _presetId).firstOrNull ??
        presets.firstOrNull;
    final settings = preset == null
        ? const PlanSettings()
        : PlanRepository.settingsOf(preset);
    final range = days ?? period.range;
    final plans =
        ref.watch(plansProvider((range.start, range.end))).value ?? const [];
    TextStyle? mutedStyle() => theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final shop = period.shoppingDay;
    final shopText = shop == today
        ? 'shopping today'
        : '${shop.isBefore(today) ? 'shopped' : 'shopping'} ${shortDay(shop)}';
    _Choice choice({bool adjust = false}) =>
        _Choice(settings, days!, shop, preset?.id, adjust: adjust);

    return SheetScaffold(
      title: 'Plan meals',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(periodRange(range)),
            subtitle: Text(
              days == null
                  ? 'This shopping period is over'
                  : [
                      period.start.isBefore(today)
                          ? '${plural(days.length, 'day')} left'
                          : plural(days.length, 'day'),
                      shopText,
                    ].join(' · '),
            ),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () => changeDatesInteractive(
              context,
              repo: ref.read(periodRepositoryProvider),
              period: period,
              mealDays: [for (final m in meals) m.meal.day],
              today: today,
            ),
          ),
          if (plans.isNotEmpty)
            Text(
              'Generate keeps meals you locked, made or added yourself, and '
              'replaces the rest.',
              style: mutedStyle(),
            ),
          const SectionHeading(
            'Presets',
            info:
                'Saved settings to plan with. Last used holds your last '
                "plan's settings. Press and hold a preset to rename it, "
                'delete it or make it the default.',
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (presets.isEmpty)
                ChoiceChip(
                  label: const Text('Default'),
                  selected: true,
                  onSelected: (_) {},
                )
              else
                for (final p in presets)
                  GestureDetector(
                    onLongPress: () => editPresetInteractive(
                      context,
                      ref.read(planRepositoryProvider),
                      p,
                    ),
                    child: ChoiceChip(
                      avatar: p.isDefault ? const Icon(Icons.star) : null,
                      label: Text(p.name),
                      selected: p.id == preset?.id,
                      onSelected: (_) => setState(() => _presetId = p.id),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: 8),
          Text(describeSettings(settings), style: mutedStyle()),
          const SizedBox(height: 16),
          Row(
            children: [
              // Each takes half the row, so longer words still fit.
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.tune),
                  label: const Text('Settings'),
                  onPressed: days == null
                      ? null
                      : () => Navigator.pop(context, choice(adjust: true)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Generate'),
                  onPressed: days == null
                      ? null
                      : () => Navigator.pop(context, choice()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _PresetChoice { rename, makeDefault, delete }

/// A preset's long-press dialog: Rename, Make default (or not), Delete.
/// The dialog is the confirmation, as for tags (D-031): a snack bar's Undo
/// would show behind the sheet.
Future<void> editPresetInteractive(
  BuildContext context,
  PlanRepository repo,
  PlanPreset preset,
) async {
  unfocus();
  final choice = await showDialog<_PresetChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(preset.name),
      content: Text(
        preset.isDefault
            ? 'New plans start from this preset.'
            : preset.isLastUsed
            ? 'The settings of your last plan. Rename it to keep it as a '
                  'preset of its own.'
            : 'Make it the default to start new plans from it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _PresetChoice.rename),
          child: const Text('Rename'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _PresetChoice.makeDefault),
          child: Text(preset.isDefault ? 'Not default' : 'Make default'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(ctx, _PresetChoice.delete),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _PresetChoice.delete:
      await repo.deletePreset(preset.id);
    case _PresetChoice.makeDefault:
      await repo.setDefaultPreset(preset.isDefault ? null : preset.id);
    case _PresetChoice.rename:
      final name = await askText(
        context,
        title: 'Rename preset',
        hint: 'Name',
        initial: preset.name,
        action: 'Rename',
      );
      if (name == null || name == preset.name || !context.mounted) return;
      if (!await repo.renamePreset(preset.id, name) && context.mounted) {
        await showNameTaken(context, name);
      }
  }
}

/// "There's already a preset called …".
Future<void> showNameTaken(BuildContext context, String name) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('There\'s already a preset called "$name".'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
