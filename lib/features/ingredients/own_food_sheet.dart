import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/money.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';

/// Opens the form for one of the owner's own ingredients (D-104): a new one
/// named [name], or [food] to change. Returns the saved food's id, or null.
Future<String?> showOwnFoodSheet(
  BuildContext context, {
  String name = '',
  OwnFood? food,
}) => showAppSheet<String>(
  context,
  scrollControlled: true,
  builder: (_) => OwnFoodSheet(name: name, food: food),
);

/// "190 kcal · 20 g protein · 7 g fat · 22 g carbs per 1 bar".
String ownFoodSummary(OwnFood f) {
  String n(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  final price = f.priceCents == null
      ? ''
      : ' · ${formatCents(f.priceCents!)}'
            '${f.priceFor == null ? '' : ' for ${f.priceFor!.text}'}';
  return '${n(f.kcal)}\u00a0kcal · ${n(f.protein)}\u00a0g protein · '
      '${n(f.fat)}\u00a0g fat · ${n(f.carbs)}\u00a0g carbs '
      'per ${f.per.text}$price';
}

/// "Planned for lunch and snack" (D-108); null when it isn't planned.
String? ownFoodMealsText(OwnFood f) {
  if (f.meals.isEmpty) return null;
  final names = [
    for (final s in [
      ...MealSlot.values,
    ]..sort((a, b) => a.usualHour - b.usualHour))
      if (f.meals.contains(s)) s.label.toLowerCase(),
  ];
  final list = names.length == 1
      ? names.single
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  return 'Planned for $list';
}

class OwnFoodSheet extends ConsumerStatefulWidget {
  const OwnFoodSheet({super.key, this.name = '', this.food});

  final String name;
  final OwnFood? food;

  @override
  ConsumerState<OwnFoodSheet> createState() => _OwnFoodSheetState();
}

class _OwnFoodSheetState extends ConsumerState<OwnFoodSheet> {
  late final _name = TextEditingController(
    text: widget.food?.name ?? widget.name,
  );
  late final _per = TextEditingController(text: widget.food?.per.text ?? '');
  late final _kcal = TextEditingController(text: _num(widget.food?.kcal));
  late final _protein = TextEditingController(text: _num(widget.food?.protein));
  late final _fat = TextEditingController(text: _num(widget.food?.fat));
  late final _carbs = TextEditingController(text: _num(widget.food?.carbs));
  late final _price = TextEditingController(
    text: widget.food?.priceCents == null
        ? ''
        : (widget.food!.priceCents! / 100).toStringAsFixed(2),
  );
  late final _priceFor = TextEditingController(
    text: widget.food?.priceFor?.text ?? '',
  );
  late final Set<MealSlot> _meals = {...?widget.food?.meals};
  bool _tried = false;
  bool _saving = false;

  static String _num(double? v) {
    if (v == null || (v == 0)) return '';
    return v == v.roundToDouble() ? '${v.round()}' : '$v';
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _per,
      _kcal,
      _protein,
      _fat,
      _carbs,
      _price,
      _priceFor,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static double _value(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

  int? get _cents {
    final v = double.tryParse(
      _price.text.trim().replaceAll(',', '.').replaceAll(RegExp(r'[^\d.]'), ''),
    );
    return v == null ? null : (v * 100).round();
  }

  /// The food as filled in, or null while the name or amount is missing.
  OwnFood? get _food {
    final per = parseFoodAmount(_per.text);
    if (_name.text.trim().isEmpty || per == null) return null;
    final cents = _cents;
    return OwnFood(
      id: widget.food?.id ?? '',
      name: _name.text.trim(),
      per: per,
      kcal: _value(_kcal),
      protein: _value(_protein),
      fat: _value(_fat),
      carbs: _value(_carbs),
      priceCents: cents,
      priceFor: cents == null ? null : parseFoodAmount(_priceFor.text),
      meals: _meals,
    );
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final food = _food;
    if (food == null || _saving) return;
    _saving = true;
    final navigator = Navigator.of(context);
    final id = await ref.read(ownFoodRepositoryProvider).save(food);
    unfocus(); // L-010
    navigator.pop(id);
  }

  Widget _number(TextEditingController c, String label, String suffix) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
          LengthLimitingTextInputFormatter(6),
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
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final per = parseFoodAmount(_per.text);
    final food = _food;
    final priceProblem = food?.priceProblem;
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
                widget.food == null ? 'New food' : 'Edit food',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Copy the numbers from its label.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.none,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: 'e.g. Kroger protein bar',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  errorText: _tried && _name.text.trim().isEmpty
                      ? 'Give it a name'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _per,
                autofocus: widget.food == null && widget.name.isNotEmpty,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Serving size',
                  hintText: '1 bar · 2 tbsp (32 g) · 100 g',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  errorText: _tried && per == null
                      ? 'The serving on the label, like "1 bar" or "100 g"'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _number(_kcal, 'Calories', 'kcal')),
                  const SizedBox(width: 12),
                  Expanded(child: _number(_protein, 'Protein', 'g')),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _number(_fat, 'Fat', 'g')),
                  const SizedBox(width: 12),
                  Expanded(child: _number(_carbs, 'Carbs', 'g')),
                ],
              ),
              const SizedBox(height: 8),
              // A single item a plan can use (D-108).
              const SectionHeading(
                'Plan as a single item',
                info:
                    'Generate can add it as a side at the meals you pick '
                    'here, or make a whole meal of single items (Plan '
                    'settings → a meal → Main dish).',
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final slot in [
                    ...MealSlot.values,
                  ]..sort((a, b) => a.usualHour - b.usualHour))
                    FilterChip(
                      label: Text(slot.label),
                      selected: _meals.contains(slot),
                      onSelected: (on) => setState(
                        () => on ? _meals.add(slot) : _meals.remove(slot),
                      ),
                    ),
                ],
              ),
              const SectionHeading(
                'Price',
                info:
                    'Optional. Plans use it for their cost and the weekly '
                    'budget.\nPackage size: what the price buys, like "6 '
                    'bars". Blank means one serving.',
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      key: const Key('own-price'),
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                        LengthLimitingTextInputFormatter(7),
                      ],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Price',
                        prefixText: r'$',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('own-price-for'),
                      controller: _priceFor,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Package size',
                        hintText: per == null
                            ? 'e.g. 6 bars'
                            : 'blank: ${per.text}',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              if (priceProblem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    priceProblem,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      unfocus(); // L-010
                      Navigator.pop(context);
                    },
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
