import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/ingredients/units.dart';
import '../../domain/log/day_log.dart';
import '../../domain/log/typed_food.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/ingredient_suggestions.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/recipes/ingredient_text.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_names.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../../domain/nutrition/own_food.dart';
import '../ingredients/bought_foods_screen.dart';
import '../ingredients/own_food_sheet.dart';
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

/// What one "+" sheet added (D-106), so the calendar can say so, with
/// Undo, once the sheet closes, however it's closed.
class AddedFoods {
  final List<AddedFood> items = [];

  /// "today's lunch", as of the last thing added.
  String where = '';
  FoodLogRepository? log;

  List<String> get ids => [for (final i in items) ...i.ids];

  /// "PB&J sandwich", "eggs and toast", "3 foods".
  String get what => switch (items.length) {
    1 => items.single.label,
    2 => '${items[0].label} and ${items[1].label}',
    final n => '$n foods',
  };

  /// The snack once the sheet is closed: what was added, with Undo.
  void report(ScaffoldMessengerState messenger) {
    final ids = this.ids;
    final log = this.log;
    if (ids.isEmpty || log == null) return;
    showSnackOn(
      messenger,
      'Added $what to $where',
      actionLabel: 'Undo',
      onAction: () => log.deleteAll(ids),
    );
  }
}

/// One thing added in the sheet: its rows of the log, and for typed food
/// ("2 eggs") its line, so it can become a recipe's ingredient.
class AddedFood {
  const AddedFood(this.ids, this.label, {this.line});
  final List<String> ids;
  final String label;
  final String? line;
}

/// Opens the calendar's "+" ([AddFoodSheet]) on [slot] of [day], then says
/// what was added, with Undo.
Future<void> showAddFoodSheet(
  BuildContext context, {
  required Day day,
  required MealSlot slot,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final added = AddedFoods();
  await showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (_) => AddFoodSheet(day: day, slot: slot, added: added),
  );
  added.report(messenger);
}

/// The servings an amount box asks for ("2", "1/2", "½"); null when empty
/// or not a number.
double? servingsOf(String amount) {
  final text = amount.trim();
  if (text.isEmpty) return null;
  final parsed = parseIngredientLine('$text serving');
  final q = parsed is IngredientLine ? parsed.quantity : null;
  final v = q ?? double.tryParse(text.replaceAll(',', '.'));
  return v == null || v <= 0 ? null : v;
}

/// "+" on a meal of the calendar's day, laid out like the recipe editor's
/// "+ Add ingredient" (D-104, D-106, D-107): an amount and what was eaten,
/// with suggestions and what it comes to. A recipe or something added
/// before goes in with one tap (the amount is its servings); typed food
/// ("2 eggs", weighed with the food table) with Add. "Add another" keeps
/// the sheet open, and typed foods added together can be saved as a recipe
/// (a PB&J sandwich). With nothing typed: yesterday's meal and what was
/// added before. A name with its own numbers (a restaurant, a label) still
/// works ("Type its numbers").
class AddFoodSheet extends ConsumerStatefulWidget {
  const AddFoodSheet({
    super.key,
    required this.day,
    required this.slot,
    required this.added,
  });

  final Day day;
  final MealSlot slot;
  final AddedFoods added;

