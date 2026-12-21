import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/recipe_photo.dart';
import '../common/screen_awake.dart';
import '../common/snack.dart';
import '../plan/add_meal.dart';
import '../timers/timer_providers.dart';
import '../timers/timer_widgets.dart';
import 'nutrition_parts.dart';
import 'recipe_parts.dart';

/// One recipe: photo, times, variants, ingredients scaled to the chosen
/// servings, steps, and everything else about it. It's also the page to
/// cook from (the owner prefers it to cook mode, D-024), so the screen stays
/// on while it's open.
class RecipeScreen extends ConsumerStatefulWidget {
  const RecipeScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends ConsumerState<RecipeScreen> {
  static const _photoHeight = 280.0;

  final _scroll = ScrollController();

  /// Servings chosen with the stepper; null = the recipe's own.
  int? _servings;
  String? _variantId;

  /// The app bar shows the title once the big title has scrolled away.
  bool _collapsed = false;
  double _collapseAt = 48;

  @override
  void initState() {
    super.initState();
    ScreenAwake.acquire();
    _scroll.addListener(() {
      final collapsed = _scroll.offset > _collapseAt;
      if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    });
  }

  @override
  void dispose() {
    ScreenAwake.release();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(recipeProvider(widget.id));
    return switch (async) {
      AsyncData(value: final d?) => _page(d),
      AsyncData() => _message('This recipe was deleted.'),
      AsyncError() => _message("Couldn't open this recipe."),
      _ => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }

  Widget _message(String text) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Text(text)),
  );

