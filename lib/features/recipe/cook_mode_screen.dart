import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/scaler.dart';
import '../common/recipe_photo.dart';
import 'recipe_parts.dart';

/// Cooking from the recipe: the ingredients first, then one step per page
/// in large text. The screen stays on while it's open.
class CookModeScreen extends ConsumerStatefulWidget {
  const CookModeScreen({
    super.key,
    required this.id,
    this.variantId,
    this.servings,
  });

  final String id;
  final String? variantId;

  /// As chosen on the recipe page; null = the recipe's own.
  final int? servings;

  @override
  ConsumerState<CookModeScreen> createState() => _CookModeScreenState();
}

class _CookModeScreenState extends ConsumerState<CookModeScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _keepScreenOn(true);
  }

  @override
  void dispose() {
    _keepScreenOn(false);
    _pages.dispose();
    super.dispose();
  }

  /// Best effort: if it fails (or in widget tests, which have no plugins),
  /// cooking still works, the screen just dims as usual.
  static Future<void> _keepScreenOn(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {}
  }

  void _goTo(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(recipeProvider(widget.id)).value;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(leading: const CloseButton()),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final theme = Theme.of(context);
    final steps = d.stepsFor(widget.variantId);
    final servings = widget.servings ?? d.recipe.servings;
    final pageCount = steps.length + 1;
    final last = _page == pageCount - 1;

    return Scaffold(
      appBar: AppBar(leading: const CloseButton(), title: Text(d.recipe.title)),
      body: Column(
        children: [
          LinearProgressIndicator(value: (_page + 1) / pageCount),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: pageCount,
              onPageChanged: (p) => setState(() => _page = p),
              itemBuilder: (context, i) => SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: i == 0
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Ingredients for $servings',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          IngredientList(
                            ingredients: d.ingredients,
                            factor: scaleFactor(d.recipe.servings, servings),
                            large: true,
                          ),
                        ],
                      )
                    : _StepPage(
                        number: i,
                        of: steps.length,
                        step: steps[i - 1],
                        title: d.recipe.title,
                      ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: _page == 0 ? null : () => _goTo(_page - 1),
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Back'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: last
                        ? () => Navigator.pop(context)
                        : () => _goTo(_page + 1),
                    icon: Icon(last ? Icons.check : Icons.chevron_right),
                    label: Text(
                      last
                          ? 'Done'
                          : _page == 0
                          ? 'Start'
                          : 'Next',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepPage extends StatelessWidget {
  const _StepPage({
    required this.number,
    required this.of,
    required this.step,
    required this.title,
  });

  final int number;
  final int of;
  final RecipeStep step;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step $number of $of',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          step.body,
          style: theme.textTheme.headlineSmall?.copyWith(height: 1.4),
        ),
        if (step.timerSeconds case final secs?) ...[
          const SizedBox(height: 16),
          TimerLabel(seconds: secs),
        ],
        if (step.photo case final photo?) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: RecipePhoto(path: photo, title: title),
            ),
          ),
        ],
      ],
    );
  }
}
