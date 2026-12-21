import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/food.dart';
import '../../domain/nutrition/food_match.dart';
import '../../domain/nutrition/grams.dart';
import '../../domain/nutrition/ingredient_suggestions.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import 'own_food_sheet.dart';

/// Opens the "+ Add ingredient" pop-up (D-104). Each line made is handed
/// to [onLine] ("2 cups flour, sifted"): several with "Add another", one
/// with "Add". With [editing], it changes that line ("Save"), and
/// [onRemove] takes it out.
Future<void> showIngredientSheet(
  BuildContext context, {
  required void Function(String line) onLine,
  IngredientLine? editing,
  VoidCallback? onRemove,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) =>
      IngredientSheet(onLine: onLine, editing: editing, onRemove: onRemove),
);

/// What an ingredient line comes to: the food it counts as and, with an
/// amount, its numbers. Null food: nothing matches its name.
class LineNutrition {
  const LineNutrition(this.food, this.measured);
  final Food? food;
  final Measured? measured;
}

/// For a line as written: a range counts as its middle, as in a recipe's
/// estimate (D-082).
LineNutrition lineNutrition(IngredientLine line) {
  final q = line.quantity;
  if (q == null || q <= 0) {
    return LineNutrition(matchFood(line.name, unitKey: line.unit), null);
  }
  final m = measure(
    name: line.name,
    quantity: line.quantityMax == null ? q : (q + line.quantityMax!) / 2,
    unit: line.unit,
    note: line.note,
  );
  return LineNutrition(m?.food ?? matchFood(line.name, unitKey: line.unit), m);
}

/// "280 kcal · 24 g protein · 18 g fat · 2 g carbs · ≈ $1.10".
String measuredText(Measured m) =>
    [
          kcalText(m.kcal),
          '${gramsText(m.protein)} protein',
          '${gramsText(m.fat)} fat',
          '${gramsText(m.carbs)} carbs',
          if (m.food.priced && m.cents > 0) approxMoney(m.cents),
        ]
        .join(' · ')
        .replaceAll(' kcal', '\u00a0kcal')
        .replaceAll(' g ', '\u00a0g ')
        .replaceAll('≈ ', '≈\u00a0');

/// "Your ingredient" (their own, by this name), "Counted as chicken thigh".
String _countedAs(Food food, String name) {
  final own = food.id.startsWith('own:');
  final shown = foodName(food);
  if (own && shown.trim().toLowerCase() == name.trim().toLowerCase()) {
    return 'Your ingredient';
  }
  return own ? 'Counted as $shown (yours)' : 'Counted as $shown';
}

/// The food's name as the owner sees it: their own one's, or the table's.
String foodName(Food f) =>
    f.match.isNotEmpty && f.id.startsWith('own:') ? f.match.first : f.id;

class IngredientSheet extends ConsumerStatefulWidget {
  const IngredientSheet({
    super.key,
    required this.onLine,
    this.editing,
    this.onRemove,
  });

  final void Function(String line) onLine;
  final IngredientLine? editing;
  final VoidCallback? onRemove;

  @override
  ConsumerState<IngredientSheet> createState() => _IngredientSheetState();
}

class _IngredientSheetState extends ConsumerState<IngredientSheet> {
  late final _amount = TextEditingController(
    text: widget.editing == null
        ? ''
        : formatAmount(
            quantity: widget.editing!.quantity,
            quantityMax: widget.editing!.quantityMax,
            unitKey: widget.editing!.unit,
          ),
  );
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _note = TextEditingController(text: widget.editing?.note ?? '');
  late bool _optional = widget.editing?.optional ?? false;
  final _amountFocus = FocusNode();
  final _nameFocus = FocusNode();