  @override
  ConsumerState<AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends ConsumerState<AddFoodSheet> {
  late MealSlot _slot = widget.slot;
  final _amount = TextEditingController();
  final _name = TextEditingController();
  final _nameFocus = FocusNode();

  /// Showing the boxes for the typed name's own numbers.
  bool _own = false;

  /// The recipes on screen, for an exact name typed in.
  List<RecipeCard> _shown = const [];

  /// Saved as a recipe in this sheet, to say so.
  String? _saved;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  AddedFoods get _added => widget.added;
  String get _query => _name.text.trim();

  /// The amount and the name as one line: "2 eggs".
  String get _line =>
      [_amount.text.trim(), _query].where((s) => s.isNotEmpty).join(' ');

  double? get _servings => servingsOf(_amount.text);

  /// Writes, keeps what was added, and closes the sheet or makes it ready
  /// for the next thing.
  Future<void> _add(
    Future<List<String>> Function() write,
    String label, {
    String? line,
    bool close = true,
  }) async {
    final log = ref.read(foodLogRepositoryProvider);
    _added
      ..log = log
      ..where = mealName(widget.day, _slot, ref.read(logTodayProvider));
    final ids = await write();
    if (ids.isNotEmpty) _added.items.add(AddedFood(ids, label, line: line));
    if (!mounted) return;
    if (close) {
      unfocus(); // L-010
      Navigator.pop(context);
    } else {
      setState(() {
        _amount.clear();
        _name.clear();
        _own = false;
        _saved = null;
      });
      _nameFocus.requestFocus();
    }
  }

  /// Restaurant or store food (D-180): its one-line recipe, the amount
  /// typed as servings.
  Future<void> _addBought(BoughtItem b, {bool close = true}) {
    final log = ref.read(foodLogRepositoryProvider);
    return _add(
      () async => [
        await log.addRecipe(
          day: widget.day,
          slot: _slot,
          recipeId: b.recipeId,
          servings: _servings ?? 1,
        ),
      ],
      b.food.itemTitle,
      close: close,
    );
  }

  /// The restaurant and store food on screen, for a name typed in full.
  List<BoughtItem> _boughtShown = const [];

  /// What's typed is a place's name (its chip was tapped).
  bool _isPlace = false;

  Future<void> _addRecipe(RecipeCard r, {bool close = true}) {
    final log = ref.read(foodLogRepositoryProvider);
    return _add(
      () async => [
        await log.addRecipe(
          day: widget.day,
          slot: _slot,
          recipeId: r.id,
          servings: _servings ?? 1,
        ),
      ],
      r.title,
      close: close,
    );
  }

  Future<void> _addRecent(LoggedFood r, {bool close = true}) {
    final log = ref.read(foodLogRepositoryProvider);
    return _add(
      () async => [
        await log.addFood(
          day: widget.day,
          slot: _slot,
          name: r.name,
          servings: _servings ?? r.servings,
          numbers: r.perServing,
          estimated: r.estimated,
        ),
      ],
      r.name,
      close: close,
    );
  }

  /// What's typed: a recipe of that exact name, else food
  /// weighed with the food table (no numbers when it can't be).
  Future<void> _addTyped({required bool close}) async {
    if (_query.isEmpty || _isPlace) {
      if (close && _added.items.isNotEmpty) {
        unfocus(); // L-010
        Navigator.pop(context);
      }
      return;
    }
    final named = _shown
        .where((r) => r.title.toLowerCase() == _query.toLowerCase())
        .firstOrNull;
    if (named != null) return _addRecipe(named, close: close);
    final bought = _boughtShown.where(
      (b) =>
          b.food.itemTitle.toLowerCase() == _query.toLowerCase() ||
          b.food.name.toLowerCase() == _query.toLowerCase(),
    );
    if (bought.length == 1) return _addBought(bought.single, close: close);
    final line = _line;
    final typed = FoodLogRepository.readTyped(line);
    final log = ref.read(foodLogRepositoryProvider);
    return _add(
      () async => [
        await log.addFood(
          day: widget.day,
          slot: _slot,
          name: line,
          numbers: typed?.numbers ?? FoodNumbers.none,
          estimated: typed != null,
          foodId: typed?.foodId,
        ),
      ],
      line,
      line: line,
      close: close,
    );
  }

  /// Takes one thing added here back out.
  Future<void> _remove(AddedFood item) async {
    await ref.read(foodLogRepositoryProvider).deleteAll(item.ids);
    setState(() => _added.items.remove(item));
  }

  /// The typed foods added here, as one recipe (D-106, D-107): it's made
  /// with them as its ingredients (one serving, no steps), and the log has
  /// the recipe in their place.
  Future<void> _saveAsRecipe() async {
    final name = await askText(
      context,
      title: 'Save as a recipe',
      hint: 'A name, like “PB&J sandwich”',
      action: 'Save',
    );
    if (name == null || !mounted) return;
    final recipes = ref.read(recipeRepositoryProvider);
    final log = ref.read(foodLogRepositoryProvider);
    final items = [..._added.items];
    final String recipeId;
    try {
      recipeId = await recipes.saveRecipe(
        RecipeDraft(
          title: name,
          servings: 1,
          ingredients: ingredientDraftsFromText(
            [for (final i in items) i.line!].join('\n'),
            newId: newId,
          ),
        ),
      );
    } on DuplicateRecipeName catch (e) {
      if (mounted) {
        showSnack(
          context,
          'You already have a recipe called “${e.existingTitle}”',
        );
      }
      return;
    }
    await log.deleteAll([for (final i in items) ...i.ids]);
    final id = await log.addRecipe(
      day: widget.day,
      slot: _slot,
      recipeId: recipeId,
    );
    if (!mounted) return;
    setState(() {
      _added.items
        ..removeWhere(items.contains)
        ..add(AddedFood([id], name));
      _saved = name;
    });
  }

  /// "Scan label" (D-200): the food's page opens with the label scanner;
  /// once it's saved (to My foods), it's added to this meal at the Amount
  /// typed (1 when blank), and the sheet closes.
  Future<void> _scanLabel() async {
    final parsed = _query.isEmpty ? null : parseIngredientLine(_query);
    final id = await showOwnFoodSheet(
      context,
      name: parsed is IngredientLine ? parsed.name : _query,
      scan: true,
    );
    if (id == null || !mounted) return;
    final food = (await ref.read(ownFoodRepositoryProvider).all())
        .where((f) => f.id == id)
        .firstOrNull;
    if (food == null || !mounted) return;
    final servings = _servings ?? 1;
    final log = ref.read(foodLogRepositoryProvider);
    final cents = food.servingCents;
    final per = food.per;
    // For "Save as a recipe": its weight when known, else its amount.
    final line = per.grams != null || per.dimension == Dimension.mass
        ? '${(food.perGrams * servings).round()} g ${food.name}'
        : '${FoodAmount(per.quantity * servings, unit: per.unit, word: per.word).text} ${food.name}';
    await _add(
      () async => [
        await log.addFood(
          day: widget.day,
          slot: _slot,
          name: food.name,
          servings: servings,
          numbers: FoodNumbers(
            kcal: food.kcal,
            protein: food.protein,
            fat: food.fat,
            carbs: food.carbs,
            cents: cents?.toDouble(),
          ),
          foodId: food.foodId,
        ),
      ],
      food.name,
      line: line,
    );
  }

  Future<void> _addNutrition() async {
    final parsed = parseIngredientLine(_query);
    await showOwnFoodSheet(
      context,
      name: parsed is IngredientLine ? parsed.name : _query,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final media = MediaQuery.of(context);
    final log = ref.read(foodLogRepositoryProvider);
    // Rebuilt when the owner's own ingredients change (added just now).
    ref.watch(ownFoodsProvider);
    final q = _query;
    final lower = q.toLowerCase();
    final servings = _servings;
    final typed = q.isEmpty ? null : FoodLogRepository.readTyped(_line);
    final recipes = [
      if (q.isNotEmpty)
        ...(ref.watch(recipeSearchProvider(q)).value ?? const []).take(8),
    ];
    _shown = recipes;
    // Restaurant and store food (D-180): what's typed finds it by name or
    // place; with nothing typed, its places are chips.
    final allBought = ref.watch(boughtItemsProvider).value ?? const [];
    final bought = [
      if (q.isNotEmpty)
        for (final b in allBought)
          if (boughtMatches(b.food, q)) b,
    ].take(12).toList();
    _boughtShown = bought;
    final places = q.isEmpty ? boughtPlaces(allBought) : const <String>[];
    final isPlace = boughtPlaces(
      allBought,
    ).any((p) => p.toLowerCase() == lower);
    _isPlace = isPlace;
    final shownIds = {
      for (final r in _shown) r.id,
      for (final b in bought) b.recipeId,
    };
    final recents = [
      for (final r in ref.watch(recentFoodsProvider).value ?? <LoggedFood>[])
        if ((lower.isEmpty || r.name.toLowerCase().contains(lower)) &&
            !shownIds.contains(r.recipeId))
          r,
    ].take(8).toList();
    final used = ref.watch(ingredientNamesProvider).value ?? const [];
    final foods = q.isEmpty || !_nameFocus.hasFocus
        ? const <IngredientSuggestion>[]
        // 3 when a recipe is found too, so it shows without scrolling
        // now the table has 600-odd foods (D-250).
        : suggestIngredients(q, used: used, limit: recipes.isEmpty ? 4 : 3)
              // Not what's typed, nor a recipe shown below.
              .where(
                (s) =>
                    s.name.toLowerCase() != lower &&
                    !_shown.any(
                      (r) => r.title.toLowerCase() == s.name.toLowerCase(),
                    ),
              )
              .toList();
    final yesterday = widget.day.add(-1);
    final before = ref
        .watch(monthLogProvider(Month.of(yesterday)))?[yesterday]
        ?.inSlot(_slot)
        .where((e) => e.state != EntryState.skipped)
        .toList();
    final canSave =
        _added.items.length >= 2 && _added.items.every((i) => i.line != null);

    Widget more(VoidCallback onPressed) => IconButton(
      tooltip: 'Add, then add more',
      icon: const Icon(Icons.add_circle_outline),
      onPressed: onPressed,
    );
    String amountText(double s, double? kcal) =>
        [servingsText(s), if (kcal != null) kcalText(kcal * s)].join(' · ');

    return Padding(
      // Above the keyboard while typing.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add to ${shortDay(widget.day)}',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('log-scan-label'),
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Scan label'),
                    onPressed: _scanLabel,
                  ),
                ],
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
            if (_added.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _saved == null
                          ? 'Added:'
                          : 'Saved “$_saved” as a recipe:',
                      style: muted,
                    ),
                    for (final i in _added.items)
                      InputChip(
                        label: Text(i.label),
                        visualDensity: VisualDensity.compact,
                        deleteButtonTooltipMessage: 'Take out',
                        onDeleted: () => _remove(i),
                      ),
                  ],
                ),
              ),
            Padding(
              // Keyed so the "Added:" row showing up above doesn't take this
              // place in the column: the boxes would be built anew and the
              // name box would lose the keyboard (D-106's emulator check).
              key: const ValueKey('log-boxes'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: TextField(
                      key: const Key('log-amount'),
                      controller: _amount,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _nameFocus.requestFocus(),
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        hintText: '1',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('log-name'),
                      controller: _name,
                      focusNode: _nameFocus,
                      // No keyboard at first: it would hide yesterday's
                      // meal and the recents, which are one tap each.
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {
                        _own = false;
                        _saved = null;
                      }),
                      // Enter adds and keeps the keyboard for the next one;
                      // with nothing typed it just closes the keyboard.
                      onEditingComplete: () {
                        if (_query.isEmpty) _nameFocus.unfocus();
                      },
                      onSubmitted: (_) => _addTyped(close: false),
                      decoration: const InputDecoration(
                        labelText: 'What did you eat?',
                        helperText: '2 eggs · 1 cup milk · 1 apple',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                children: [
                  if (_own) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        '“$_line”: the numbers you know (from a label or '
                        'the restaurant), per serving. Any can stay empty.',
                        style: muted,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: NumbersForm(
                        action: 'Add',
                        onSave: (n) {
                          final line = _line;
                          _add(
                            () async => [
                              await log.addFood(
                                day: widget.day,
                                slot: _slot,
                                name: line,
                                numbers: n,
                              ),
                            ],
                            line,
                          );
                        },
                      ),
                    ),
                  ] else ...[
                    // Not for a place's name (its chip was tapped).
                    if (q.isNotEmpty && !isPlace)
                      _TypedCard(
                        line: _line,
                        typed: typed,
                        named: _shown.any(
                          (r) => r.title.toLowerCase() == lower,
                        ),
                        onOwnNumbers: () => setState(() => _own = true),
                        onAddNutrition: _addNutrition,
                      ),
                    for (final s in foods)
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        leading: Icon(
                          s.own ? Icons.person_outline : Icons.search,
                          size: 20,
                        ),
                        title: Text(s.name),
                        subtitle: s.own ? const Text('Yours') : null,
                        onTap: () => setState(() {
                          _name.text = s.name;
                          _name.selection = TextSelection.collapsed(
                            offset: s.name.length,
                          );
                        }),
                      ),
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
                        onTap: () => _add(
                          () => log.copy(before, widget.day, _slot),
                          "yesterday's ${_slot.label.toLowerCase()}",
                        ),
                      ),
                    if (bought.isNotEmpty)
                      const _Heading('Restaurant & store food'),
                    for (final b in bought)
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(b.food.name),
                        subtitle: Text(
                          [
                            boughtPlace(b.food),
                            amountText(servings ?? 1, b.food.kcal),
                          ].join(' · '),
                        ),
                        trailing: more(() => _addBought(b, close: false)),
                        onTap: () => _addBought(b),
                      ),
                    if (recents.isNotEmpty)
                      _Heading(q.isEmpty ? 'Recent' : 'Added before'),
                    for (final r in recents)
                      ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(r.name),
                        subtitle: Text(
                          [
                            if ((servings ?? r.servings) != 1)
                              servingsText(servings ?? r.servings),
                            if ((r.perServing * (servings ?? r.servings)).kcal
                                case final k?)
                              kcalText(k),
                            if (r.perServing.cents case final c? when c > 0)
                              approxMoney(c * (servings ?? r.servings)),
                          ].join(' · '),
                        ),
                        trailing: more(() => _addRecent(r, close: false)),
                        onTap: () => _addRecent(r),
                      ),
                    if (places.isNotEmpty) ...[
                      const _Heading('Restaurant & store food'),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final p in places)
                              ActionChip(
                                avatar: const Icon(
                                  Icons.storefront_outlined,
                                  size: 18,
                                ),
                                label: Text(p),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() {
                                  _name.text = p;
                                  _name.selection = TextSelection.collapsed(
                                    offset: p.length,
                                  );
                                  _own = false;
                                  _saved = null;
                                }),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (recipes.isNotEmpty) const _Heading('Your recipes'),
                    for (final r in recipes)
                      ListTile(
                        leading: const Icon(Icons.menu_book_outlined),
                        title: Text(r.title),
                        subtitle: Text(amountText(servings ?? 1, r.kcal)),
                        trailing: more(() => _addRecipe(r, close: false)),
                        onTap: () => _addRecipe(r),
                      ),
                  ],
                ],
              ),
            ),
            if (!_own && canSave)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.bookmark_add_outlined),
                    onPressed: _saveAsRecipe,
                    label: const Text('Save as a recipe'),
                  ),
                ),
              ),
            if (!_own)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    const Spacer(),
                    // A place's name (its chip) isn't food to add: pick one
                    // of its foods (D-180).
                    OutlinedButton(
                      onPressed: q.isEmpty || isPlace
                          ? null
                          : () => _addTyped(close: false),
                      child: const Text('Add another'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: (q.isEmpty || isPlace) && _added.items.isEmpty
                          ? null
                          : () => _addTyped(close: true),
                      child: Text(q.isEmpty || isPlace ? 'Done' : 'Add'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the typed line comes to, or how to give it numbers.
class _TypedCard extends StatelessWidget {
  const _TypedCard({
    required this.line,
    required this.typed,
    required this.named,
    required this.onOwnNumbers,
    required this.onAddNutrition,
  });

  final String line;
  final TypedFood? typed;

  /// The name is a recipe's: Add adds that.
  final bool named;
  final VoidCallback onOwnNumbers;
  final VoidCallback onAddNutrition;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final t = typed;
    final children = <Widget>[
      if (named)
        Text('Add adds the one of this name below.', style: muted)
      else if (t != null) ...[
        Text(
          holdUnits(
            '≈ ${[numbersLine(t.numbers), if ((t.numbers.cents ?? 0) > 0) approxMoney(t.numbers.cents!)].join(' · ')}',
          ),
          style: theme.textTheme.bodyMedium,
        ),
        Text('“$line”, estimated', style: muted),
      ] else ...[
        Text('No nutrition for “$line” yet.', style: muted),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.edit_note),
              label: const Text('Type its numbers'),
              onPressed: onOwnNumbers,
            ),
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add its nutrition'),
              onPressed: onAddNutrition,
            ),
          ],
        ),
      ],
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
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
