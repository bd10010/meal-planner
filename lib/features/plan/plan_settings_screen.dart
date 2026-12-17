import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/planner/planner.dart' show leftoverDays;
import '../../domain/recipes/recipe_enums.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../common/tag_picker.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_providers.dart';
import 'plan_week.dart';

/// Tag kinds that can be left out of a plan, or out of one day.
const _tagKinds = [
  TagKind.cuisine,
  TagKind.method,
  TagKind.diet,
  TagKind.custom,
];

Set<T> _toggled<T>(Set<T> set, T value) =>
    set.contains(value) ? ({...set}..remove(value)) : {...set, value};

/// The time limits' choices, in minutes (D-057).
const _timeChoices = [10, 15, 20, 30, 45, 60, 90];

/// The plan wizard (D-009, D-030, D-046, D-057): everything a plan is
/// generated from. Its options apply to every day, unless "Set each day on
/// its own" is on: then each day of the plan is listed by date, to set on
/// its own. Changes are for this plan only, unless saved to a preset from
/// the ⋮ menu (presets keep the "every Monday" rules, never a single
/// date's or Must include). Generate makes the plan; back leaves without
/// one.
class PlanSettingsScreen extends ConsumerStatefulWidget {
  const PlanSettingsScreen({super.key, required this.args});

  /// Null if Android restarted the app on this page.
  final PlanSettingsArgs? args;

  @override
  ConsumerState<PlanSettingsScreen> createState() => _PlanSettingsScreenState();
}

class _PlanSettingsScreenState extends ConsumerState<PlanSettingsScreen> {
  late PlanSettings _s;
  String? _presetId;
  bool _busy = false;

  static const _repeatDays = [0, 7, 10, 14];

  @override
  void initState() {
    super.initState();
    final a = widget.args;
    _s = a?.settings ?? const PlanSettings();
    _presetId = a?.presetId;
  }

  void _set(PlanSettings s) => setState(() => _s = s);

  Future<void> _generate(PlanSettingsArgs args) async {
    setState(() => _busy = true);
    await generateInteractive(
      context,
      repo: ref.read(planRepositoryProvider),
      settings: _s,
      days: args.days,
      shoppingDay: args.shoppingDay,
      now: ref.read(clockProvider),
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

  /// Variety's "Custom…": any number of days, 1 to 60.
  Future<void> _askRepeatDays() async {
    final text = await askText(
      context,
      title: "Don't plan a recipe again within",
      hint: 'Days',
      initial: _repeatDays.contains(_s.noRepeatDays)
          ? ''
          : '${_s.noRepeatDays}',
      action: 'Set',
      keyboardType: TextInputType.number,
      suffix: 'days',
    );
    final days = int.tryParse(text ?? '');
    if (days == null || days < 1 || !mounted) return;
    _set(_s.copyWith(noRepeatDays: days.clamp(1, 60)));
  }

  void _setTime(_Time kind, int? minutes) => _set(switch (kind) {
    _Time.total => _s.copyWith(maxMinutes: () => minutes),
    _Time.prep => _s.copyWith(maxPrepMinutes: () => minutes),
    _Time.cook => _s.copyWith(maxCookMinutes: () => minutes),
  });

  /// Must include and Leave out never hold the same recipe.
  void _include(String id) => _set(
    _s.copyWith(
      includedRecipeIds: {..._s.includedRecipeIds, id},
      excludedRecipeIds: {..._s.excludedRecipeIds}..remove(id),
    ),
  );

  void _exclude(String id) => _set(
    _s.copyWith(
      excludedRecipeIds: {..._s.excludedRecipeIds, id},
      includedRecipeIds: {..._s.includedRecipeIds}..remove(id),
    ),
  );

  void _openDay(Day day) => showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (ctx) => _DaySheet(day: day, settings: () => _s, onChanged: _set),
  );

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    if (args == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Plan meals again from the Plan tab.')),
      );
    }
    final today = args.today;
    final theme = Theme.of(context);
    final presets = ref.watch(presetsProvider).value ?? const <PlanPreset>[];
    final preset = presets
        .where((p) => p.id == _presetId && !p.isLastUsed)
        .firstOrNull;
    final tagNames = {
      for (final t in ref.watch(tagsProvider).value ?? const <Tag>[])
        // Cuisines are names ("no Indian"); the rest read lower case
        // ("no oven").
        t.id: t.kind == TagKind.cuisine ? t.name : t.name.toLowerCase(),
    };
    final s = _s;
    final target = s.leftovers.targetFor(s.meals);
    final muted = theme.colorScheme.onSurfaceVariant;
    final customRepeat = _repeatDays.contains(s.noRepeatDays)
        ? null
        : s.noRepeatDays;
    final hasDayRules = s.days.isNotEmpty || s.dates.isNotEmpty;

