import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/plan_format.dart';
import '../plan/plan_providers.dart';
import 'calendar_providers.dart';

/// "Today's dinner" for the start of a sentence.
String _mealTitle(Day day, MealSlot slot, Day today) {
  final s = mealName(day, slot, today);
  return s[0].toUpperCase() + s.substring(1);
}

/// One serving's numbers in a line: "650 kcal · 40 g protein · 20 g fat ·
/// 60 g carbs"; empty when there are none.
String numbersLine(FoodNumbers n) => [
  if (n.kcal != null) kcalText(n.kcal!),
  if (n.protein != null) '${gramsText(n.protein!)} protein',
  if (n.fat != null) '${gramsText(n.fat!)} fat',
  if (n.carbs != null) '${gramsText(n.carbs!)} carbs',
].join(' · ');

/// An entry of the log: how much was eaten (or Skipped, for a planned
/// meal), its numbers, and for food off the plan, Delete. A choice is made
/// in one tap and closes the sheet.
class EntrySheet extends ConsumerWidget {
  const EntrySheet({super.key, required this.entry, required this.day});

  final LogEntry entry;
  final Day day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final today = ref.watch(logTodayProvider);
    final skipped = entry.state == EntryState.skipped;
    final ownNumbers = !entry.fromPlan || entry.recipeId == null;
    final recipeId = entry.recipeId;
    return SheetScaffold(
      title: entry.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              _mealTitle(day, entry.slot, today),
              entry.fromPlan ? 'on the plan' : 'added by you',
            ].join(' · '),
            style: muted,
          ),
          const SizedBox(height: 16),
          Text(
            entry.state == EntryState.planned
                ? 'How much will you eat?'
                : 'How much did you eat?',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (entry.fromPlan)
                ChoiceChip(
                  label: const Text('Skipped'),
                  selected: skipped,
                  onSelected: (_) => _skip(context, ref),
                ),
              for (final s in servingChoices)
                ChoiceChip(
                  label: Text(servingsText(s)),
                  selected: !skipped && entry.servings == s,
                  onSelected: (_) => _amount(context, ref, s),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (ownNumbers) ...[
            Text('Per serving', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            NumbersForm(
              initial: entry.perServing,
              action: 'Save',
              onSave: (n) async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(context);
                await ref
                    .read(foodLogRepositoryProvider)
                    .setNumbers(entry, day, n);
                showSnackOn(messenger, '${entry.title}: saved');
              },
            ),
          ] else ...[
            Text(
              entry.perServing.isEmpty
                  ? 'No numbers: the recipe has nothing the app can count.'
                  : 'Per serving: ${numbersLine(entry.perServing)}'
                        '${entry.estimated ? ' (estimated)' : ''}',
              style: muted,
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              if (recipeId != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Open recipe'),
                  onPressed: () {
                    Navigator.pop(context);
                    context.push(Paths.recipe(recipeId));
                  },
                ),
              if (!entry.fromPlan)
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                  onPressed: () => _delete(context, ref),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _skip(BuildContext context, WidgetRef ref) async {
    final id = entry.mealId!;
    final before = entry.mealStatus ?? MealStatus.planned;
    final messenger = ScaffoldMessenger.of(context);
    final plans = ref.read(planRepositoryProvider);
    Navigator.pop(context);
    if (before == MealStatus.skipped) return;
    await plans.setStatus(id, MealStatus.skipped);
    showSnackOn(
      messenger,
      '${entry.title}: skipped',
      actionLabel: 'Undo',
      onAction: () => plans.setStatus(id, before),
    );
  }

  Future<void> _amount(BuildContext context, WidgetRef ref, double s) async {
    final messenger = ScaffoldMessenger.of(context);
    final plans = ref.read(planRepositoryProvider);
    final log = ref.read(foodLogRepositoryProvider);
    Navigator.pop(context);
    if (entry.fromPlan) {
      if (entry.state == EntryState.skipped) {
        await plans.setStatus(entry.mealId!, MealStatus.planned);
      }
      if (entry.servings != s || entry.logId != null) {
        await log.setMealServings(entry, day, s);
      }
    } else {
      await log.setServings(entry.logId!, s);
    }
    showSnackOn(messenger, '${entry.title}: ${servingsText(s)}');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final id = entry.logId!;
    final messenger = ScaffoldMessenger.of(context);
    final log = ref.read(foodLogRepositoryProvider);
    Navigator.pop(context);
    await log.delete(id);
    showSnackOn(
      messenger,
      'Deleted ${entry.title}',
      actionLabel: 'Undo',
      onAction: () => log.restore(id),
    );
  }
}

/// Calories, protein, fat and carbs, and cost, typed in: all optional.
/// Owns its text boxes (L-023).
class NumbersForm extends StatefulWidget {
  const NumbersForm({
    super.key,
    this.initial = FoodNumbers.none,
    required this.action,
    required this.onSave,
  });

  final FoodNumbers initial;
  final String action;
  final ValueChanged<FoodNumbers> onSave;

  @override
  State<NumbersForm> createState() => _NumbersFormState();
}

class _NumbersFormState extends State<NumbersForm> {
  late final _kcal = _box(widget.initial.kcal, 0);
  late final _protein = _box(widget.initial.protein, 1);
  late final _fat = _box(widget.initial.fat, 1);
  late final _carbs = _box(widget.initial.carbs, 1);
  late final _cost = _box(
    widget.initial.cents == null ? null : widget.initial.cents! / 100,
    2,
  );

  /// [v] rounded to [places] decimals, without a trailing ".0": an estimate
  /// of 12.56 g reads 12.6, not more exact than it is.
  static TextEditingController _box(double? v, int places) {
    if (v == null) return TextEditingController();
    final text = v.toStringAsFixed(places);
    final whole = double.parse(text) == v.roundToDouble();
    return TextEditingController(text: whole ? '${v.round()}' : text);
  }

  @override
  void dispose() {
    for (final c in [_kcal, _protein, _fat, _carbs, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  static double? _read(TextEditingController c) {
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    return v == null || v < 0 ? null : v;
  }

  Widget _field(TextEditingController c, String label, {String? suffix}) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _field(_kcal, 'Calories', suffix: 'kcal')),
            const SizedBox(width: 8),
            Expanded(child: _field(_cost, 'Cost', suffix: r'$')),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _field(_protein, 'Protein', suffix: 'g')),
            const SizedBox(width: 8),
            Expanded(child: _field(_fat, 'Fat', suffix: 'g')),
            const SizedBox(width: 8),
            Expanded(child: _field(_carbs, 'Carbs', suffix: 'g')),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: () {
              unfocus();
              final cost = _read(_cost);
              widget.onSave(
                FoodNumbers(
                  kcal: _read(_kcal),
                  protein: _read(_protein),
                  fat: _read(_fat),
                  carbs: _read(_carbs),
                  cents: cost == null ? null : cost * 100,
                ),
              );
            },
            child: Text(widget.action),
          ),
        ),
      ],
    );
  }
}

