import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';
import '../../domain/body/targets.dart';
import '../../domain/body/weight.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'weight_providers.dart';

/// "≈ 2,100 kcal · 130 g protein · 70 g fat · 230 g carbs". Each number
/// is held to its unit and word by no-break spaces, so a line wraps only
/// between them, never as "340 / g carbs".
String targetsText(Targets t) => [
  if (t.kcal case final k?)
    '≈$_nb${NumberFormat.decimalPattern().format(k)}${_nb}kcal',
  if (t.protein case final p?) '$p${_nb}g${_nb}protein',
  if (t.fat case final f?) '$f${_nb}g${_nb}fat',
  if (t.carbs case final c?) '$c${_nb}g${_nb}carbs',
].join(' · ');

const _nb = '\u00a0';

/// Opens the targets sheet; says so when they're saved.
Future<void> editTargets(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final profile = await ref.read(settingsRepositoryProvider).profile();
  if (!context.mounted) return;
  final saved = await showAppSheet<BodyProfile>(
    context,
    scrollControlled: true,
    builder: (_) => TargetsSheet(profile: profile ?? const BodyProfile()),
  );
  if (saved == null) return;
  await ref.read(settingsRepositoryProvider).setBodyProfile(saved);
  showSnackOn(messenger, 'Targets saved');
}

// What each ⓘ says (D-151).
const _goalInfo =
    'Lose: about 500 kcal a day under what keeps your weight steady.\n'
    'Keep: what keeps it steady.\n'
    'Gain: about 300 kcal a day over it.\n'
    'Losing or gaining also raises the protein target.';
const _aboutInfo =
    'Sex, age and height go into the usual calorie formula '
    '(Mifflin–St Jeor), with your trend weight from the weigh-ins.';
const _activityInfo =
    'How much you move on a usual day. More activity means more calories.';
const _targetsInfo =
    'Calories: the formula, plus or minus your goal. Protein: from your '
    'weight. Fat: 30% of the calories. Carbs: the rest.\n'
    'An estimate: change it any time, or set your own.';

/// What the targets are worked out from (D-102): goal, sex (for the
/// formula), birth year, height, activity; or the owner's own numbers.
/// Pops the profile to save.
@visibleForTesting
class TargetsSheet extends ConsumerStatefulWidget {
  const TargetsSheet({super.key, required this.profile});

  final BodyProfile profile;

  @override
  ConsumerState<TargetsSheet> createState() => _TargetsSheetState();
}

class _TargetsSheetState extends ConsumerState<TargetsSheet> {
  late BodyProfile _p = widget.profile;
  late bool _own = widget.profile.hasOwn;

  // The sheet's own (L-023).
  late final _year = TextEditingController(
    text: widget.profile.birthYear?.toString() ?? '',
  );
  late final _cm = TextEditingController(
    text: widget.profile.heightCm?.round().toString() ?? '',
  );
  late final _feet = TextEditingController();
  late final _inches = TextEditingController();
  late final _kcal = TextEditingController(
    text: widget.profile.ownKcal?.toString() ?? '',
  );
  late final _protein = TextEditingController(
    text: widget.profile.ownProtein?.toString() ?? '',
  );
  late final _fat = TextEditingController(
    text: widget.profile.ownFat?.toString() ?? '',
  );
  late final _carbs = TextEditingController(
    text: widget.profile.ownCarbs?.toString() ?? '',
  );