    Widget heading(String text, [String? help]) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleSmall),
          if (help != null)
            Text(
              help,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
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
            [
              '${plural(args.days.length, 'day')}: ${periodRange(args.days)}.',
              preset == null
                  ? 'For this plan only, unless you save them as a preset (⋮).'
                  : 'From ${preset.name}. Changes are for this plan only, '
                        'unless you save them (⋮).',
            ].join(' '),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          heading(
            'Meals',
            s.perDay ? 'Every day, unless a day below says otherwise.' : null,
          ),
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
            child: Text(switch ((s.leftovers, target)) {
              (LeftoverRule.off, _) =>
                s.perDay
                    ? 'Every meal is cooked fresh, unless a day below asks '
                          'for leftovers.'
                    : 'Every meal is cooked fresh.',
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
            }, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ),
          heading('Time', 'A recipe with no time given always fits.'),
          _TimeRows(values: s.limits, onChanged: _setTime),
          heading('Effort'),
          chips([
            ChoiceChip(
              label: const Text('Any'),
              selected: s.maxEffort == null || s.maxEffort == Effort.hard,
              onSelected: (_) => _set(s.copyWith(maxEffort: () => null)),
            ),
            for (final e in [Effort.easy, Effort.medium])
              ChoiceChip(
                label: Text(effortLimit(e)),
                selected: s.maxEffort == e,
                onSelected: (_) => _set(s.copyWith(maxEffort: () => e)),
              ),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Set each day on its own'),
            subtitle: Text(
              s.perDay
                  ? 'Tap a day for its own meals, time, leftovers and what '
                        'to leave out'
                  : hasDayRules
                  ? 'Every day as above; days set on their own are kept '
                        'for when this is on'
                  : 'Every day as above',
            ),
            value: s.perDay,
            onChanged: (v) => _set(s.copyWith(perDay: v)),
          ),
          if (s.perDay)
            for (final day in args.days.days)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(dayHeading(day, today)),
                subtitle: Text(describeDay(s, day, tagNames: tagNames)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openDay(day),
              ),
          heading('Must include', 'Each planned once, on a meal it fits.'),
          _RecipeChips(
            ids: s.includedRecipeIds,
            pickTitle: 'Must include a recipe',
            onAdded: _include,
            onRemoved: (id) => _set(
              s.copyWith(
                includedRecipeIds: {...s.includedRecipeIds}..remove(id),
              ),
            ),
          ),
          heading('Leave out'),
          _RecipeChips(
            ids: s.excludedRecipeIds,
            pickTitle: 'Leave out a recipe',
            onAdded: _exclude,
            onRemoved: (id) => _set(
              s.copyWith(
                excludedRecipeIds: {...s.excludedRecipeIds}..remove(id),
              ),
            ),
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
            for (final days in [..._repeatDays, ?customRepeat])
              ChoiceChip(
                label: Text(days == 0 ? 'Any time' : plural(days, 'day')),
                selected: s.noRepeatDays == days,
                onSelected: (_) => _set(s.copyWith(noRepeatDays: days)),
              ),
            ActionChip(
              avatar: const Icon(Icons.edit),
              label: const Text('Custom…'),
              onPressed: _askRepeatDays,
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
            onPressed: _busy ? null : () => _generate(args),
          ),
        ),
      ),
    );
  }
}

/// One date's options (D-046): its meals, which of them are leftovers,
/// time and effort limits, tags left out, and "Every Monday", which makes
/// them the weekday's rule (kept in presets) instead of the date's.
class _DaySheet extends StatefulWidget {
  const _DaySheet({
    required this.day,
    required this.settings,
    required this.onChanged,
  });

  final Day day;

