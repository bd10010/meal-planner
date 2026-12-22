import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/planner/aim.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/money.dart';
import '../common/sheets.dart';

/// "≈ 2,450 kcal · 95 g protein · 80 g fat · 300 g carbs": [t]'s numbers,
/// each held to its unit (L-114); null when there are none.
String? targetNumbers(PlanTargets? t) {
  if (t == null || t.isEmpty) return null;
  String n(double x) => x.round().toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return holdUnits(
    [
      if (t.kcal case final k?) '≈ ${n(k)} kcal',
      if (t.protein case final p?) '${n(p)} g protein',
      if (t.fat case final f?) '${n(f)} g fat',
      if (t.carbs case final c?) '${n(c)} g carbs',
    ].join(' · '),
  );
}

/// Adjust's Targets row (D-140): what plans aim at, or that they don't,
/// and the budget. [fromGraphs]: Weight and graphs' targets.
String describeAim(Aim aim, PlanTargets? fromGraphs) {
  final budget = aim.budgetCents == null
      ? null
      : '${wholeDollars(aim.budgetCents!.toDouble())} a week';
  final numbers = targetNumbers(aim.own ?? fromGraphs);
  final aiming = !aim.on
      ? 'Off: your dishes as set, 1 serving each'
      : numbers == null
      ? 'No targets yet'
      : '$numbers${aim.own == null ? '' : ' (just for planning)'}';
  return [aiming, ?budget].join(' · ');
}

/// Adjust → Targets (D-140): aim at the targets or not, which numbers
/// (Weight and graphs' or "just for planning"), a weekly budget, and how a
/// day splits between its meals. Every change goes straight to
/// [onChanged]; Done closes.
class PlanTargetsSheet extends StatefulWidget {
  const PlanTargetsSheet({
    super.key,
    required this.aim,
    required this.planned,
    required this.fromGraphs,
    required this.onChanged,
  });

  /// The current choice (read again after each change).
  final Aim Function() aim;

  /// The meals the plan has on every day ("All days at once"): always
  /// eaten, for each meal's part of the day.
  final Set<MealSlot> planned;

  /// Weight and graphs' targets (D-102, D-103); null when there are none.
  final PlanTargets? fromGraphs;
  final ValueChanged<Aim> onChanged;

  @override
  State<PlanTargetsSheet> createState() => _PlanTargetsSheetState();
}

class _PlanTargetsSheetState extends State<PlanTargetsSheet> {
  late final _boxes = {
    for (final k in _Box.values) k: TextEditingController(text: _text(k)),
  };
  late final _budget = TextEditingController(
    text: switch (widget.aim().budgetCents) {
      null => '',
      final c when c % 100 == 0 => '${c ~/ 100}',
      final c => (c / 100).toStringAsFixed(2),
    },
  );

  Aim get _aim => widget.aim();

  String _text(_Box k) {
    final t = _aim.own ?? widget.fromGraphs;
    final v = t == null ? null : k.of(t);
    return v == null ? '' : '${v.round()}';
  }

  void _change(Aim a) {
    widget.onChanged(a);
    setState(() {});
  }

  /// The numbers typed, as targets "just for planning".
  PlanTargets _typed() {
    double? n(_Box k) => switch (double.tryParse(_boxes[k]!.text.trim())) {
      final v? when v > 0 => v,
      _ => null,
    };
    return PlanTargets(
      kcal: n(_Box.kcal),
      protein: n(_Box.protein),
      fat: n(_Box.fat),
      carbs: n(_Box.carbs),
    );
  }

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    _budget.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final aim = _aim;
    final own = aim.own != null;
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
    Widget box(_Box k) => TextField(
      controller: _boxes[k],
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: k.label,
        suffixText: k.unit,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => _change(aim.copyWith(own: _typed)),
    );

    // The meals a usual day eats: planned, or still eaten. A skipped meal's
    // share goes to these, each by its size (Aim.goalShare, D-160).
    final eaten = {
      for (final s in MealSlot.values)
        if (widget.planned.contains(s) || aim.eatenWhenNotPlanned(s)) s,
    };
    final sum = eaten.fold(0, (n, s) => n + aim.shareOf(s));
    int ofDay(MealSlot s) => !eaten.contains(s) || sum <= 0
        ? 0
        : (aim.shareOf(s) * 100 / sum).round();

