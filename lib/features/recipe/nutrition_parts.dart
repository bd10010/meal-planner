import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/estimate.dart';
import '../../domain/nutrition/serving_nutrition.dart';
import '../../domain/nutrition/shown_nutrition.dart';
import '../../domain/recipes/recipe_enums.dart';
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

/// "Fat and carbs".
String _capitalized(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Calories as shown: a recipe's own number whole, as given ("146"); the
/// estimate rounded to 10 (D-082).
String _kcalShown(ShownNutrition n) =>
    n.own.kcal?.round().toString() ?? kcalNumber(n.kcal!);

/// Calories, protein, fat and carbs per serving under a recipe's times
/// (1h, D-080, D-085): the recipe's own numbers (from its site or typed
/// in), else the estimate, with what it couldn't count. A tap shows each
/// ingredient's share.
class NutritionFacts extends StatelessWidget {
  const NutritionFacts({
    super.key,
    required this.estimate,
    this.own = const ServingNutrition(),
    this.source,
    this.ownCents,
  });

  final RecipeEstimate estimate;

  /// The recipe's own numbers, which win over the estimate's.
  final ServingNutrition own;
  final NutritionSource? source;

  /// The cost a serving the owner typed in, which wins over the estimate.
  final int? ownCents;

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    final n = ShownNutrition(own: own, source: source, estimate: e);
    if (n.source == null && e.lines.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final caption = switch (n.source) {
      null => [
        e.isEmpty
            ? 'No estimate: no ingredient could be counted'
            : 'Estimated per serving',
        if (!e.isEmpty && e.notCounted.isNotEmpty)
          'Not counted: ${e.notCounted.join(', ')}',
      ],
      final s => [
        s == NutritionSource.site
            ? 'From the site, per serving'
            : 'Your numbers, per serving',
        if (n.estimatedNames.isNotEmpty)
          '${_capitalized(andList(n.estimatedNames))} estimated',
      ],
    }.join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => showNutritionSheet(
          context,
          e,
          own: own,
          source: source,
          ownCents: ownCents,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!n.isEmpty) ...[
                      FactsRow(
                        facts: [
                          if (n.kcal != null) ('Calories', _kcalShown(n)),
                          if (n.protein case final g?)
                            ('Protein', gramsText(g)),
                          if (n.fat case final g?) ('Fat', gramsText(g)),
                          if (n.carbs case final g?) ('Carbs', gramsText(g)),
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

/// The numbers per serving and where they came from; each ingredient's
/// share of the estimate, and what it didn't count.
Future<void> showNutritionSheet(
  BuildContext context,
  RecipeEstimate estimate, {
  ServingNutrition own = const ServingNutrition(),
  NutritionSource? source,
  int? ownCents,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _NutritionSheet(
    nutrition: ShownNutrition(own: own, source: source, estimate: estimate),
    ownCents: ownCents,
  ),
);

/// "146 kcal · 2 g protein · 8 g fat · 19 g carbs", leaving out the
/// unknown ones.
String _totals(ShownNutrition n) => [
  if (n.kcal != null) '${_kcalShown(n)} kcal',
  if (n.protein case final g?) '${gramsText(g)} protein',
  if (n.fat case final g?) '${gramsText(g)} fat',
  if (n.carbs case final g?) '${gramsText(g)} carbs',
].join(' · ');

class _NutritionSheet extends StatelessWidget {
  const _NutritionSheet({required this.nutrition, this.ownCents});

  final ShownNutrition nutrition;
  final int? ownCents;

  @override
  Widget build(BuildContext context) {
    final n = nutrition;
    final e = n.estimate;
    // With numbers of its own, the estimate follows for comparison.
    final hasOwn = n.source != null;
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
    final estimated = n.estimatedNames;
    return SheetScaffold(
      title: hasOwn ? 'Per serving' : 'Per serving, estimated',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!n.isEmpty) Text(_totals(n), style: theme.textTheme.titleSmall),
          if (cost != null) ...[
            const SizedBox(height: 2),
            Text(cost, style: theme.textTheme.titleSmall),
          ],
          if (hasOwn) ...[
            const SizedBox(height: 4),
            Text(
              [
                n.source == NutritionSource.site
                    ? "From the recipe's site."
                    : 'Typed in by you.',
                if (estimated.isNotEmpty)
                  "${_capitalized(andList(estimated))}: the app's estimate.",
                'Edit the recipe to change them.',
              ].join(' '),
              style: muted,
            ),
            if (e.lines.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text("The app's estimate", style: theme.textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(
                e.isEmpty
                    ? 'None: no ingredient could be counted.'
                    : '${kcalText(e.kcal)} · ${gramsText(e.protein)} protein '
                          '· ${gramsText(e.fat)} fat · ${gramsText(e.carbs)} '
                          'carbs',
              ),
            ],
          ],
          if (counted.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              e.servings == 1
                  ? 'The whole recipe, 1 serving.'
                  : 'One of ${e.servings} servings. Each ingredient\'s share:',
              style: muted,
            ),
          ],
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
          if (e.lines.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Lines with no amount ("salt to taste") and optional ones count '
              'as nothing. Nutrition: USDA FoodData Central. Prices: US '
              'averages (BLS, USDA) or the app\'s guesses, not your store\'s.',
              style: muted,
            ),
          ],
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