  /// The screen's current settings (they change while the sheet is open).
  final PlanSettings Function() settings;
  final ValueChanged<PlanSettings> onChanged;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  /// The weekday's rule when the sheet opened. With "Every Monday" off it
  /// stays as it was, so switching it on and off again changes no other
  /// Monday.
  late final DayRule? _weekdayBefore;

  /// What the sheet shows, and where it goes: the weekday's rule while
  /// [_every] is on, else the date's.
  late DayRule _rule;
  late bool _every;

  int get _weekday => widget.day.weekday;

  @override
  void initState() {
    super.initState();
    final s = widget.settings();
    _weekdayBefore = s.days[_weekday];
    _rule = s.ruleFor(widget.day);
    // On only while the date has no rule of its own and its weekday has.
    _every = followsWeekday(s, widget.day);
  }

  /// Puts [_rule] where [_every] says. A plain weekday rule is dropped; a
  /// plain date rule stays only to override its weekday's ("this Monday as
  /// usual", D-046).
  void _apply() {
    final s = widget.settings();
    final days = {...s.days};
    final dates = {...s.dates};
    final day = widget.day;
    if (_every) {
      if (_rule.isPlain) {
        days.remove(_weekday);
      } else {
        days[_weekday] = _rule;
      }
      dates.remove(day);
    } else {
      final before = _weekdayBefore;
      if (before == null) {
        days.remove(_weekday);
      } else {
        days[_weekday] = before;
      }
      if (_rule.isPlain && before == null) {
        dates.remove(day);
      } else {
        dates[day] = _rule;
      }
    }
    widget.onChanged(s.copyWith(days: days, dates: dates));
    setState(() {});
  }

  void _change(DayRule rule) {
    _rule = rule;
    _apply();
  }

  /// Picks or drops [meal] for the day. The plan's own meals again mean
  /// "as the plan", so a later change to them reaches this day too.
  void _toggleMeal(MealSlot meal, Set<MealSlot> planMeals) {
    final meals = _toggled(_rule.meals ?? planMeals, meal);
    final same =
        meals.length == planMeals.length && meals.containsAll(planMeals);
    _change(
      _rule.copyWith(
        meals: () => same ? null : meals,
        leftovers: _rule.leftovers.intersection(meals),
      ),
    );
  }

  /// Picking the plan's own limit means "as the plan" (null), so a later
  /// change to the plan reaches this day; "Any time" under a plan limit is
  /// [DayRule.anyTime].
  void _setTime(_Time kind, int? minutes, TimeLimits plan) {
    final planned = switch (kind) {
      _Time.total => plan.total,
      _Time.prep => plan.prep,
      _Time.cook => plan.cook,
    };
    final own = minutes == planned ? null : minutes ?? DayRule.anyTime;
    _change(switch (kind) {
      _Time.total => _rule.copyWith(maxMinutes: () => own),
      _Time.prep => _rule.copyWith(maxPrepMinutes: () => own),
      _Time.cook => _rule.copyWith(maxCookMinutes: () => own),
    });
  }