  Widget _page(RecipeDetail d) {
    final r = d.recipe;
    final theme = Theme.of(context);
    final hasPhoto = r.coverPhoto != null;
    final topInset = MediaQuery.paddingOf(context).top;
    _collapseAt = hasPhoto ? _photoHeight - kToolbarHeight - topInset + 40 : 40;
    final overPhoto = hasPhoto && !_collapsed;

    final variant =
        d.variants.where((v) => v.id == _variantId).firstOrNull ??
        d.variants.firstOrNull;
    // A variant's own times win; what it leaves blank comes from the recipe.
    final prep = variant?.prepMinutes ?? r.prepMinutes;
    final cook = variant?.cookMinutes ?? r.cookMinutes;
    final total = wayTotalMinutes(
      total: r.totalMinutes,
      prep: r.prepMinutes,
      cook: r.cookMinutes,
      variantTotal: variant?.totalMinutes,
      variantPrep: variant?.prepMinutes,
      variantCook: variant?.cookMinutes,
    );
    final servings = _servings ?? r.servings;
    final factor = scaleFactor(r.servings, servings);
    final steps = d.stepsFor(variant?.id);
    final repo = ref.read(recipeRepositoryProvider);
    final anyTimers = ref.watch(timersProvider.select((t) => t.isNotEmpty));
    final estimate = ref.watch(recipeEstimateProvider(widget.id));
    // A meal part (D-106) has no steps, so no timers, cook mode or plan:
    // it goes on the calendar from the calendar's "+".
    final part = r.kind == RecipeKind.part;

    return Scaffold(
      // Only while there are timers: any bottom bar takes the phone's
      // navigation-bar inset away from the page (the last SizedBox).
      bottomNavigationBar: anyTimers ? const TimerBar(bottomSafe: true) : null,
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: hasPhoto ? _photoHeight : null,
            foregroundColor: overPhoto ? Colors.white : null,
            systemOverlayStyle: overPhoto ? SystemUiOverlayStyle.light : null,
            title: _collapsed ? Text(r.title) : null,
            flexibleSpace: hasPhoto
                ? FlexibleSpaceBar(
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        RecipePhoto(path: r.coverPhoto, title: r.title),
                        // Keeps the white back and menu icons readable.
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment(0, -0.2),
                              colors: [Color(0x88000000), Color(0x00000000)],
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : null,
            actions: [
              IconButton(
                tooltip: r.isFavorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                icon: Icon(
                  r.isFavorite ? Icons.favorite : Icons.favorite_border,
                ),
                onPressed: () => repo.setFavorite(r.id, !r.isFavorite),
              ),
              _RecipeMenu(
                onEdit: () => context.push(Paths.editRecipe(r.id)),
                onCook: part ? null : () => _cook(d, variant?.id, servings),
                onDelete: () => _delete(r.id, part: part),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverList.list(
              children: [
                Text(r.title, style: theme.textTheme.headlineSmall),
                if (r.description case final desc?) ...[
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                RatingStars(
                  rating: r.rating,
                  onChanged: (v) => repo.setRating(r.id, v),
                ),
                if (d.tags.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in d.tags)
                        Chip(
                          label: Text(t.name),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                FactsRow(
                  facts: [
                    if (prep != null) ('Prep', formatMinutes(prep)),
                    if (cook != null) ('Cook', formatMinutes(cook)),
                    if (total != null) ('Total', formatMinutes(total)),
                    if (r.effort case final e?) ('Effort', e.label),
                    if (r.costPerServingCents case final c?)
                      ('Per serving', formatCents(c))
                    else if (estimate != null && estimate.cents > 0)
                      ('Per serving', approxMoney(estimate.cents)),
                  ],
                ),
                if (estimate != null)
                  NutritionFacts(
                    estimate: estimate,
                    own: d.ownNutrition,
                    source: r.nutritionSource,
                    ownCents: r.costPerServingCents,
                  ),
                if (r.leadTimeMinutes != null || r.advancePrepNotes != null)
                  AdvancePrepCard(
                    leadTimeMinutes: r.leadTimeMinutes,
                    notes: r.advancePrepNotes,
                  ),
                if (d.variants.length > 1) ...[
                  const SizedBox(height: 16),
                  Text('Cooking method', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final v in d.variants)
                        ChoiceChip(
                          label: Text(v.name),
                          selected: v.id == variant?.id,
                          onSelected: (_) => setState(() => _variantId = v.id),
                        ),
                    ],
                  ),
                ],
                // No big Cook button: the owner cooks from this page, and
                // cook mode is in the ⋮ menu (D-024).
                const SizedBox(height: 16),
                if (!part)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.event_outlined),
                          label: const Text('Add to plan'),
                          onPressed: () => addMealInteractive(
                            context,
                            repo: ref.read(planRepositoryProvider),
                            today: Day.of(ref.read(clockProvider)()),
                            slot: MealSlot.usual({
                              for (final t in d.tags)
                                if (t.kind == TagKind.mealType)
                                  ?MealSlot.fromTagName(t.name),
                            }),
                            recipeId: r.id,
                            recipeTitle: r.title,
                            variantId: d.variants.length > 1
                                ? variant?.id
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.timer_outlined),
                          label: const Text('Timer'),
                          onPressed: () => _timer(r.id, r.title, steps),
                        ),
                      ),
                    ],
                  ),
                if (!part) const Divider(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Ingredients',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    ServingsStepper(
                      servings: servings,
                      onChanged: (n) => setState(() => _servings = n),
                    ),
                  ],
                ),
                if (servings != r.servings)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() => _servings = null),
                      child: Text(
                        'Back to ${r.servings} '
                        '(the ${part ? 'meal part' : 'recipe'})',
                      ),
                    ),
                  ),
                if (d.ingredients.isEmpty)
                  const MutedText('No ingredients yet.')
                else
                  IngredientList(ingredients: d.ingredients, factor: factor),
                if (!part) ...[
                  const Divider(height: 32),
                  Text('Steps', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (steps.isEmpty)
                    const MutedText('No steps yet.')
                  else
                    StepList(steps: steps, title: r.title, recipeId: r.id),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
          SliverList.list(
            children: [
              ..._moreSections(d),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: CommentsSection(
                  comments: d.comments,
                  onAdd: (text) => repo.addComment(r.id, text),
                  onDelete: (c) async {
                    final messenger = ScaffoldMessenger.of(context);
                    await repo.deleteComment(c.id);
                    showSnackOn(
                      messenger,
                      'Comment deleted',
                      actionLabel: 'Undo',
                      onAction: () => repo.restoreComment(c.id),
                    );
                  },
                ),
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
            ],
          ),
        ],
      ),
    );
  }

  /// Storage, tools, notes and source, each folded away.
  List<Widget> _moreSections(RecipeDetail d) {
    final r = d.recipe;
    return [
      if (r.fridgeDays != null ||
          r.freezerDays != null ||
          r.freezeInstructions != null ||
          r.reheatInstructions != null)
        InfoSection(
          icon: Icons.ac_unit,
          title: 'Storage and freezing',
          lines: [
            if (r.fridgeDays case final n?) 'Fridge: ${formatDays(n)}',
            if (r.freezerDays case final n?) 'Freezer: ${formatDays(n)}',
            if (r.freezeInstructions case final s?) 'Freezing: $s',
            if (r.reheatInstructions case final s?) 'Reheating: $s',
          ],
        ),
      if (d.tools.isNotEmpty)
        InfoSection(
          icon: Icons.blender_outlined,
          title: 'Tools',
          lines: [d.tools.map((t) => t.name).join(', ')],
        ),
      if (r.notes case final notes?)
        InfoSection(icon: Icons.notes, title: 'Notes', lines: [notes]),
      if (r.sourceUrl case final url?)
        InfoSection(
          icon: Icons.link,
          title: 'Source',
          lines: [url],
          onTapLine: () async {
            final messenger = ScaffoldMessenger.of(context);
            await Clipboard.setData(ClipboardData(text: url));
            showSnackOn(messenger, 'Link copied');
          },
        ),
    ];
  }

  void _cook(RecipeDetail d, String? variantId, int servings) => context.push(
    Paths.cook(
      d.recipe.id,
      variantId: variantId,
      servings: servings == d.recipe.servings ? null : servings,
    ),
  );

  /// The Timer button: this recipe's step times, or a quick length.
  Future<void> _timer(String id, String title, List<RecipeStep> steps) async {
    final choice = await pickTimer(
      context,
      recipeTitle: title,
      steps: stepTimeChoices([
        for (final s in steps)
          (id: s.id, text: s.body, timerSeconds: s.timerSeconds),
      ]),
    );
    if (choice == null || !mounted) return;
    await startTimerInteractive(
      context,
      label: choice.label,
      seconds: choice.seconds,
      detail: choice.detail,
      recipeId: id,
      stepId: choice.stepId,
    );
  }

  /// Deletes at once and offers Undo: no "are you sure?" (CLAUDE.md:
  /// removing things must take no effort).
  Future<void> _delete(String id, {required bool part}) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(recipeRepositoryProvider);
    context.pop();
    await repo.delete(id);
    showSnackOn(
      messenger,
      part ? 'Meal part deleted' : 'Recipe deleted',
      actionLabel: 'Undo',
      onAction: () => repo.restore(id),
    );
  }
}

