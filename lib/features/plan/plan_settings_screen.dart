import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../common/tag_picker.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_providers.dart';
import 'plan_week.dart';

/// The plan wizard (D-009, D-030): everything a plan is generated from.
/// Changes are for this plan only, unless saved to a preset from the ⋮
/// menu. Generate makes the plan; back leaves without one.
class PlanSettingsScreen extends ConsumerStatefulWidget {
  const PlanSettingsScreen({super.key, required this.args});

  /// Null if Android restarted the app on this page.
  final PlanSettingsArgs? args;

  @override
  ConsumerState<PlanSettingsScreen> createState() => _PlanSettingsScreenState();
}

class _PlanSettingsScreenState extends ConsumerState<PlanSettingsScreen> {
  late PlanSettings _s;
  late PlanWeek _week;
  String? _presetId;
  bool _busy = false;

  static const _minutes = [15, 30, 45, 60];
  static const _repeatDays = [0, 7, 10, 14];
  static const _tagKinds = [
    TagKind.cuisine,
    TagKind.method,
    TagKind.diet,
    TagKind.custom,
  ];

  @override
  void initState() {
    super.initState();
    final a = widget.args;
    _s = a?.settings ?? const PlanSettings();
    _week = a?.week ?? PlanWeek.next;
    _presetId = a?.presetId;
  }

  void _set(PlanSettings s) => setState(() => _s = s);

  /// Whether weekday [d] is planned at all.
  static bool _isPlanned(PlanSettings s, int d) =>
      s.days[d]?.meals?.isEmpty != true;

