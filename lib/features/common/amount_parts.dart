import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/ingredients/units.dart';
import '../../domain/log/amount.dart';
import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/food_match.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import 'sheets.dart';
import 'snack.dart';

/// The measure of the single item [recipeId] stands for (D-260), from
/// [items] ([itemFoodsProvider]); null for a recipe, or while loading.
ServingMeasure? measureFor(Map<String, OwnFood>? items, String? recipeId) {
  final food = recipeId == null ? null : items?[recipeId];
  if (food == null) return null;
  return ServingMeasure.of(food, table: tableFoodNamed(food.name));
}

/// The measure of [recipeId]'s single item, kept up to date.
ServingMeasure? watchMeasure(WidgetRef ref, String? recipeId) =>
    measureFor(ref.watch(itemFoodsProvider).value, recipeId);

/// [servings] as a chip says it: "½ bag", "3 medium", "1½ servings".
String chipText(double servings, ServingMeasure? measure) =>
    measure == null ? servingsText(servings) : measure.countText(servings);

/// What [servings] of [perServing] come to, in a line: "75 kcal · 1 g
/// protein"; empty when nothing is known.
String amountNumbers(FoodNumbers perServing, double servings) {
  final n = perServing * servings;
  return [
    if (n.kcal != null) kcalText(n.kcal!),
    if (n.protein != null) '${gramsText(n.protein!)} protein',
  ].join(' · ');
}

/// Changes how much of [entry] is eaten to [servings] (D-260), the same
/// from the Plan tab and the Month view: a planned dish's portion (and its
/// row in the log, if it has one, so both say the same), or a logged
/// food's servings. A skipped dish counts again. Says so, with Undo.
Future<void> setAmount(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  required LogEntry entry,
  required Day day,
  required double servings,
  ServingMeasure? measure,
}) async {
  final plans = ref.read(planRepositoryProvider);
  final log = ref.read(foodLogRepositoryProvider);
  final wasSkipped = entry.state == EntryState.skipped;
  Future<void> put(double s, {required bool skipped}) async {
    if (entry.fromPlan) {
      final id = entry.mealId!;
      await plans.setPortion(id, s);
      if (entry.logId != null) await log.setMealServings(entry, day, s);
      // Picking an amount for a skipped dish counts it again; Undo skips
      // it again.
      if (wasSkipped) {
        await plans.setStatus(
          id,
          skipped ? MealStatus.skipped : MealStatus.planned,
        );
      }
    } else {
      await log.setServings(entry.logId!, s);
    }
  }

  final before = entry.servings;
  if (before == servings && !wasSkipped) return;
  await put(servings, skipped: false);
  showSnackOn(
    messenger,
    _saidAmount(entry.title, servings, measure),
    actionLabel: 'Undo',
    onAction: () => put(before, skipped: wasSkipped),
  );
}

/// What the snack says: "Chips: ½ bag (14 g)"; "½ Banana (59 g)" when
/// the amount already names it.
String _saidAmount(String title, double servings, ServingMeasure? measure) {
  final amount = amountText(servings, measure);
  final named =
      measure != null &&
      unitByKey(measure.unit) == null &&
      (measure.word?.trim() ?? '').isEmpty;
  return named ? amount : '$title: $amount';
}

/// "How much?": chips for the usual amounts (one tap picks), and boxes
/// for any other: a count in the item's own words ("1.5 bags") and, when
/// its serving's weight is known, grams, each following the other; Save
/// takes them (D-260). For a recipe the count is in servings, with no
/// weight.
class AmountChooser extends StatefulWidget {
  const AmountChooser({
    super.key,
    required this.servings,
    required this.measure,
    required this.perServing,
    required this.onPick,
    this.skipped = false,
    this.onSkip,
  });

  /// How much is eaten now.
  final double servings;
  final ServingMeasure? measure;
  final FoodNumbers perServing;
  final ValueChanged<double> onPick;

  /// Shown as a "Skipped" chip first when [onSkip] is given.
  final bool skipped;
  final VoidCallback? onSkip;

  @override
  State<AmountChooser> createState() => _AmountChooserState();
}

class _AmountChooserState extends State<AmountChooser> {
  late final _count = TextEditingController(text: _countText(widget.servings));
  late final _grams = TextEditingController(text: _gramsText(widget.servings));

  /// What the boxes say, in servings; null when they don't read.
  double? _typed;

  String _countText(double s) {
    final m = widget.measure;
    return boxText(m == null ? s : m.countOf(s));
  }

  String _gramsText(double s) {
    final g = widget.measure?.gramsOf(s);
    return g == null ? '' : boxText(g.roundToDouble());
  }

  @override
  void initState() {
    super.initState();
    _typed = widget.servings;
  }

  @override
  void dispose() {
    _count.dispose();
    _grams.dispose();
    super.dispose();
  }