    return SheetScaffold(
      title: 'Targets',
      avoidKeyboard: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Aim at these targets'),
            subtitle: Text(
              aim.on
                  ? 'Your portion (½ to 2 servings) and, where a meal leaves '
                        'its sides to the recipe, extra sides bring each day '
                        'close.'
                  : 'Your dishes as set, 1 serving each.',
            ),
            value: aim.on,
            onChanged: (v) => _change(aim.copyWith(on: v)),
          ),
          label('Numbers'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Weight and graphs')),
              ButtonSegment(value: true, label: Text('Just for planning')),
            ],
            selected: {own},
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            onSelectionChanged: (v) {
              if (v.single) {
                // Start from Weight and graphs' numbers.
                for (final k in _Box.values) {
                  _boxes[k]!.text = switch (widget.fromGraphs) {
                    final t? => switch (k.of(t)) {
                      final x? => '${x.round()}',
                      null => '',
                    },
                    null => '',
                  };
                }
                _change(aim.copyWith(own: _typed));
              } else {
                _change(aim.copyWith(own: () => null));
              }
            },
          ),
          const SizedBox(height: 12),
          if (!own)
            Text(
              targetNumbers(widget.fromGraphs) ??
                  'None yet: set them in More → Weight and graphs, or type '
                      'some just for planning.',
              style: theme.textTheme.bodyMedium,
            )
          else ...[
            Row(
              children: [
                Expanded(child: box(_Box.kcal)),
                const SizedBox(width: 8),
                Expanded(child: box(_Box.protein)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: box(_Box.fat)),
                const SizedBox(width: 8),
                Expanded(child: box(_Box.carbs)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'For plans only: Weight and graphs keeps its own. A blank '
                'box is no target.',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
          ],
          label('Weekly budget', 'Plans lean cheaper to stay under it.'),
          TextField(
            controller: _budget,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: const InputDecoration(
              prefixText: r'$',
              suffixText: 'a week',
              hintText: 'No budget',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (text) {
              final dollars = double.tryParse(text.trim());
              _change(
                aim.copyWith(
                  budgetCents: () => dollars == null || dollars <= 0
                      ? null
                      : (dollars * 100).round(),
                ),
              );
            },
          ),
          label(
            'Split by meal',
            "Each meal's share of the day's targets. A skipped meal's "
                'share goes to the others.',
          ),
          for (final slot in MealSlot.values)
            _ShareRow(
              slot: slot,
              share: aim.shareOf(slot),
              ofDay: ofDay(slot),
              eaten: aim.eatenWhenNotPlanned(slot),
              onShare: (p) => _change(aim.withShare(slot, p)),
              onEaten: (e) => _change(aim.withEatenWhenNotPlanned(slot, e)),
            ),
        ],
      ),
    );
  }
}

enum _Box {
  kcal('Calories', 'kcal'),
  protein('Protein', 'g'),
  fat('Fat', 'g'),
  carbs('Carbs', 'g');

  const _Box(this.label, this.unit);
  final String label;
  final String unit;

  double? of(PlanTargets t) => switch (this) {
    kcal => t.kcal,
    protein => t.protein,
    fat => t.fat,
    carbs => t.carbs,
  };
}

/// One meal's share of the day (− 35% +), its real part of the day when
/// skipped meals change it ("40% of your day"), and whether it's still
/// eaten when not planned.
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.slot,
    required this.share,
    required this.ofDay,
    required this.eaten,
    required this.onShare,
    required this.onEaten,
  });

  final MealSlot slot;
  final int share;

  /// Its part of a usual day in %, skipped meals' shares spread over the
  /// rest; 0 when it isn't eaten.
  final int ofDay;
  final bool eaten;
  final ValueChanged<int> onShare;
  final ValueChanged<bool> onEaten;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(slot.label, style: theme.textTheme.bodyLarge),
                    // Only when skipped meals make it differ from the share.
                    if (ofDay != share)
                      Text('$ofDay% of your day', style: muted),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Less',
                icon: const Icon(Icons.remove),
                onPressed: share <= 0 ? null : () => onShare(share - 5),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '$share%',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              IconButton(
                tooltip: 'More',
                icon: const Icon(Icons.add),
                onPressed: share >= 100 ? null : () => onShare(share + 5),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('If not planned:', style: muted),
              ChoiceChip(
                label: const Text('Still eaten'),
                selected: eaten,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onEaten(true),
              ),
              ChoiceChip(
                label: const Text('Skipped'),
                selected: !eaten,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onEaten(false),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
