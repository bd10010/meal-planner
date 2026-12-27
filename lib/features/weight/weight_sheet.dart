import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/body/weight.dart';
import '../../domain/planner/day.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/plan_format.dart';
import 'weight_providers.dart';

/// "today", "yesterday", "Tue 15 Dec": for "Saved 172.4 lb for today".
String weighInDay(Day d, Day today) => switch (today.difference(d)) {
  0 => 'today',
  1 => 'yesterday',
  _ => shortDay(d),
};

/// A weigh-in in a list: "Today · Tue 22 Dec", "Yesterday · Mon 21 Dec",
/// "Sun 20 Dec".
String weighInHeading(Day d, Day today) => switch (today.difference(d)) {
  0 => 'Today · ${shortDay(d)}',
  1 => 'Yesterday · ${shortDay(d)}',
  _ => shortDay(d),
};

/// What the sheet asks for.
sealed class _Answer {}

class _Save extends _Answer {
  _Save(this.grams);
  final int grams;
}

class _Delete extends _Answer {}

/// Types [day]'s weight (D-102): saves it, or deletes the one it has, with
/// Undo.
Future<void> editWeight(BuildContext context, WidgetRef ref, Day day) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(weightRepositoryProvider);
  final settings = ref.read(settingsRepositoryProvider);
  final existing = await repo.on(day);
  final unit = await settings.unit();
  if (!context.mounted) return;
  final answer = await showAppSheet<_Answer>(
    context,
    scrollControlled: true,
    builder: (_) => WeightSheet(day: day, grams: existing?.grams, unit: unit),
  );
  if (answer == null) return;
  final today = Day.of(ref.read(clockProvider)());
  final when = weighInDay(day, today);
  final WeightChange change;
  final String text;
  switch (answer) {
    case _Save(:final grams):
      change = await repo.set(day, grams);
      text = 'Saved ${weightText(grams, await settings.unit())} for $when';
    case _Delete():
      change = await repo.delete(day);
      text = 'Deleted the weight for $when';
  }
  showSnackOn(
    messenger,
    text,
    actionLabel: 'Undo',
    onAction: () => repo.undo(change),
  );
}

/// The weight of [day]: a box for the number, lb or kg, Save, and Delete
/// when it has one. Pops a [_Save] or a [_Delete].
@visibleForTesting
class WeightSheet extends ConsumerStatefulWidget {
  const WeightSheet({
    super.key,
    required this.day,
    required this.grams,
    required this.unit,
  });

  final Day day;
  final int? grams;
  final WeightUnit unit;

  @override
  ConsumerState<WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends ConsumerState<WeightSheet> {
  // The sheet's own (L-023).
  // The number already there is selected, so typing replaces it.
  late final _text = () {
    final text = widget.grams == null
        ? ''
        : weightNumber(widget.grams!, widget.unit);
    return TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
    );
  }();
  late WeightUnit _unit = widget.unit;
  bool _unreadable = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final grams = parseWeight(_text.text, _unit);
    if (grams == null) {
      setState(() => _unreadable = true);
      return;
    }
    Navigator.pop(context, _Save(grams));
  }

  void _setUnit(WeightUnit u) {
    if (u == _unit) return;
    // The number in the box changes with it, so it still means the same.
    final grams = parseWeight(_text.text, _unit);
    setState(() {
      _unit = u;
      if (grams != null) _text.text = weightNumber(grams, u);
    });
    ref.read(settingsRepositoryProvider).setWeightUnit(u);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = Day.of(ref.watch(clockProvider)());
    return Padding(
      // Above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Weight · ${_capital(weighInDay(widget.day, today))}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    style: theme.textTheme.headlineSmall,
                    decoration: InputDecoration(
                      hintText: _unit == WeightUnit.lb ? '172.4' : '78.2',
                      suffixText: _unit.label,
                      errorText: _unreadable ? 'Type a number' : null,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      if (_unreadable) setState(() => _unreadable = false);
                    },
                    onSubmitted: (_) => _save(),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SegmentedButton<WeightUnit>(
                    segments: [
                      for (final u in WeightUnit.values)
                        ButtonSegment(value: u, label: Text(u.label)),
                    ],
                    selected: {_unit},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => _setUnit(s.single),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.grams != null)
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                    onPressed: () => Navigator.pop(context, _Delete()),
                  ),
                const Spacer(),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// [weighInsProvider]'s weigh-in on [day], if any.
final weighInOnProvider = Provider.autoDispose.family<WeighIn?, Day>((
  ref,
  day,
) {
  for (final w in ref.watch(weighInsProvider).value ?? const <WeighIn>[]) {
    if (w.day == day) return w;
  }
  return null;
});

String _capital(String s) => s[0].toUpperCase() + s.substring(1);