  /// The same for effort: "Any" under a plan limit is [Effort.hard].
  void _setEffort(Effort? effort, Effort? plan) => _change(
    _rule.copyWith(
      maxEffort: () => effort == plan ? null : effort ?? Effort.hard,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final plan = widget.settings();
    final planMeals = plan.meals;
    final planEffort = plan.maxEffort == Effort.hard ? null : plan.maxEffort;
    final effort = _rule.effortWith(planEffort);
    final meals = _rule.meals ?? planMeals;
    final weekday = weekdayName(_weekday);
    Widget label(String text, [String? help]) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleSmall),
          if (help != null)
            Text(
              help,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
        ],
      ),
    );
    Widget chips(List<Widget> children) =>
        Wrap(spacing: 8, runSpacing: 8, children: children);
    final leftoverMeals = [
      for (final m in [MealSlot.lunch, MealSlot.dinner])
        if (meals.contains(m)) m,
    ];

    return SheetScaffold(
      title: shortDay(widget.day),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label('Meals'),
          chips([
            for (final m in MealSlot.values)
              FilterChip(
                label: Text(m.label),
                selected: meals.contains(m),
                onSelected: (_) => _toggleMeal(m, planMeals),
              ),
          ]),
          if (meals.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Nothing planned this day.',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            )
          else ...[
            if (leftoverMeals.isNotEmpty) ...[
              label(
                'Leftovers',
                'A lunch or dinner up to $leftoverDays days before is cooked '
                    'for more.',
              ),
              chips([
                for (final m in leftoverMeals)
                  FilterChip(
                    label: Text('${m.label} from leftovers'),
                    selected: _rule.leftovers.contains(m),
                    onSelected: (_) => _change(
                      _rule.copyWith(leftovers: _toggled(_rule.leftovers, m)),
                    ),
                  ),
              ]),
            ],
            label('Time'),
            _TimeRows(
              values: _rule.limitsWith(plan.limits),
              onChanged: (kind, m) => _setTime(kind, m, plan.limits),
            ),
            label('Effort'),
            chips([
              ChoiceChip(
                label: const Text('Any'),
                selected: effort == null,
                onSelected: (_) => _setEffort(null, planEffort),
              ),
              for (final e in [Effort.easy, Effort.medium])
                ChoiceChip(
                  label: Text(effortLimit(e)),
                  selected: effort == e,
                  onSelected: (_) => _setEffort(e, planEffort),
                ),
            ]),
            label('Leave out', 'On top of what the whole plan leaves out.'),
            chips([
              for (final kind in _tagKinds)
                _TagKindChip(
                  kind: kind,
                  excluded: _rule.excludedTagIds,
                  onToggle: (tag) => _change(
                    _rule.copyWith(
                      excludedTagIds: _toggled(_rule.excludedTagIds, tag.id),
                    ),
                  ),
                ),
            ]),
          ],
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Every $weekday'),
            subtitle: Text(
              _every
                  ? 'Every $weekday you plan, and in presets you save'
                  : 'Only ${shortDay(widget.day)}',
            ),
            value: _every,
            onChanged: (v) {
              _every = v;
              _apply();
            },
          ),
        ],
      ),
    );
  }
}

/// A time limit's choice in words: "Any time", "Up to 30 min".
String _timeText(int? minutes) =>
    minutes == null ? 'Any time' : 'Up to ${formatMinutes(minutes)}';

enum _Time {
  total('Total'),
  prep('Prep'),
  cook('Cook');

  const _Time(this.label);
  final String label;
}

/// The three time limits (D-057), a row each: Total, Prep and Cook, with a
/// menu of choices. [values]: what applies (null: any time). [onChanged]
/// gets the row and the minutes picked (null: any time).
class _TimeRows extends StatelessWidget {
  const _TimeRows({required this.values, required this.onChanged});

  final TimeLimits values;
  final void Function(_Time kind, int? minutes) onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget row(_Time kind, int? value) => PopupMenuButton<int>(
      tooltip: '${kind.label} time',
      // 0 stands for "Any time": a menu item with no value cancels.
      initialValue: value ?? 0,
      onSelected: (m) => onChanged(kind, m == 0 ? null : m),
      itemBuilder: (context) => [
        for (final m in [0, ..._timeChoices])
          PopupMenuItem(value: m, child: Text(_timeText(m == 0 ? null : m))),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(child: Text(kind.label, style: theme.textTheme.bodyLarge)),
            Text(
              _timeText(value),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: value == null ? muted : theme.colorScheme.primary,
              ),
            ),
            Icon(Icons.arrow_drop_down, color: muted),
          ],
        ),
      ),
    );
    return Column(
      children: [
        row(_Time.total, values.total),
        row(_Time.prep, values.prep),
        row(_Time.cook, values.cook),
      ],
    );
  }
}

/// Recipes chosen by name (Must include, Leave out), with "Recipe…" to add
/// one.
class _RecipeChips extends ConsumerWidget {
  const _RecipeChips({
    required this.ids,
    required this.pickTitle,
    required this.onAdded,
    required this.onRemoved,
  });

  final Set<String> ids;

  /// The recipe picker's title: "Leave out a recipe".
  final String pickTitle;
  final ValueChanged<String> onAdded;
  final ValueChanged<String> onRemoved;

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
            InputChip(label: Text(title), onDeleted: () => onRemoved(id)),
        ActionChip(
          avatar: const Icon(Icons.add),
          label: const Text('Recipe…'),
          // Two of these on the screen: which list it adds to.
          tooltip: pickTitle,
          onPressed: () async {
            final card = await pickRecipe(context, title: pickTitle);
            if (card != null) onAdded(card.id);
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