  @override
  void initState() {
    super.initState();
    if (widget.profile.heightCm case final cm?) {
      final (ft, inch) = feetInchesOf(cm);
      _feet.text = '$ft';
      _inches.text = '$inch';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _year,
      _cm,
      _feet,
      _inches,
      _kcal,
      _protein,
      _fat,
      _carbs,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _height(WeightUnit unit) {
    double? cm;
    if (unit == WeightUnit.kg) {
      cm = double.tryParse(_cm.text.trim());
    } else if (int.tryParse(_feet.text.trim()) case final ft?) {
      cm = cmOf(ft, double.tryParse(_inches.text.trim()) ?? 0);
    }
    if (cm != null && (cm < 100 || cm > 250)) cm = null;
    setState(() => _p = _p.copyWith(heightCm: () => cm));
  }

  BodyProfile get _toSave => _own
      ? _p.copyWith(
          ownKcal: () => int.tryParse(_kcal.text.trim()),
          ownProtein: () => int.tryParse(_protein.text.trim()),
          ownFat: () => int.tryParse(_fat.text.trim()),
          ownCarbs: () => int.tryParse(_carbs.text.trim()),
        )
      : _p.withoutOwn;

  Widget _number(
    TextEditingController c,
    String label, {
    String? suffix,
    ValueChanged<String>? onChanged,
  }) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    // Whole numbers, four digits at most (a year, the calories).
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ],
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      border: const OutlineInputBorder(),
      isDense: true,
    ),
    onChanged: onChanged ?? (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final unit = ref.watch(weightUnitProvider).value ?? WeightUnit.lb;
    final trend = ref.watch(weightTrendProvider);
    final kg = trend == null || trend.isEmpty ? null : trend.last.trend / 1000;
    final year = ref.watch(clockProvider)().year;
    final worked = targetsFor(_p.withoutOwn, kg: kg, year: year);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetScaffold(
        title: 'Nutrition targets',
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context, _toSave),
            child: const Text('Save'),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeading('Goal', first: true, info: _goalInfo),
            const SizedBox(height: 4),
            SegmentedButton<Goal>(
              segments: [
                for (final g in Goal.values)
                  ButtonSegment(value: g, label: Text('${g.label} weight')),
              ],
              selected: {_p.goal},
              showSelectedIcon: false,
              onSelectionChanged: (s) =>
                  setState(() => _p = _p.copyWith(goal: s.single)),
            ),
            const SectionHeading('About you', info: _aboutInfo),
            const SizedBox(height: 4),
            SegmentedButton<Sex>(
              segments: [
                for (final s in Sex.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {?_p.sex},
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(
                () => _p = _p.copyWith(sex: () => s.isEmpty ? null : s.single),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _number(
                    _year,
                    'Year born',
                    onChanged: (v) {
                      final y = int.tryParse(v.trim());
                      setState(
                        () => _p = _p.copyWith(
                          birthYear: () =>
                              y != null && y > year - 110 && y < year - 10
                              ? y
                              : null,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                if (unit == WeightUnit.kg)
                  Expanded(
                    child: _number(
                      _cm,
                      'Height',
                      suffix: 'cm',
                      onChanged: (_) => _height(unit),
                    ),
                  )
                else ...[
                  Expanded(
                    child: _number(
                      _feet,
                      // Too narrow for "Height, ft": the row reads
                      // Year born · Feet · Inches.
                      'Feet',
                      suffix: 'ft',
                      onChanged: (_) => _height(unit),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _number(
                      _inches,
                      'Inches',
                      suffix: 'in',
                      onChanged: (_) => _height(unit),
                    ),
                  ),
                ],
              ],
            ),
            const SectionHeading('Activity', info: _activityInfo),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final a in Activity.values)
                  ChoiceChip(
                    label: Text(a.label),
                    selected: _p.activity == a,
                    onSelected: (_) =>
                        setState(() => _p = _p.copyWith(activity: a)),
                  ),
              ],
            ),
            const SectionHeading('Your targets', info: _targetsInfo),
            const SizedBox(height: 4),
            Card(
              margin: EdgeInsets.zero,
              color: theme.colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: worked != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            targetsText(worked),
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            'a day, at your trend weight of '
                            '${weightText((kg! * 1000).round(), unit)}. An '
                            'estimate.',
                            style: muted,
                          ),
                        ],
                      )
                    : Text(
                        kg == null
                            ? 'Add a weigh-in first: the formula needs your '
                                  'weight.'
                            : 'Fill in the rest to see your targets.',
                        style: muted,
                      ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Set my own'),
              subtitle: _own
                  ? const Text('Leave a box blank for no target')
                  : null,
              value: _own,
              onChanged: (on) => setState(() => _own = on),
            ),
            if (_own) ...[
              Row(
                children: [
                  Expanded(child: _number(_kcal, 'Calories', suffix: 'kcal')),
                  const SizedBox(width: 12),
                  Expanded(child: _number(_protein, 'Protein', suffix: 'g')),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _number(_fat, 'Fat', suffix: 'g')),
                  const SizedBox(width: 12),
                  Expanded(child: _number(_carbs, 'Carbs', suffix: 'g')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
