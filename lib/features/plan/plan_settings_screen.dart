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
import '../weight/weight_providers.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_providers.dart';
import 'plan_targets_sheet.dart';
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

/// The plan wizard (D-009, D-030, D-046, D-057, D-062, D-110): everything a
/// plan is generated from. At the top, "All days at once" or "Each day on
/// its own": the first shows a row for each meal (ticked when planned; tap
/// it to set that meal on every day: its dishes, people, leftovers, time,
/// effort, Must include and Leave out), then what every meal starts from;
/// the second lists each day of the plan by date, to set its meals on
/// their own. Never both. Leftovers, Variety and the two
/// switches below are for the whole plan either way. Changes are for this
/// plan only, unless saved to a preset from the ⋮ menu (presets keep the
/// "every Monday" rules, never a single date's or the plan's Must
/// include). Generate makes the plan; back leaves without one.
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
    final targets = await loadPlanTargets(ref, _s);
    if (!mounted) return;
    await generateInteractive(
      context,
      repo: ref.read(planRepositoryProvider),
      settings: _s,
      days: args.days,
      shoppingDay: args.shoppingDay,
      now: ref.read(clockProvider),
      presetId: _presetId,
      targets: targets,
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
  void _setIncludes(Set<String> ids) => _set(
    _s.copyWith(
      includedRecipeIds: ids,
      excludedRecipeIds: {..._s.excludedRecipeIds}..removeAll(ids),
    ),
  );

  void _setLeaveOut(LeaveOut l) => _set(
    _s
        .withLeaveOut(l)
        .copyWith(
          includedRecipeIds: {..._s.includedRecipeIds}..removeAll(l.recipeIds),
        ),
  );

  /// Every day's [slot] (D-110).
  void _openMeal(MealSlot slot) => showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (ctx) => _MealSheet(
      slot: slot,
      title: 'Every ${slot.label.toLowerCase()}',
      rule: () => _s.mealRules[slot] ?? const MealRule(),
      above: () => _s.planAsk,
      includeHelp: 'Planned once, on a ${slot.label.toLowerCase()}.',
      usualLeftovers: _leftoversHelp(_s.leftovers, _s.meals),
      onChanged: (r) => _set(_s.withMealRule(slot, r)),
    ),
  );

  /// Adjust → Targets (D-140), for the whole plan.
  void _openTargets() => showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (ctx) => PlanTargetsSheet(
      aim: () => _s.aim,
      planned: _s.meals,
      fromGraphs: planTargetsOf(ref.read(targetsProvider)),
      onChanged: (a) => _set(_s.copyWith(aim: a)),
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
    final recipeTitles = <String, String>{
      for (final c in ref.watch(recipeSearchProvider('')).value ?? const [])
        c.id: c.title,
    };
    final s = _s;
    final eachDay = s.perDay;
    final muted = theme.colorScheme.onSurfaceVariant;
    final customRepeat = _repeatDays.contains(s.noRepeatDays)
        ? null
        : s.noRepeatDays;
    final hasDayRules = s.days.isNotEmpty || s.dates.isNotEmpty;
    final fromGraphs = planTargetsOf(ref.watch(targetsProvider));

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
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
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
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('All days at once')),
              ButtonSegment(value: true, label: Text('Each day on its own')),
            ],
            selected: {eachDay},
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            onSelectionChanged: (v) => _set(s.copyWith(perDay: v.single)),
          ),
          if (eachDay) ...[
            note(
              'Tap a day to set it. Each starts as "All days at once" has '
              'it.',
            ),
            for (final day in args.days.days)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(dayHeading(day, today)),
                subtitle: Text(
                  describeDay(
                    s,
                    day,
                    tagNames: tagNames,
                    recipeTitles: recipeTitles,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openDay(day),
              ),
          ] else ...[
            if (hasDayRules)
              note(
                'What you set on each day is kept for when you pick "Each '
                'day on its own".',
              ),
            heading('Meals', 'Tick the meals to plan. Tap one to set it.'),
            for (final m in MealSlot.values)
              _MealRow(
                slot: m,
                planned: s.meals.contains(m),
                summary: describeMeal(
                  s,
                  m,
                  tagNames: tagNames,
                  recipeTitles: recipeTitles,
                ),
                // At least one meal stays planned.
                onPlanned: s.meals.length == 1 && s.meals.contains(m)
                    ? null
                    : (_) => _set(_s.copyWith(meals: _toggled(_s.meals, m))),
                onTap: () => _openMeal(m),
              ),
            heading('Every meal', 'Each meal starts from these.'),
            _PeopleRow(
              value: s.people,
              onChanged: (n) => _set(_s.copyWith(people: n)),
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
            heading('Must include', 'Each planned once, on a meal it fits.'),
            _RecipeChips(
              ids: s.includedRecipeIds,
              pickTitle: 'Must include a recipe',
              onAdded: (id) => _setIncludes({..._s.includedRecipeIds, id}),
              onRemoved: (id) =>
                  _setIncludes({..._s.includedRecipeIds}..remove(id)),
            ),
            heading('Leave out'),
            _LeaveOutChips(latest: () => _s.leaveOut, onChanged: _setLeaveOut),
          ],
          heading('Targets', 'Calories, protein, fat, carbs and a budget.'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(describeAim(s.aim, fromGraphs)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openTargets,
          ),
          heading(
            'Leftovers',
            eachDay
                ? 'For every day: cook dinner for more and eat it again the '
                      'next day.'
                : 'Cook dinner for twice as many and eat it again the next '
                      'day.',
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
              _leftoversHelp(s.leftovers, eachDay ? null : s.meals),
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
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

/// What [rule] does, under the Leftovers chips. [meals]: the meals every
/// day plans ("All days at once"); null when each day has its own.
String _leftoversHelp(LeftoverRule rule, Set<MealSlot>? meals) {
  final target = meals == null ? null : rule.targetFor(meals);
  return switch (rule) {
    LeftoverRule.off =>
      meals == null
          ? 'Every meal is cooked fresh, unless a day asks for leftovers.'
          : 'Every meal is cooked fresh.',
    _ when meals != null && target == null =>
      'Plan ${rule == LeftoverRule.nextDayLunch ? 'lunches' : 'dinners'} '
          'to use this.',
    LeftoverRule.auto =>
      "Automatic: the next day's lunch when lunches are planned, else the "
          "next day's dinner."
          "${target == null ? '' : " Now: the next day's ${target.label.toLowerCase()}."}",
    _ =>
      "Dinner's extra servings become the next day's "
          '${rule == LeftoverRule.nextDayLunch ? 'lunch' : 'dinner'}.',
  };
}

/// One date's options (D-046, D-062, D-110): its meals, each set on its own
/// (tap one: its sheet starts from every day's), what the day must include,
/// and "Every Monday", which makes them the weekday's rule (kept in
/// presets) instead of the date's. Shown only with "Each day on its own".
class _DaySheet extends ConsumerStatefulWidget {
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
  ConsumerState<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends ConsumerState<_DaySheet> {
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
    _change(_rule.copyWith(meals: () => same ? null : meals));
  }

  /// The day's [slot], over every day's (D-110).
  void _openMeal(MealSlot slot) => showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (ctx) => _MealSheet(
      slot: slot,
      title: '${slot.label} · ${shortDay(widget.day)}',
      rule: () => _rule.mealRules[slot] ?? const MealRule(),
      above: () => widget.settings().askEvery(slot),
      includeHelp: 'Planned once, on this ${slot.label.toLowerCase()}.',
      usualLeftovers:
          'As every ${slot.label.toLowerCase()} is set, or the plan\'s '
          'Leftovers.',
      onChanged: (r) => _change(_rule.withMeal(slot, r)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final plan = widget.settings();
    final planMeals = plan.meals;
    final meals = _rule.meals ?? planMeals;
    final weekday = weekdayName(_weekday);
    final tagNames = {
      for (final t in ref.watch(tagsProvider).value ?? const <Tag>[])
        t.id: t.kind == TagKind.cuisine ? t.name : t.name.toLowerCase(),
    };
    final recipeTitles = <String, String>{
      for (final c in ref.watch(recipeSearchProvider('')).value ?? const [])
        c.id: c.title,
    };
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
          label('Meals', 'Tap a meal to set it. Each starts as every day.'),
          for (final m in MealSlot.values)
            _MealRow(
              slot: m,
              planned: meals.contains(m),
              summary: describeMealOn(
                plan,
                widget.day,
                m,
                tagNames: tagNames,
                recipeTitles: recipeTitles,
              ),
              onPlanned: (_) => _toggleMeal(m, planMeals),
              onTap: () => _openMeal(m),
            ),
          if (meals.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Nothing planned this day.',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            )
          else ...[
            label('Must include', 'Each planned once this day.'),
            _RecipeChips(
              ids: _rule.includedRecipeIds,
              pickTitle: 'Must include a recipe',
              onAdded: (id) => _change(
                _rule.copyWith(
                  includedRecipeIds: {..._rule.includedRecipeIds, id},
                ),
              ),
              onRemoved: (id) => _change(
                _rule.copyWith(
                  includedRecipeIds: {..._rule.includedRecipeIds}..remove(id),
                ),
              ),
            ),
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

/// A meal's row (D-110): a tick for planned or not, its name, what it asks
/// for, and a tap to set it.
class _MealRow extends StatelessWidget {
  const _MealRow({
    required this.slot,
    required this.planned,
    required this.summary,
    required this.onPlanned,
    required this.onTap,
  });

  final MealSlot slot;
  final bool planned;

  /// What it asks for ([describeMeal]); empty: nothing to say.
  final String summary;

  /// Null: it can't be unticked (the last meal planned).
  final ValueChanged<bool>? onPlanned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Checkbox(
        value: planned,
        onChanged: onPlanned == null ? null : (v) => onPlanned!(v ?? false),
      ),
      title: Text(slot.label),
      subtitle: planned
          ? Text(
              summary.isEmpty
                  ? 'Planned'
                  : summary[0].toUpperCase() + summary.substring(1),
            )
          : Text('Not planned', style: TextStyle(color: muted)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// One meal's options (D-110), on every day or on one day: its dishes,
/// people, leftovers, time, effort, Must include and Leave out. It shows
/// what applies ([MealRule.applyTo] over [above], the level up); a value
/// set back to the level up's is stored as null, so a later change there
/// reaches this meal.
class _MealSheet extends StatefulWidget {
  const _MealSheet({
    required this.slot,
    required this.title,
    required this.rule,
    required this.above,
    required this.includeHelp,
    required this.usualLeftovers,
    required this.onChanged,
  });

  final MealSlot slot;
  final String title;

  /// The meal's own rule now (it changes while the sheet is open).
  final MealRule Function() rule;

  /// What applies a level up: the plan's ("Every meal"), or every day's
  /// meal.
  final MealAsk Function() above;

  /// Under Must include: "Planned once, on a dinner."
  final String includeHelp;

  /// Under Leftovers when it's "As usual".
  final String usualLeftovers;
  final ValueChanged<MealRule> onChanged;

  @override
  State<_MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<_MealSheet> {
  MealRule get _rule => widget.rule();
  MealAsk get _above => widget.above();
  MealAsk get _ask => _rule.applyTo(_above);

  void _change(MealRule r) {
    widget.onChanged(r);
    setState(() {});
  }

  void _setTime(_Time kind, int? minutes) {
    final up = switch (kind) {
      _Time.total => _above.limits.total,
      _Time.prep => _above.limits.prep,
      _Time.cook => _above.limits.cook,
    };
    final own = minutes == up ? null : minutes ?? MealRule.anyTime;
    _change(switch (kind) {
      _Time.total => _rule.copyWith(maxMinutes: () => own),
      _Time.prep => _rule.copyWith(maxPrepMinutes: () => own),
      _Time.cook => _rule.copyWith(maxCookMinutes: () => own),
    });
  }

  void _setDishes(Dishes d) =>
      _change(_rule.copyWith(dishes: () => d == _above.dishes ? null : d));

  void _setLeftovers(MealLeftovers? l) => _change(
    _rule.copyWith(leftovers: () => l == _above.leftovers ? null : l),
  );

  /// The meal's Must include; a recipe in it isn't left out at this meal.
  void _setIncludes(Set<String> ids) {
    final l = _ask.leaveOut;
    final left = l.copyWith(recipeIds: {...l.recipeIds}..removeAll(ids));
    _change(
      _rule.copyWith(
        includedRecipeIds: ids,
        leaveOut: () => left == _above.leaveOut ? null : left,
      ),
    );
  }

  /// What the meal leaves out; a recipe left out isn't in its Must include.
  void _setLeaveOut(LeaveOut l) => _change(
    _rule.copyWith(
      leaveOut: () => l == _above.leaveOut ? null : l,
      includedRecipeIds: {..._rule.includedRecipeIds}..removeAll(l.recipeIds),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final ask = _ask;
    final dishes = ask.dishes;
    final meal = widget.slot.label.toLowerCase();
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
    Widget help(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      ),
    );
    final leftovers = ask.leftovers;
    final choice = leftovers?.choice;

    return SheetScaffold(
      title: widget.title,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label('Dishes', 'Each one fits the time and effort below.'),
          _CountRow(
            label: 'Mains',
            value: dishes.mains,
            onChanged: (n) => _setDishes(dishes.copyWith(mains: n)),
          ),
          // Where the main comes from: a recipe, or single items (D-108).
          if (dishes.mains > 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('Main dish from', style: theme.textTheme.bodyLarge),
            ),
            chips([
              for (final from in MainFrom.values)
                ChoiceChip(
                  label: Text(from.label),
                  selected: dishes.mainFrom == from,
                  onSelected: (_) =>
                      _setDishes(dishes.copyWith(mainFrom: from)),
                ),
            ]),
            if (dishes.mainFrom != MainFrom.recipe) ...[
              const SizedBox(height: 8),
              chips([
                ChoiceChip(
                  label: const Text('Fill to calories'),
                  tooltip:
                      "Items until the meal reaches its share of the "
                      "day's calories",
                  selected: dishes.items == null,
                  onSelected: (_) =>
                      _setDishes(dishes.copyWith(items: () => null)),
                ),
                for (var n = 1; n <= Dishes.mostItems; n++)
                  ChoiceChip(
                    label: Text('$n'),
                    selected: dishes.items == n,
                    onSelected: (_) =>
                        _setDishes(dishes.copyWith(items: () => n)),
                  ),
              ]),
              help(
                'Single items are your ingredients ticked for $meal in '
                'More → My ingredients. Without a calorie target, '
                '"Fill to calories" is ${Dishes.defaultItems} items.',
              ),
            ],
            const SizedBox(height: 4),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('Sides', style: theme.textTheme.bodyLarge),
          ),
          chips([
            ChoiceChip(
              label: const Text("Each recipe's"),
              tooltip: 'As many as each main says',
              selected: dishes.sides == null,
              onSelected: (_) => _setDishes(dishes.copyWith(sides: () => null)),
            ),
            for (var n = 0; n <= Dishes.most; n++)
              ChoiceChip(
                label: Text('$n'),
                selected: dishes.sides == n,
                onSelected: (_) => _setDishes(dishes.copyWith(sides: () => n)),
              ),
          ]),
          if (dishes.sides != 0) ...[
            const SizedBox(height: 8),
            chips([
              ChoiceChip(
                label: const Text("From each recipe's list"),
                selected: dishes.sidesFromList,
                onSelected: (_) =>
                    _setDishes(dishes.copyWith(sidesFromList: true)),
              ),
              ChoiceChip(
                label: const Text('At random'),
                selected: !dishes.sidesFromList,
                onSelected: (_) =>
                    _setDishes(dishes.copyWith(sidesFromList: false)),
              ),
            ]),
          ],
          _CountRow(
            label: 'Desserts',
            value: dishes.desserts,
            onChanged: (n) => _setDishes(dishes.copyWith(desserts: n)),
          ),
          _CountRow(
            label: 'Drinks',
            value: dishes.drinks,
            onChanged: (n) => _setDishes(dishes.copyWith(drinks: n)),
          ),
          if (dishes.isNone) help("No dishes: this $meal isn't planned."),
          const SizedBox(height: 8),
          _PeopleRow(
            value: ask.people,
            onChanged: (n) => _change(
              _rule.copyWith(people: () => n == _above.people ? null : n),
            ),
          ),
          label('Leftovers'),
          chips([
            ChoiceChip(
              label: const Text('As usual'),
              selected: choice == null,
              onSelected: (_) => _setLeftovers(null),
            ),
            ChoiceChip(
              label: const Text('Cook extra'),
              selected: choice == LeftoverChoice.cookExtra,
              onSelected: (_) => _setLeftovers(
                MealLeftovers.cookExtra(
                  widget.slot == MealSlot.dinner
                      ? MealSlot.lunch
                      : MealSlot.dinner,
                ),
              ),
            ),
            ChoiceChip(
              label: const Text('Eat leftovers here'),
              selected: choice == LeftoverChoice.eatHere,
              onSelected: (_) => _setLeftovers(const MealLeftovers.eatHere()),
            ),
            ChoiceChip(
              label: const Text('Never'),
              selected: choice == LeftoverChoice.never,
              onSelected: (_) => _setLeftovers(MealLeftovers.never),
            ),
          ]),
          switch (leftovers) {
            null => help(widget.usualLeftovers),
            MealLeftovers(choice: LeftoverChoice.cookExtra) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                help('For'),
                chips([
                  for (final s in MealSlot.values)
                    if (s != MealSlot.snack)
                      ChoiceChip(
                        label: Text(s.label),
                        selected: leftovers.slot == s,
                        onSelected: (_) => _setLeftovers(
                          MealLeftovers.cookExtra(s, days: leftovers.days),
                        ),
                      ),
                ]),
                const SizedBox(height: 8),
                chips([
                  for (var d = 1; d <= leftoverDays; d++)
                    ChoiceChip(
                      label: Text(d == 1 ? 'Next day' : '$d days later'),
                      selected: leftovers.days == d,
                      onSelected: (_) => _setLeftovers(
                        MealLeftovers.cookExtra(leftovers.slot!, days: d),
                      ),
                    ),
                ]),
                help(
                  'This $meal is cooked for more; '
                  '${leftoversText(leftovers).replaceFirst('extra for ', '')}'
                  ' is its leftovers.',
                ),
              ],
            ),
            MealLeftovers(choice: LeftoverChoice.eatHere) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                help('From a brunch, lunch or dinner up to'),
                chips([
                  for (var d = 1; d <= leftoverDays; d++)
                    ChoiceChip(
                      label: Text('${plural(d, 'day')} before'),
                      selected: leftovers.days == d,
                      onSelected: (_) =>
                          _setLeftovers(MealLeftovers.eatHere(days: d)),
                    ),
                ]),
              ],
            ),
            _ => help("Always cooked fresh, and never makes extra."),
          },
          label('Time', 'A recipe with no time given always fits.'),
          _TimeRows(values: ask.limits, onChanged: _setTime),
          label('Effort'),
          chips([
            ChoiceChip(
              label: const Text('Any'),
              selected: ask.effort == null,
              onSelected: (_) => _change(
                _rule.copyWith(
                  maxEffort: () => _above.effort == null ? null : Effort.hard,
                ),
              ),
            ),
            for (final e in [Effort.easy, Effort.medium])
              ChoiceChip(
                label: Text(effortLimit(e)),
                selected: ask.effort == e,
                onSelected: (_) => _change(
                  _rule.copyWith(
                    maxEffort: () => e == _above.effort ? null : e,
                  ),
                ),
              ),
          ]),
          label('Must include', widget.includeHelp),
          _RecipeChips(
            ids: _rule.includedRecipeIds,
            pickTitle: 'Must include a recipe',
            onAdded: (id) => _setIncludes({..._rule.includedRecipeIds, id}),
            onRemoved: (id) =>
                _setIncludes({..._rule.includedRecipeIds}..remove(id)),
          ),
          label('Leave out'),
          _LeaveOutChips(latest: () => _ask.leaveOut, onChanged: _setLeaveOut),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// A number of dishes with − and + (0 to [Dishes.most]).
class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
        IconButton(
          tooltip: 'Fewer ${label.toLowerCase()}',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > 0 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'More ${label.toLowerCase()}',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value < Dishes.most ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

/// "People" with − and + (1 to 99): the plan's, or a day's.
class _PeopleRow extends StatelessWidget {
  const _PeopleRow({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text('People', style: theme.textTheme.titleSmall)),
        IconButton(
          tooltip: 'Fewer people',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'More people',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value < 99 ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

/// Leave out (D-062), the plan's or a day's: recipes by name, tags by kind
/// and ingredient words. Each change goes to [onChanged] whole, made from
/// [latest] (a tag sheet on top changes it several times before this
/// rebuilds).
class _LeaveOutChips extends StatelessWidget {
  const _LeaveOutChips({required this.latest, required this.onChanged});

  final LeaveOut Function() latest;
  final ValueChanged<LeaveOut> onChanged;

  void _edit(LeaveOut Function(LeaveOut now) change) =>
      onChanged(change(latest()));

  @override
  Widget build(BuildContext context) {
    final l = latest();
    Widget chips(List<Widget> children) =>
        Wrap(spacing: 8, runSpacing: 8, children: children);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RecipeChips(
          ids: l.recipeIds,
          pickTitle: 'Leave out a recipe',
          onAdded: (id) =>
              _edit((n) => n.copyWith(recipeIds: {...n.recipeIds, id})),
          onRemoved: (id) =>
              _edit((n) => n.copyWith(recipeIds: {...n.recipeIds}..remove(id))),
        ),
        const SizedBox(height: 8),
        chips([
          for (final kind in _tagKinds)
            _TagKindChip(
              kind: kind,
              excluded: l.tagIds,
              onToggle: (tag) =>
                  _edit((n) => n.copyWith(tagIds: _toggled(n.tagIds, tag.id))),
            ),
        ]),
        const SizedBox(height: 8),
        chips([
          for (final word in l.ingredients)
            InputChip(
              label: Text(word),
              onDeleted: () => _edit(
                (n) => n.copyWith(
                  ingredients: [
                    for (final w in n.ingredients)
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
              _edit(
                (n) => n.ingredients.contains(clean)
                    ? n
                    : n.copyWith(ingredients: [...n.ingredients, clean]),
              );
            },
          ),
        ]),
      ],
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
