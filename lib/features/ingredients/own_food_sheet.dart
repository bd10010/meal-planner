import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/nutrition/food.dart';
import '../../domain/nutrition/food_list.dart';
import '../../domain/nutrition/nutrition_label.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/money.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../receipts/receipt_providers.dart';

/// Opens the form for one of the owner's own ingredients (D-104): a new one
/// named [name], or [food] to change. With [bought], a new one is
/// restaurant or store food (D-180), at [place]. With [scan], it opens
/// the label scanner first (D-200). With [copyOf], a new one filled in
/// from one of the app's foods (D-250). Returns the saved food's id, or
/// null.
Future<String?> showOwnFoodSheet(
  BuildContext context, {
  String name = '',
  OwnFood? food,
  Food? copyOf,
  BoughtFrom? bought,
  String place = '',
  bool scan = false,
}) => showAppSheet<String>(
  context,
  scrollControlled: true,
  builder: (_) => OwnFoodSheet(
    name: name,
    food: food,
    copyOf: copyOf,
    bought: bought,
    place: place,
    scan: scan,
  ),
);

/// "190 kcal", "20 g protein", …: the numbers typed in, blanks left out;
/// "No calories yet" first when they're blank (D-241).
List<String> ownNumberParts(OwnFood f) {
  String n(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  return [
    if (f.kcal case final k?) '${n(k)}\u00a0kcal' else 'No calories yet',
    if (f.protein case final p?) '${n(p)}\u00a0g protein',
    if (f.fat case final x?) '${n(x)}\u00a0g fat',
    if (f.carbs case final c?) '${n(c)}\u00a0g carbs',
  ];
}

/// "190 kcal · 20 g protein · 7 g fat · 22 g carbs per 1 bar"; "No
/// calories yet per 1 medium" when they were left blank (D-241).
String ownFoodSummary(OwnFood f) {
  final price = f.priceCents == null
      ? ''
      : ' · ${formatCents(f.priceCents!)}'
            '${f.priceFor == null ? '' : ' for ${f.priceFor!.text}'}';
  return '${ownNumberParts(f).join(' · ')} per ${f.per.text}$price';
}

/// "Planned for lunch and snack" (D-108), "A drink for breakfast"
/// (D-210); null when it isn't planned ("A drink" for a drink).
String? ownFoodMealsText(OwnFood f) {
  if (f.meals.isEmpty) return f.isDrink ? 'A drink' : null;
  final names = [
    for (final s in [
      ...MealSlot.values,
    ]..sort((a, b) => a.usualHour - b.usualHour))
      if (f.meals.contains(s)) s.label.toLowerCase(),
  ];
  final list = names.length == 1
      ? names.single
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  return f.isDrink ? 'A drink for $list' : 'Good for $list';
}

class OwnFoodSheet extends ConsumerStatefulWidget {
  const OwnFoodSheet({
    super.key,
    this.name = '',
    this.food,
    this.copyOf,
    this.bought,
    this.place = '',
    this.scan = false,
  });

  final String name;

  /// Opens the label scanner as the sheet opens (D-200).
  final bool scan;
  final OwnFood? food;

  /// For a new one: the app's food it starts as a copy of (D-250).
  final Food? copyOf;

  /// For a new one: restaurant or store food (D-180), and where.
  final BoughtFrom? bought;
  final String place;

  @override
  ConsumerState<OwnFoodSheet> createState() => _OwnFoodSheetState();
}

class _OwnFoodSheetState extends ConsumerState<OwnFoodSheet> {
  late final _name = TextEditingController(
    text: widget.food?.name ?? widget.name,
  );

  /// Restaurant or store food (D-180); null: one of My foods. Kept as it
  /// is for an edit, but Restaurant and Store can be swapped.
  late BoughtFrom? _bought = widget.food == null
      ? widget.bought
      : widget.food!.bought;
  late final _place = TextEditingController(
    text: widget.food?.place ?? widget.place,
  );
  late final _per = TextEditingController(
    text:
        widget.food?.per.text ??
        (widget.bought == null ? '' : _servingWord(widget.bought!)),
  );

  static String _servingWord(BoughtFrom b) =>
      b == BoughtFrom.restaurant ? '1 order' : '';

  bool get _restaurant => _bought == BoughtFrom.restaurant;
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

  /// A drink, not a food (D-210).
  late bool _drink = widget.food?.isDrink ?? false;
  bool _tried = false;
  bool _saving = false;

  /// The label scanned (D-200), and whether its numbers are filled in for
  /// the whole package (else one serving, as printed).
  NutritionLabel? _label;
  bool _whole = true;
  bool _reading = false;

  /// What the scan says: what was read, or why nothing was.
  String? _scanNote;
  bool _scanFailed = false;

  /// The serving size and package size the scan filled in, to tell them
  /// from what the owner typed.
  String? _autoPer, _autoPriceFor;

  @override
  void initState() {
    super.initState();
    if (widget.copyOf case final f?) _copy(f);
    if (widget.scan) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scan();
      });
    }
  }

  /// Fills in one of the app's foods (D-250): its name, its numbers for
  /// 100 g, and its price for that much. A 0 is written as 0 (known).
  void _copy(Food f) {
    String n(double v) {
      final r = double.parse(v.toStringAsFixed(1));
      return r == r.roundToDouble() ? '${r.round()}' : '$r';
    }

    _name.text = foodName(f.id);
    _per.text = '100 g';
    _kcal.text = n(f.kcal);
    _protein.text = n(f.protein);
    _fat.text = n(f.fat);
    _carbs.text = n(f.carbs);
    final cents = (f.centsPerKg / 10).round();
    if (f.priced && cents > 0) _price.text = (cents / 100).toStringAsFixed(2);
  }

  /// Takes a photo of the label and fills in what it says (D-200).
  Future<void> _scan() async {
    final scanner = ref.read(receiptScannerProvider);
    final textLog = ref.read(labelTextLogProvider);
    final now = ref.read(clockProvider)();
    final List<String>? photos;
    try {
      photos = await scanner.scan(pages: 1);
    } on Object catch (e) {
      if (mounted) _noted("The scanner couldn't start ($e)", failed: true);
      return;
    }
    if (photos == null || photos.isEmpty || !mounted) return;
    setState(() => _reading = true);
    var label = const NutritionLabel();
    String? problem;
    try {
      final pages = [for (final p in photos) await scanner.read(p)];
      unawaited(textLog.keep(pages, now));
      label = readNutritionLabelPage(pages.first);
    } on Object catch (e) {
      problem = "The photo couldn't be read ($e)";
    } finally {
      await scanner.discard(photos);
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      if (problem != null || label.isEmpty) {
        _scanNote =
            problem ??
            'No nutrition label found in the photo. Try again closer, '
                'or type the numbers.';
        _scanFailed = true;
        return;
      }
      _label = label;
      _whole = label.hasPackage;
      _scanFailed = label.missing.isNotEmpty;
      _scanNote = label.missing.isEmpty
          ? 'Filled in from the label. Check the numbers.'
          : 'Not read: ${label.missing.join(', ')}. Type '
                '${label.missing.length == 1 ? 'it' : 'them'} in.';
      _fill();
    });
  }

  void _noted(String note, {bool failed = false}) => setState(() {
    _scanNote = note;
    _scanFailed = failed;
  });

  /// The package's word, from the name as it is now: "can".
  String get _packageWord => packageWord(_name.text);

  /// Puts the scanned label's numbers in the boxes, for the whole package
  /// or one serving. Numbers it didn't read are left as they are.
  void _fill() {
    final l = _label;
    if (l == null) return;
    final whole = _whole && l.hasPackage;
    String n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
    void set(TextEditingController c, double? v) {
      if (v != null) c.text = n(v);
    }

    final per = whole ? l.package(_packageWord) : l.serving;
    if (per != null) _per.text = _autoPer = per.text;
    set(_kcal, whole ? l.whole(l.kcal, kcal: true) : l.kcal);
    set(_protein, whole ? l.whole(l.protein) : l.protein);
    set(_fat, whole ? l.whole(l.fat) : l.fat);
    set(_carbs, whole ? l.whole(l.carbs) : l.carbs);
    // The price is usually for the whole package: blank means that when
    // the numbers are for it; else say what the price buys.
    final typedFor = _priceFor.text.trim();
    if (typedFor.isEmpty || typedFor == _autoPriceFor) {
      final package = l.package(_packageWord);
      _autoPriceFor = whole || package == null ? '' : package.text;
      _priceFor.text = _autoPriceFor!;
    }
  }

  /// The name changed: a package filled in by the scan takes its word
  /// ("Canned potatoes" makes it "1 can (455 g)").
  void _nameChanged() {
    final l = _label;
    if (l == null || !l.hasPackage || _per.text != _autoPer) return;
    final word = _packageWord;
    final package = l.package(word)!.text;
    if (_whole) {
      _per.text = _autoPer = package;
    } else if (_priceFor.text == _autoPriceFor) {
      _priceFor.text = _autoPriceFor = package;
    }
  }

  /// "Scan its label", and what came of it.
  List<Widget> _scanParts(ThemeData theme) {
    final l = _label;
    return [
      const SizedBox(height: 12),
      OutlinedButton.icon(
        key: const Key('scan-label'),
        onPressed: _reading ? null : _scan,
        icon: _reading
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.document_scanner_outlined),
        label: Text(
          _reading
              ? 'Reading the label…'
              : l == null
              ? 'Scan its label'
              : 'Scan again',
        ),
      ),
      if (_scanNote != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _scanNote!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: _scanFailed
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      if (l != null && l.hasPackage) ...[
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          key: const Key('label-whole'),
          segments: [
            ButtonSegment(value: true, label: Text('Whole $_packageWord')),
            const ButtonSegment(value: false, label: Text('1 serving')),
          ],
          selected: {_whole},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _whole = s.single;
            _fill();
          }),
        ),
      ],
    ];
  }

  static String _num(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? '${v.round()}' : '$v';
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _place,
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

  /// What's typed in a number box; null when it's blank (D-241: not
  /// known, never 0). A typed "0" is 0.
  static double? _value(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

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
      // A restaurant's price is for one serving.
      priceFor: cents == null || _restaurant
          ? null
          : parseFoodAmount(_priceFor.text),
      meals: _meals,
      place: _bought == null ? '' : _place.text.trim(),
      bought: _bought,
      course: _drink && !_restaurant ? ItemCourse.drink : ItemCourse.food,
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

  /// Where it's from and whether a restaurant's or a store's (D-180), with
  /// the places already saved to pick from.
  List<Widget> _whereFields(ThemeData theme) {
    final typed = _place.text.trim().toLowerCase();
    final places =
        {
              for (final f
                  in ref.watch(ownFoodsProvider).value ?? const <OwnFood>[])
                if (f.bought == _bought && f.place.trim().isNotEmpty)
                  f.place.trim(),
            }
            .where(
              (p) =>
                  p.toLowerCase() != typed && p.toLowerCase().startsWith(typed),
            )
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [
      const SizedBox(height: 12),
      SegmentedButton<BoughtFrom>(
        segments: [
          for (final b in const [BoughtFrom.restaurant, BoughtFrom.store])
            ButtonSegment(value: b, label: Text(b.label)),
        ],
        selected: {_bought!},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => _bought = s.single),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('own-place'),
        controller: _place,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Where',
          hintText: _restaurant ? "e.g. McDonald's" : 'Optional, e.g. Walmart',
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      if (places.isNotEmpty)
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final p in places.take(12))
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 6),
                  child: ActionChip(
                    label: Text(p),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _place.text = p;
                      _place.selection = TextSelection.collapsed(
                        offset: p.length,
                      );
                    }),
                  ),
                ),
            ],
          ),
        ),
    ];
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
                _restaurant
                    ? 'Restaurants list nutrition on their menu or website.'
                    : 'Scan its label, or copy the numbers from it.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!_restaurant) ..._scanParts(theme),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.none,
                onChanged: (_) => setState(_nameChanged),
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: _bought == null
                      ? 'e.g. Kroger protein bar'
                      : _restaurant
                      ? 'e.g. Cheeseburger'
                      : 'e.g. Frozen pizza',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  errorText: _tried && _name.text.trim().isEmpty
                      ? 'Give it a name'
                      : null,
                ),
              ),
              if (_bought != null) ..._whereFields(theme),
              const SizedBox(height: 12),
              TextField(
                controller: _per,
                autofocus: widget.food == null && widget.name.isNotEmpty,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Serving size',
                  hintText: _restaurant
                      ? '1 burger · 1 order · 1 bowl'
                      : '1 bar · 2 tbsp (32 g) · 100 g',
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
              // A simple food a plan can use (D-108).
              _restaurant
                  ? const SectionHeading(
                      'Plan it for',
                      info:
                          'Generate can make it the main dish of the meals '
                          'you pick here, with nothing added to it. Pick '
                          'none to add it only yourself, with a meal\'s +.',
                    )
                  : const SectionHeading(
                      'Plan it for',
                      info:
                          'Generate can add it as a side at the meals you '
                          'pick here, or make a meal of simple foods like it '
                          '(Plan settings → a meal → Main dish).\n'
                          'Pick none and it only comes with recipes that '
                          'list it as a side.',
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
              // A drink goes in a meal's Drinks, not its sides (D-210).
              if (!_restaurant)
                SwitchListTile(
                  key: const Key('own-drink'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text("It's a drink"),
                  subtitle: const Text('Planned as a drink, not a side'),
                  value: _drink,
                  onChanged: (v) => setState(() => _drink = v),
                ),
              SectionHeading(
                'Price',
                info: _restaurant
                    ? 'Optional: what one serving costs. Plans use it for '
                          'their cost and the weekly budget.'
                    : 'Optional. Plans use it for their cost and the weekly '
                          'budget.\nPackage size: what the price buys, like '
                          '"6 bars". Blank means one serving.',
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
                  if (!_restaurant) ...[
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
                ],
              ),
              if (priceProblem != null && !_restaurant)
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