  Set<T> _toggled<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  Future<void> _generate(Day today) async {
    setState(() => _busy = true);
    await generateInteractive(
      context,
      repo: ref.read(planRepositoryProvider),
      settings: _s,
      week: _week,
      today: today,
      presetId: _presetId,
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _saveAsNew() async {
    final repo = ref.read(planRepositoryProvider);
    final name = await askText(
      context,
      title: 'Save as a preset',
      hint: 'Name, e.g. Exam week',
      action: 'Save',
    );
    if (name == null || !mounted) return;
    final preset = await repo.addPreset(name, _s);
    if (!mounted) return;
    if (preset == null) {
      await showNameTaken(context, name);
      return;
    }
    setState(() => _presetId = preset.id);
    showSnack(context, 'Saved as ${preset.name}');
  }

  Future<void> _saveTo(PlanPreset preset) async {
    await ref.read(planRepositoryProvider).updatePreset(preset.id, _s);
    if (mounted) showSnack(context, 'Saved to ${preset.name}');
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    if (args == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Plan the week again from the Plan tab.'),
        ),
      );
    }
    final today = args.today;
    final theme = Theme.of(context);
    final presets = ref.watch(presetsProvider).value ?? const <PlanPreset>[];
    final preset = presets
        .where((p) => p.id == _presetId && !p.isLastUsed)
        .firstOrNull;
    final s = _s;
    final target = s.leftovers.targetFor(s.meals);

    Widget heading(String text, [String? help]) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleSmall),
          if (help != null)
            Text(
              help,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
    Widget chips(List<Widget> children) =>
        Wrap(spacing: 8, runSpacing: 8, children: children);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan settings'),
        actions: [
          PopupMenuButton<void Function()>(
            tooltip: 'Save as a preset',
            onSelected: (run) => run(),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _saveAsNew,
                child: const Text('Save as a new preset…'),
              ),
              if (preset != null)
                PopupMenuItem(
                  value: () => _saveTo(preset),
                  child: Text('Save to ${preset.name}'),
                ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            preset == null
                ? 'For this plan only, unless you save them as a preset (⋮).'
                : 'From ${preset.name}. Changes are for this plan only, '
                      'unless you save them (⋮).',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          heading('Days'),
          chips([
            for (final w in PlanWeek.values)
              ChoiceChip(
                label: Text(
                  '${w.label} · ${periodRange(w.period(today, s.shoppingDay))}',
                ),
                selected: w == _week,
                onSelected: (_) => setState(() => _week = w),
              ),
          ]),
          heading('Shopping day', 'A plan covers the days after it.'),
          chips([
            for (var d = 1; d <= 7; d++)
              ChoiceChip(
                label: Text(shortWeekday(d)),
                selected: s.shoppingDay == d,
                onSelected: (_) => _set(s.copyWith(shoppingDay: d)),
              ),
          ]),
          heading('Meals'),
          chips([
            for (final m in MealSlot.values)
              FilterChip(
                label: Text(m.label),
                selected: s.meals.contains(m),
                // At least one meal stays planned.
                onSelected: s.meals.length == 1 && s.meals.contains(m)
                    ? null
                    : (_) => _set(s.copyWith(meals: _toggled(s.meals, m))),
              ),
          ]),
          heading('Days of the week'),
          chips([
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(shortWeekday(d)),
                selected: _isPlanned(s, d),
                // At least one day stays planned.
                onSelected:
                    _isPlanned(s, d) &&
                        [
                              for (var w = 1; w <= 7; w++)
                                if (_isPlanned(s, w)) w,
                            ].length ==
                            1
                    ? null
                    : (_) => _set(
                        _changeDay(
                          s,
                          d,
                          (r) => r.copyWith(
                            meals: () => _isPlanned(s, d) ? const {} : null,
                          ),
                        ),
                      ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text('People', style: theme.textTheme.titleSmall),
                ),
                IconButton(
                  tooltip: 'Fewer people',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: s.people > 1
                      ? () => _set(s.copyWith(people: s.people - 1))
                      : null,
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${s.people}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'More people',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: s.people < 99
                      ? () => _set(s.copyWith(people: s.people + 1))
                      : null,
                ),
              ],
            ),
          ),
          heading(
            'Leftovers',
            'Cook dinner for twice as many and eat it again the next day.',
          ),
          chips([
            for (final rule in LeftoverRule.values)
              ChoiceChip(
                label: Text(rule.label),
                selected: s.leftovers == rule,
                onSelected: (_) => _set(s.copyWith(leftovers: rule)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              switch ((s.leftovers, target)) {
                (LeftoverRule.off, _) => 'Every meal is cooked fresh.',
                (_, null) =>
                  'Plan ${s.leftovers == LeftoverRule.nextDayLunch ? 'lunches' : 'dinners'} '
                      'to use this.',
                (LeftoverRule.auto, final t?) =>
                  "Automatic: the next day's lunch when lunches are planned, "
                      "else the next day's dinner. Now: the next day's "
                      '${t.label.toLowerCase()}.',
                (_, final t?) =>
                  "Dinner's extra servings become the next day's "
                      '${t.label.toLowerCase()}.',
              },
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          heading('Busy days', 'Quick or easy meals on some days.'),
          for (var d = 1; d <= 7; d++)
            if (_isPlanned(s, d))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(weekdayName(d)),
                subtitle: Text(_limitText(s, d)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showAppSheet<void>(
                  context,
                  scrollControlled: true,
                  builder: (ctx) => _DayLimitSheet(
                    weekday: d,
                    settings: () => _s,
                    onChanged: _set,
                    minutes: _minutes,
                  ),
                ),
              ),
          heading('Leave out'),
          _ExcludedRecipes(
            ids: s.excludedRecipeIds,
            onChanged: (ids) => _set(s.copyWith(excludedRecipeIds: ids)),
          ),
          const SizedBox(height: 8),
          chips([
            for (final kind in _tagKinds)
              _TagKindChip(
                kind: kind,
                excluded: s.excludedTagIds,
                onToggle: (tag) => _set(
                  _s.copyWith(
                    excludedTagIds: _toggled(_s.excludedTagIds, tag.id),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          chips([
            for (final word in s.excludedIngredients)
              InputChip(
                label: Text(word),
                onDeleted: () => _set(
                  s.copyWith(
                    excludedIngredients: [
                      for (final w in s.excludedIngredients)
                        if (w != word) w,
                    ],
                  ),
                ),
              ),
            ActionChip(
              avatar: const Icon(Icons.add),
              label: const Text('Ingredient…'),
              onPressed: () async {
                final word = await askText(
                  context,
                  title: 'Leave out an ingredient',
                  hint: 'e.g. mushrooms',
                );
                if (word == null) return;
                final clean = word.toLowerCase();
                if (_s.excludedIngredients.contains(clean)) return;
                _set(
                  _s.copyWith(
                    excludedIngredients: [..._s.excludedIngredients, clean],
                  ),
                );
              },
            ),
          ]),
          heading('Variety', "Don't plan a recipe again within"),
          chips([
            for (final days in _repeatDays)
              ChoiceChip(
                label: Text(days == 0 ? 'Any time' : '$days days'),
                selected: s.noRepeatDays == days,
                onSelected: (_) => _set(s.copyWith(noRepeatDays: days)),
              ),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Favorites come up more often'),
            subtitle: const Text('Well-rated recipes too'),
            value: s.favoritesFirst,
            onChanged: (v) => _set(s.copyWith(favoritesFirst: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Recipes that need prep ahead'),
            subtitle: const Text('Marinating, thawing, soaking'),
            value: s.allowAdvancePrep,
            onChanged: (v) => _set(s.copyWith(allowAdvancePrep: v)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton.icon(
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Generate'),
            onPressed: _busy ? null : () => _generate(today),
          ),
        ),
      ),
    );
  }

  static String _limitText(PlanSettings s, int weekday) {
    final minutes = s.days[weekday]?.maxMinutes;
    final effort = s.days[weekday]?.maxEffort;
    if (minutes == null && effort == null) return 'No limit';
    return [
      if (minutes != null) 'Up to ${formatMinutes(minutes)}',
      if (effort != null) _effortText(effort),
    ].join(' · ');
  }

  static String _effortText(Effort e) =>
      e == Effort.easy ? 'Easy only' : 'Up to ${e.label.toLowerCase()}';
}

/// [s] with weekday [d]'s rule changed by [how]; a rule that no longer
/// changes anything is dropped.
PlanSettings _changeDay(PlanSettings s, int d, DayRule Function(DayRule) how) {
  final rule = how(s.days[d] ?? const DayRule());
  final days = {...s.days};
  if (rule.isPlain) {
    days.remove(d);
  } else {
    days[d] = rule;
  }
  return s.copyWith(days: days);
}

/// One weekday's time and effort limits.
class _DayLimitSheet extends StatefulWidget {
  const _DayLimitSheet({
    required this.weekday,
    required this.settings,
    required this.onChanged,
    required this.minutes,
  });

  final int weekday;

  /// The screen's current settings (they change while the sheet is open).
  final PlanSettings Function() settings;
  final ValueChanged<PlanSettings> onChanged;
  final List<int> minutes;

  @override
  State<_DayLimitSheet> createState() => _DayLimitSheetState();
}

class _DayLimitSheetState extends State<_DayLimitSheet> {
  void _update(PlanSettings s) {
    widget.onChanged(s);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings();
    final d = widget.weekday;
    final theme = Theme.of(context);
    final minutes = s.days[d]?.maxMinutes;
    final effort = s.days[d]?.maxEffort;
    void change(DayRule Function(DayRule) how) =>
        _update(_changeDay(s, d, how));

    return SheetScaffold(
      title: weekdayName(d),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ready in', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Any time'),
                selected: minutes == null,
                onSelected: (_) =>
                    change((r) => r.copyWith(maxMinutes: () => null)),
              ),
              for (final m in widget.minutes)
                ChoiceChip(
                  label: Text('Up to ${formatMinutes(m)}'),
                  selected: minutes == m,
                  onSelected: (_) =>
                      change((r) => r.copyWith(maxMinutes: () => m)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Effort', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Any'),
                selected: effort == null,
                onSelected: (_) =>
                    change((r) => r.copyWith(maxEffort: () => null)),
              ),
              for (final e in [Effort.easy, Effort.medium])
                ChoiceChip(
                  label: Text(_PlanSettingsScreenState._effortText(e)),
                  selected: effort == e,
                  onSelected: (_) =>
                      change((r) => r.copyWith(maxEffort: () => e)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Recipes without a time or effort can still be picked.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Recipes left out of the plan, by name, with "Recipe…" to add one.
class _ExcludedRecipes extends ConsumerWidget {
  const _ExcludedRecipes({required this.ids, required this.onChanged});

  final Set<String> ids;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = {
      for (final c in ref.watch(recipeSearchProvider('')).value ?? const [])
        c.id: c.title,
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final id in ids)
          if (titles[id] case final title?)
            InputChip(
              label: Text(title),
              onDeleted: () => onChanged({...ids}..remove(id)),
            ),
        ActionChip(
          avatar: const Icon(Icons.add),
          label: const Text('Recipe…'),
          onPressed: () async {
            final card = await pickRecipe(context, title: 'Leave out a recipe');
            if (card != null) onChanged({...ids, card.id});
          },
        ),
      ],
    );
  }
}

/// "Cuisine · 2": opens the tags of one kind, to leave some out.
class _TagKindChip extends ConsumerWidget {
  const _TagKindChip({
    required this.kind,
    required this.excluded,
    required this.onToggle,
  });

  final TagKind kind;
  final Set<String> excluded;
  final void Function(Tag tag) onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = ref.watch(tagsProvider).value ?? const <Tag>[];
    final count = tags
        .where((t) => t.kind == kind && excluded.contains(t.id))
        .length;
    // The sheet asks again after each tap, so it reads the latest choice.
    final current = excluded;
    return FilterChip(
      label: Text(count == 0 ? kind.label : '${kind.label} · $count'),
      selected: count > 0,
      showCheckmark: false,
      onSelected: (_) {
        final chosen = {...current};
        showTagPicker(
          context,
          kind: kind,
          title: 'Leave out: ${kind.label.toLowerCase()}',
          isSelected: (t) => chosen.contains(t.id),
          onToggle: (t) {
            chosen.contains(t.id) ? chosen.remove(t.id) : chosen.add(t.id);
            onToggle(t);
          },
        );
      },
    );
  }
}
