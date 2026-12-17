import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/scaler.dart';
import '../common/recipe_photo.dart';
import '../common/screen_awake.dart';
import '../timers/timer_widgets.dart';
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
    ScreenAwake.acquire();
  }

  @override
  void dispose() {
    ScreenAwake.release();
    _pages.dispose();
    super.dispose();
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
                        recipeId: d.recipe.id,
                      ),
              ),
            ),
          ),
        ],
      ),
      // The timer bar and the buttons are the Scaffold's bottom bar, so a
      // snack ("Started Chili · step 2", Undo) floats above them instead of
      // over Next (L-073).
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TimerBar(),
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
    required this.recipeId,
  });

  final int number;
  final int of;
  final RecipeStep step;
  final String title;
  final String recipeId;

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
        if (StepTimerChips.timesOf(
          step.body,
          step.timerSeconds,
        ).isNotEmpty) ...[
          const SizedBox(height: 16),
          StepTimerChips(
            recipeId: recipeId,
            recipeTitle: title,
            stepId: step.id,
            number: number,
            text: step.body,
            timerSeconds: step.timerSeconds,
          ),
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