  /// Lines added with "Add another", to say so.
  int _added = 0;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_amount, _name, _note]) {
      c.dispose();
    }
    _amountFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  String get _lineText => ingredientLineText(
    amount: _amount.text,
    name: _name.text,
    note: _note.text,
    optional: _optional,
  );

  IngredientLine? get _line => switch (parseIngredientLine(_lineText)) {
    final IngredientLine l when _name.text.trim().isNotEmpty => l,
    _ => null,
  };

  void _done({required bool another}) {
    if (_name.text.trim().isEmpty) return;
    widget.onLine(_lineText);
    if (another) {
      setState(() {
        _added++;
        _amount.clear();
        _name.clear();
        _note.clear();
        _optional = false;
      });
      _amountFocus.requestFocus();
    } else {
      unfocus(); // L-010
      Navigator.pop(context);
    }
  }

  void _pick(IngredientSuggestion s) {
    setState(() => _name.text = s.name);
    if (_amount.text.trim().isEmpty) {
      _amountFocus.requestFocus();
    } else {
      unfocus();
    }
  }

  Future<void> _addNutrition() async {
    final name = _name.text.trim();
    await showOwnFoodSheet(context, name: name);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    // Rebuilt when the owner's own ingredients change (added just now).
    ref.watch(ownFoodsProvider);
    final used = ref.watch(ingredientNamesProvider).value ?? const [];
    final editing = widget.editing != null;
    final showSuggestions = _nameFocus.hasFocus;
    final suggestions = showSuggestions
        ? suggestIngredients(_name.text, used: used, limit: 6)
              .where(
                (s) => s.name.toLowerCase() != _name.text.trim().toLowerCase(),
              )
              .toList()
        : const <IngredientSuggestion>[];
    final line = _line;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Padding(
      // Above the keyboard while typing.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: media.size.height * 0.85 - media.viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editing ? 'Change ingredient' : 'Add ingredient',
                style: theme.textTheme.titleLarge,
              ),
              if (_added > 0)
                Text(_added == 1 ? '1 added' : '$_added added', style: muted),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: TextField(
                      key: const Key('ingredient-amount'),
                      controller: _amount,
                      focusNode: _amountFocus,
                      autofocus: !editing,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _nameFocus.requestFocus(),
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        hintText: '2 cups',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('ingredient-name'),
                      controller: _name,
                      focusNode: _nameFocus,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => editing ? null : _done(another: true),
                      decoration: const InputDecoration(
                        labelText: 'Ingredient',
                        hintText: 'flour',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              for (final s in suggestions)
                _SuggestionTile(suggestion: s, onTap: () => _pick(s)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _note,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        hintText: 'chopped',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('Optional'),
                    selected: _optional,
                    onSelected: (v) => setState(() => _optional = v),
                  ),
                ],
              ),
              if (line != null) ...[
                const SizedBox(height: 12),
                _NutritionCard(line: line, onAddNutrition: _addNutrition),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (editing && widget.onRemove != null)
                    TextButton(
                      onPressed: () {
                        unfocus(); // L-010
                        Navigator.pop(context);
                        widget.onRemove!();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      child: const Text('Remove'),
                    ),
                  const Spacer(),
                  if (!editing)
                    OutlinedButton(
                      onPressed: line == null
                          ? null
                          : () => _done(another: true),
                      child: const Text('Add another'),
                    ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: line == null
                        ? null
                        : () => _done(another: false),
                    child: Text(editing ? 'Save' : 'Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.suggestion, required this.onTap});

  final IngredientSuggestion suggestion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    final food = s.food;
    final subtitle = s.own
        ? 'Yours'
        : food == null
        ? 'No nutrition yet'
        : foodName(food) == s.name.toLowerCase()
        ? null
        : 'Counted as ${foodName(food)}';
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      visualDensity: VisualDensity.compact,
      leading: Icon(s.own ? Icons.person_outline : Icons.add, size: 20),
      title: Text(s.name),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: onTap,
    );
  }
}

/// What the line comes to, or how to give it numbers.
class _NutritionCard extends StatelessWidget {
  const _NutritionCard({required this.line, required this.onAddNutrition});

  final IngredientLine line;
  final VoidCallback onAddNutrition;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final n = lineNutrition(line);
    final food = n.food;
    final m = n.measured;
    final hasAmount = (line.quantity ?? 0) > 0;
    final children = <Widget>[];
    if (food == null) {
      children.addAll([
        Text('No nutrition for “${line.name}” yet.', style: muted),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add its nutrition'),
            onPressed: onAddNutrition,
          ),
        ),
      ]);
    } else if (m != null) {
      children.addAll([
        Text('≈\u00a0${measuredText(m)}', style: theme.textTheme.bodyMedium),
        Text(_countedAs(food, line.name), style: muted),
      ]);
    } else {
      children.add(
        Text(
          hasAmount
              ? '${_countedAs(food, line.name)}, but that amount can’t be '
                    'weighed: try grams or a count.'
              : '${_countedAs(food, line.name)}. Give an amount to see its '
                    'nutrition.',
          style: muted,
        ),
      );
    }
    return Container(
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