  bool _fits(double s) => s >= minServings && s <= maxServings;

  void _countChanged(String text) {
    final n = readAmount(text);
    final m = widget.measure;
    final s = n == null ? null : (m == null ? n : m.servingsOfCount(n));
    setState(() => _typed = s != null && _fits(s) ? s : null);
    if (s != null) _grams.text = _gramsText(s);
  }

  void _gramsChanged(String text) {
    final g = readAmount(text);
    final s = g == null ? null : widget.measure!.servingsOfGrams(g);
    setState(() => _typed = s != null && _fits(s) ? s : null);
    if (s != null) _count.text = _countText(s);
  }

  void _save() {
    final s = _typed;
    if (s == null) return;
    unfocus();
    widget.onPick(s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final m = widget.measure;
    final typed = _typed;
    final now = typed ?? widget.servings;
    final numbers = amountNumbers(widget.perServing, now);
    final changed =
        typed != null &&
        ((typed - widget.servings).abs() > 1e-6 || widget.skipped);
    InputDecoration box(String suffix, String label) => InputDecoration(
      labelText: label,
      suffixText: suffix,
      isDense: true,
      border: const OutlineInputBorder(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (widget.onSkip != null)
              ChoiceChip(
                label: const Text('Skipped'),
                selected: widget.skipped,
                onSelected: (_) => widget.onSkip!(),
              ),
            for (final s in amountChoices)
              ChoiceChip(
                label: Text(chipText(s, m)),
                selected: !widget.skipped && (widget.servings - s).abs() < 1e-6,
                onSelected: (_) => widget.onPick(s),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('amount-count'),
                controller: _count,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
                decoration: box(
                  m == null ? 'servings' : m.countLabel,
                  'How many',
                ),
                onChanged: _countChanged,
                onSubmitted: (_) => _save(),
              ),
            ),
            if (m != null && m.weighable) ...[
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('amount-grams'),
                  controller: _grams,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  decoration: box('g', 'Weighed'),
                  onChanged: _gramsChanged,
                  onSubmitted: (_) => _save(),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                typed == null
                    ? 'Type an amount above 0.'
                    : [
                        if (m != null) amountText(typed, m),
                        if (m == null) servingsText(typed),
                        if (numbers.isNotEmpty) numbers,
                      ].join(' · '),
                style: muted,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: changed ? _save : null,
              child: const Text('Save'),
            ),
          ],
        ),
        if (m != null && !m.weighable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'To weigh it, add its weight on its page, like '
              '"${formatAmount(quantity: m.quantity, unitKey: m.unit)}'
              '${unitByKey(m.unit) == null ? ' ${m.countLabel}' : ''} (100 g)".',
              style: muted,
            ),
          ),
      ],
    );
  }
}

/// A planned dish's "How much" sheet (D-260): what tapping a single item
/// on the Plan tab opens, and the ⋮ sheet's "How much you eat". A chip
/// closes it at once; [onOpen] adds a way to its page.
Future<void> showAmountSheet(
  BuildContext context, {
  required LogEntry entry,
  required Day day,
  required String when,
  VoidCallback? onOpen,
  String openLabel = 'Open its page',
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (ctx) => _AmountSheet(
    entry: entry,
    day: day,
    when: when,
    onOpen: onOpen,
    openLabel: openLabel,
  ),
);

class _AmountSheet extends ConsumerWidget {
  const _AmountSheet({
    required this.entry,
    required this.day,
    required this.when,
    required this.onOpen,
    required this.openLabel,
  });

  final LogEntry entry;
  final Day day;
  final String when;
  final VoidCallback? onOpen;
  final String openLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final measure = watchMeasure(ref, entry.recipeId);
    Future<void> pick(double s) async {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      await setAmount(
        ref,
        messenger,
        entry: entry,
        day: day,
        servings: s,
        measure: measure,
      );
    }

    Future<void> skip() async {
      final messenger = ScaffoldMessenger.of(context);
      final plans = ref.read(planRepositoryProvider);
      final id = entry.mealId!;
      final before = entry.mealStatus ?? MealStatus.planned;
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

    return SheetScaffold(
      title: entry.title,
      avoidKeyboard: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              when,
              if (measure != null) 'one serving is ${amountText(1, measure)}',
            ].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            entry.state == EntryState.planned
                ? 'How much will you eat?'
                : 'How much did you eat?',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          AmountChooser(
            servings: entry.servings,
            measure: measure,
            perServing: entry.perServing,
            skipped: entry.state == EntryState.skipped,
            onSkip: entry.fromPlan ? skip : null,
            onPick: pick,
          ),
          if (onOpen != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.info_outline),
                label: Text(openLabel),
                onPressed: () {
                  Navigator.pop(context);
                  onOpen!();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
