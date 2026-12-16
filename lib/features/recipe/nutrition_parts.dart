import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/estimate.dart';
import '../common/sheets.dart';
import 'recipe_parts.dart';

/// Money in the phone's currency format ("\$2.50").
String formatCents(int cents) =>
    NumberFormat.simpleCurrency().format(cents / 100);

/// An estimated amount of money, rounded to 10¢ (D-082): "≈ \$2.10",
/// "<\$0.10" for a little.
String approxMoney(double cents) {
  final c = roundCents(cents);
  if (c == 0 && cents > 0) return '<${formatCents(10)}';
  return '≈ ${formatCents(c)}';
}

/// The estimate's numbers under a recipe's times (1h, D-080): calories,
/// protein, fat and carbs per serving, and the ingredients it couldn't
/// count. A tap shows each ingredient's share.
class NutritionFacts extends StatelessWidget {
  const NutritionFacts({super.key, required this.estimate, this.ownCents});

  final RecipeEstimate estimate;

  /// The cost a serving the owner typed in, which wins over the estimate.
  final int? ownCents;

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    if (e.lines.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final caption = [
      e.isEmpty
          ? 'No estimate: no ingredient could be counted'
          : 'Estimated per serving',
      if (!e.isEmpty && e.notCounted.isNotEmpty)
        'Not counted: ${e.notCounted.join(', ')}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => showNutritionSheet(context, e, ownCents: ownCents),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!e.isEmpty) ...[
                      FactsRow(
                        facts: [
                          ('Calories', kcalNumber(e.kcal)),
                          ('Protein', gramsText(e.protein)),
                          ('Fat', gramsText(e.fat)),
                          ('Carbs', gramsText(e.carbs)),
                        ],
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Each ingredient's share of a serving, and what wasn't counted.
Future<void> showNutritionSheet(
  BuildContext context,
  RecipeEstimate estimate, {
  int? ownCents,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _NutritionSheet(estimate: estimate, ownCents: ownCents),
);

class _NutritionSheet extends StatelessWidget {
  const _NutritionSheet({required this.estimate, this.ownCents});

  final RecipeEstimate estimate;
  final int? ownCents;

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final counted = [
      for (final l in e.lines)
        if (l.measured != null) l,
    ];
    final missed = [
      for (final l in e.lines)
        if (l.measured == null) l,
    ];
    final cost = switch (ownCents) {
      final c? when e.cents > 0 =>
        '${formatCents(c)} a serving (yours); estimated ${approxMoney(e.cents)}',
      final c? => '${formatCents(c)} a serving (yours)',
      null when e.cents > 0 => '${approxMoney(e.cents)} a serving',
      null => null,
    };
    return SheetScaffold(
      title: 'Per serving, estimated',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!e.isEmpty)
            Text(
              '${kcalText(e.kcal)} · ${gramsText(e.protein)} protein · '
              '${gramsText(e.fat)} fat · ${gramsText(e.carbs)} carbs',
              style: theme.textTheme.titleSmall,
            ),
          if (cost != null) ...[
            const SizedBox(height: 2),
            Text(cost, style: theme.textTheme.titleSmall),
          ],
          const SizedBox(height: 4),
          Text(
            e.servings == 1
                ? 'The whole recipe, 1 serving.'
                : 'One of ${e.servings} servings. Each ingredient\'s share:',
            style: muted,
          ),
          for (final l in counted) _LineRow(line: l, servings: e.servings),
          if (missed.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Not counted', style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(
              "The app doesn't know these foods, or couldn't tell how much. "
              'Changing the line\'s name or amount in Edit can fix it.',
              style: muted,
            ),
            for (final l in missed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(l.line.rawText),
              ),
          ],
          const SizedBox(height: 16),
          Text(
            'Lines with no amount ("salt to taste") and optional ones count '
            'as nothing. Nutrition: USDA FoodData Central. Prices: US '
            'averages (BLS, USDA) or the app\'s guesses, not your store\'s.',
            style: muted,
          ),
        ],
      ),
    );
  }
}

/// "2 lb ground turkey · ground turkey, 907 g in all" with its share of a
/// serving on the right.
class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.servings});

  final LineEstimate line;
  final int servings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final m = line.measured!;
    final eaten = m.eaten < 1 ? ', most left in the pan' : '';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.line.rawText),
                Text(
                  '${m.food.id}, ${gramsText(m.grams)} in all$eaten',
                  style: muted,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(kcalText(m.kcal / servings)),
              if (m.cents > 0)
                Text(approxMoney(m.cents / servings), style: muted),
            ],
          ),
        ],
      ),
    );
  }
}