/// "+" on a meal of the calendar's day: type what was eaten ("1 apple",
/// weighed with the food table), pick something added before or a recipe,
/// copy yesterday's meal, or give a name with its own numbers (a
/// restaurant, a label).
class AddFoodSheet extends ConsumerStatefulWidget {
  const AddFoodSheet({super.key, required this.day, required this.slot});

  final Day day;
  final MealSlot slot;

  @override
  ConsumerState<AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends ConsumerState<AddFoodSheet> {
  late MealSlot _slot = widget.slot;
  final _text = TextEditingController();

  /// Showing the boxes for the typed name's own numbers.
  bool _own = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _query => _text.text.trim();

  /// Adds, closes the sheet and says where it went, with Undo.
  Future<void> _added(Future<List<String>> Function() add, String what) async {
    final messenger = ScaffoldMessenger.of(context);
    final log = ref.read(foodLogRepositoryProvider);
    final where = mealName(widget.day, _slot, ref.read(logTodayProvider));
    unfocus(); // L-010
    Navigator.pop(context);
    final ids = await add();
    if (ids.isEmpty) return;
    showSnackOn(
      messenger,
      'Added $what to $where',
      actionLabel: 'Undo',
      onAction: () => log.deleteAll(ids),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final media = MediaQuery.of(context);
    final log = ref.read(foodLogRepositoryProvider);
    final q = _query;
    final lower = q.toLowerCase();
    final typed = q.isEmpty ? null : FoodLogRepository.readTyped(q);
    final recents = [
      for (final r in ref.watch(recentFoodsProvider).value ?? <LoggedFood>[])
        if (lower.isEmpty || r.name.toLowerCase().contains(lower)) r,
    ].take(8).toList();
    final recipes = [
      if (q.isNotEmpty)
        ...(ref.watch(recipeSearchProvider(q)).value ?? const []).take(8),
    ];
    final yesterday = widget.day.add(-1);
    final before = ref
        .watch(monthLogProvider(Month.of(yesterday)))?[yesterday]
        ?.inSlot(_slot)
        .where((e) => e.state != EntryState.skipped)
        .toList();

    return Padding(
      // Above the keyboard while typing.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Add to ${shortDay(widget.day)}',
                style: theme.textTheme.titleLarge,
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final s in MealSlot.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s.label),
                        selected: s == _slot,
                        onSelected: (_) => setState(() => _slot = s),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _text,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _own = false),
                onSubmitted: (_) {
                  if (typed != null) {
                    _addTyped(log, q, typed.numbers, typed.foodId);
                  } else if (q.isNotEmpty) {
                    setState(() => _own = true);
                  }
                },
                decoration: const InputDecoration(
                  hintText: 'What did you eat?',
                  helperText: '1 apple · 2 eggs · 1 cup milk · Chipotle bowl',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: [
                  if (_own) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        '“$q”: the numbers you know (from a label or the '
                        'restaurant), per serving. Any can stay empty.',
                        style: muted,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: NumbersForm(
                        action: 'Add',
                        onSave: (n) => _added(
                          () async => [
                            await log.addFood(
                              day: widget.day,
                              slot: _slot,
                              name: q,
                              numbers: n,
                            ),
                          ],
                          q,
                        ),
                      ),
                    ),
                  ] else ...[
                    if (q.isEmpty && before != null && before.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.replay),
                        title: Text(
                          "Same as yesterday's ${_slot.label.toLowerCase()}",
                        ),
                        subtitle: Text(
                          before.map((e) => e.title).join(', '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => _added(
                          () => log.copy(before, widget.day, _slot),
                          "yesterday's ${_slot.label.toLowerCase()}",
                        ),
                      ),
                    if (typed != null)
                      ListTile(
                        leading: const Icon(Icons.add),
                        title: Text('Add “$q”'),
                        subtitle: Text(
                          '${numbersLine(typed.numbers)} (estimated)',
                        ),
                        onTap: () =>
                            _addTyped(log, q, typed.numbers, typed.foodId),
                      ),
                    if (q.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.edit_note),
                        title: Text('Add “$q” with your own numbers'),
                        subtitle: const Text('From a label or a restaurant'),
                        onTap: () => setState(() => _own = true),
                      ),
                    if (recents.isNotEmpty)
                      _Heading(q.isEmpty ? 'Recent' : 'Added before'),
                    for (final r in recents)
                      ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(r.name),
                        subtitle: Text(
                          [
                            if (r.servings != 1) servingsText(r.servings),
                            if ((r.perServing * r.servings).kcal case final k?)
                              kcalText(k),
                            if (r.perServing.cents case final c? when c > 0)
                              approxMoney(c * r.servings),
                          ].join(' · '),
                        ),
                        onTap: () => _added(
                          () async => [
                            await log.addFood(
                              day: widget.day,
                              slot: _slot,
                              name: r.name,
                              servings: r.servings,
                              numbers: r.perServing,
                              estimated: r.estimated,
                            ),
                          ],
                          r.name,
                        ),
                      ),
                    if (recipes.isNotEmpty) const _Heading('Your recipes'),
                    for (final r in recipes)
                      ListTile(
                        leading: const Icon(Icons.menu_book_outlined),
                        title: Text(r.title),
                        subtitle: const Text('1 serving'),
                        onTap: () => _added(
                          () async => [
                            await log.addRecipe(
                              day: widget.day,
                              slot: _slot,
                              recipeId: r.id,
                            ),
                          ],
                          r.title,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addTyped(
    FoodLogRepository log,
    String name,
    FoodNumbers numbers,
    String foodId,
  ) => _added(
    () async => [
      await log.addFood(
        day: widget.day,
        slot: _slot,
        name: name,
        numbers: numbers,
        estimated: true,
        foodId: foodId,
      ),
    ],
    name,
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