enum _MenuAction { edit, cook, delete }

class _RecipeMenu extends StatelessWidget {
  const _RecipeMenu({
    required this.onEdit,
    required this.onCook,
    required this.onDelete,
  });

  final VoidCallback onEdit;

  /// Null for a meal part: no cook mode.
  final VoidCallback? onCook;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_MenuAction>(
      onSelected: (a) => switch (a) {
        _MenuAction.edit => onEdit(),
        _MenuAction.cook => onCook?.call(),
        _MenuAction.delete => onDelete(),
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: _MenuAction.edit,
          child: ListTile(leading: Icon(Icons.edit), title: Text('Edit')),
        ),
        if (onCook != null)
          const PopupMenuItem(
            value: _MenuAction.cook,
            child: ListTile(
              leading: Icon(Icons.play_arrow),
              title: Text('Cook mode'),
            ),
          ),
        const PopupMenuItem(
          value: _MenuAction.delete,
          child: ListTile(
            leading: Icon(Icons.delete_outline),
            title: Text('Delete'),
          ),
        ),
      ],
    );
  }
}

/// "3 days", "about 3 months".
String formatDays(int days) {
  if (days >= 60 && days % 30 == 0) return '${days ~/ 30} months';
  if (days >= 60) return 'about ${(days / 30).round()} months';
  return days == 1 ? '1 day' : '$days days';
}
