import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_editor.dart';
import '../../domain/planner/plan_settings.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'plan_format.dart';
import 'plan_providers.dart';

/// Which days a new plan covers, relative to the shopping day.
enum PlanWeek {
  rest('Rest of this week'),
  next('Next week');

  const PlanWeek(this.label);
  final String label;

  /// [rest]: today to the next shopping day; [next]: the week after it.
  PlanPeriod period(Day today, int shoppingDay) => switch (this) {
    rest => currentPeriod(today, shoppingDay),
    next => nextPeriod(today, shoppingDay),
  };
}

/// A proposed plan on its way to the result screen.
class NewPlan {
  const NewPlan({
    required this.editor,
    required this.week,
    required this.shoppingDay,
    this.presetId,
  });

  final PlanEditor editor;
  final PlanWeek week;

  /// Saved with the plan: the day before it starts, or today for the rest
  /// of this week.
  final Day shoppingDay;
  final String? presetId;
}

/// Plans [week] from the library with [settings]. Null when the library
/// is empty.
Future<NewPlan?> makePlan(
  PlanRepository repo, {
  required PlanSettings settings,
  required PlanWeek week,
  required Day today,
  String? presetId,
}) async {
  final recipes = await repo.plannerRecipes();
  if (recipes.isEmpty) return null;
  final period = week.period(today, settings.shoppingDay);
  final editor = PlanEditor(
    settings: settings,
    period: period,
    recipes: recipes,
    kept: await repo.keptMeals(period),
    recentMeals: await repo.recentMeals(period.start, settings.noRepeatDays),
    seed: Random().nextInt(1 << 31),
  );
  final before = period.start.add(-1);
  return NewPlan(
    editor: editor,
    week: week,
    shoppingDay: before.isBefore(today) ? today : before,
    presetId: presetId,
  );
}

/// Makes the plan and opens the result screen, or says the library is
/// empty.
Future<void> generateInteractive(
  BuildContext context, {
  required PlanRepository repo,
  required PlanSettings settings,
  required PlanWeek week,
  required Day today,
  String? presetId,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final plan = await makePlan(
    repo,
    settings: settings,
    week: week,
    today: today,
    presetId: presetId,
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

/// What the owner chose in the "Plan a week" sheet.
class _Choice {
  const _Choice(this.settings, this.week, this.presetId, {this.adjust = false});

  final PlanSettings settings;
  final PlanWeek week;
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
      onPressed: () => planWeekInteractive(context, ref),
      icon: const Icon(Icons.auto_awesome),
      label: const Text('Plan a week'),
    );
  }
}

/// "Plan a week": which days and which preset, then Generate (or Adjust
/// the settings first).
Future<void> planWeekInteractive(BuildContext context, WidgetRef ref) async {
  final today = Day.of(ref.read(clockProvider)());
  final choice = await showAppSheet<_Choice>(
    context,
    scrollControlled: true,
    builder: (ctx) => _PlanSheet(today: today),
  );
  if (choice == null || !context.mounted) return;
  if (choice.adjust) {
    context.push(
      Paths.planSettings,
      extra: PlanSettingsArgs(
        settings: choice.settings,
        week: choice.week,
        today: today,
        presetId: choice.presetId,
      ),
    );
    return;
  }
  await generateInteractive(
    context,
    repo: ref.read(planRepositoryProvider),
    settings: choice.settings,
    week: choice.week,
    today: today,
    presetId: choice.presetId,
  );
}

/// What the settings screen starts from.
class PlanSettingsArgs {
  const PlanSettingsArgs({
    required this.settings,
    required this.week,
    required this.today,
    this.presetId,
  });

  final PlanSettings settings;
  final PlanWeek week;
  final Day today;

  /// The preset they came from, which "Save to …" updates.
  final String? presetId;
}

class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet({required this.today});

  final Day today;

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  /// Null: the first preset (the default, else "Last used").
  String? _presetId;
  PlanWeek? _week;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = widget.today;
    final presets = ref.watch(presetsProvider).value ?? const <PlanPreset>[];
    final preset =
        presets.where((p) => p.id == _presetId).firstOrNull ??
        presets.firstOrNull;
    final settings = preset == null
        ? const PlanSettings()
        : PlanRepository.settingsOf(preset);
    final plans =
        ref.watch(plansProvider((today, today.add(13)))).value ?? const [];
    bool planned(PlanPeriod p) => plans.any(
      (x) => !x.endDay.isBefore(p.start) && !x.startDay.isAfter(p.end),
    );
    final rest = PlanWeek.rest.period(today, settings.shoppingDay);
    final week =
        _week ??
        (rest.length > 1 && !planned(rest) ? PlanWeek.rest : PlanWeek.next);
    final period = week.period(today, settings.shoppingDay);
    TextStyle? mutedStyle() => theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return SheetScaffold(
      title: 'Plan a week',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Days', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in PlanWeek.values)
                ChoiceChip(
                  label: Text(
                    '${w.label} · '
                    '${periodRange(w.period(today, settings.shoppingDay))}',
                  ),
                  selected: w == week,
                  onSelected: (_) => setState(() => _week = w),
                ),
            ],
          ),
          if (planned(period)) ...[
            const SizedBox(height: 8),
            Text(
              'Already planned. Meals you locked, made or added yourself '
              'stay; the others are planned again.',
              style: mutedStyle(),
            ),
          ],
          const SizedBox(height: 16),
          Text('Settings', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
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
          if (presets.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Press and hold a preset to rename it, delete it or make it '
              'the default.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.tune),
                label: const Text('Adjust'),
                onPressed: () => Navigator.pop(
                  context,
                  _Choice(settings, week, preset?.id, adjust: true),
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Generate'),
                onPressed: () =>
                    Navigator.pop(context, _Choice(settings, week, preset?.id)),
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
