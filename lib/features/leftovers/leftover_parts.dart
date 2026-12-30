import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/scaler.dart';
import 'leftover_providers.dart';

/// "Servings left  (−) 1½ (+)", in whole steps, never below [min].
class ServingsCounter extends StatelessWidget {
  const ServingsCounter({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
        IconButton(
          tooltip: 'Fewer servings left',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > min ? () => onChanged(max(min, value - 1)) : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28),
          child: Text(
            value == 0 ? '0' : formatQuantity(value),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'More servings left',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value < 99 ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

/// On a made meal's sheet: how many servings are left over (D-350). What
/// it says is on Shopping → Leftovers at once. Nothing for a meal that
/// leaves none of yours.
class LeftoverCounter extends ConsumerWidget {
  const LeftoverCounter({super.key, required this.mealId});

  final String mealId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = ref.watch(leftOfMealProvider(mealId)).value;
    if (left == null) return const SizedBox.shrink();
    return ServingsCounter(
      label: 'Servings left over',
      value: left,
      onChanged: (n) =>
          ref.read(leftoverRepositoryProvider).setLeftOf(mealId, n),
    );
  }
}
