import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/planner.dart';
import '../common/settings_parts.dart';
import '../common/snack.dart';
import 'formula_format.dart';

const _info =
    'A meal formula is a meal with parts to fill in, like any sandwich and '
    '3 sides. Plan meals picks the dishes, different ones each time, and '
    'never the same one twice in a meal.\n'
    'Plans mix formulas in with your recipes. To use only formulas for a '
    'meal, tap Plan meals → Adjust, tap the meal, and pick Meal formulas '
    'under Main dish.';

/// More → Meal formulas (D-105, D-415): the formulas, tap to change, swipe
/// to delete with Undo, + for a new one.
class FormulasScreen extends ConsumerWidget {
  const FormulasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formulas = ref.watch(formulasProvider).value;
    final choices =
        ref.watch(formulaChoicesProvider).value ?? const FormulaChoices();
    void add() => context.push(Paths.newFormula());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meal formulas'),
        actions: const [InfoButton(title: 'Meal formulas', info: _info)],
      ),
      floatingActionButton: formulas == null || formulas.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'New meal formula',
              onPressed: add,
              child: const Icon(Icons.add),
            ),
      body: formulas == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (formulas.isEmpty)
                  EmptyPage(
                    icon: Icons.dashboard_customize_outlined,
                    title: 'No meal formulas yet',
                    text:
                        'Set up a meal once, like a sandwich and 3 sides. '
                        'Plans pick the dishes.',
                    actions: [
                      FilledButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('New meal formula'),
                        onPressed: add,
                      ),
                    ],
                  ),
                for (final f in formulas)
                  _FormulaTile(formula: f, choices: choices),
              ],
            ),
    );
  }
}

class _FormulaTile extends ConsumerWidget {
  const _FormulaTile({required this.formula, required this.choices});

  final MealFormula formula;
  final FormulaChoices choices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final short = formula.parts.where(choices.tooFew).firstOrNull;
    return Dismissible(
      key: ValueKey(formula.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: colors.errorContainer,
        child: Icon(Icons.delete_outline, color: colors.onErrorContainer),
      ),
      onDismissed: (_) => deleteFormula(context, ref, formula),
      child: ListTile(
        title: Text(formula.name),
        subtitle: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: formulaText(formula, choices)),
              TextSpan(text: '\n${formulaMeals(formula)}'),
              if (short != null)
                TextSpan(
                  text: '\n${tooFewText(short, choices)}',
                  style: TextStyle(color: colors.error),
                ),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(Paths.formula(formula.id)),
      ),
    );
  }
}

/// Deletes [f], with Undo.
Future<void> deleteFormula(
  BuildContext context,
  WidgetRef ref,
  MealFormula f,
) async {
  final repo = ref.read(formulaRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  await repo.delete(f.id);
  showSnackOn(
    messenger,
    'Deleted ${f.name}',
    actionLabel: 'Undo',
    onAction: () => repo.restore(f.id),
  );
}
