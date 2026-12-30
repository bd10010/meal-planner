import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/share_receiver.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/recipes/recipe_names.dart';
import '../common/recipe_photo.dart';
import '../common/screen_awake.dart';
import '../common/snack.dart';
import '../ingredients/own_food_sheet.dart';
import '../library/share_made_sheet.dart';
import '../library/social_parts.dart';
import '../library/social_providers.dart';
import '../library/who_can_see.dart';
import '../plan/add_meal.dart';
import '../plan/shared/shared_format.dart' show firstName;
import '../plan/shared/shared_providers.dart';
import '../shopping/chosen_recipes.dart';
import '../timers/timer_providers.dart';
import '../timers/timer_widgets.dart';
import 'nutrition_parts.dart';
import 'recipe_parts.dart';
import 'sides_parts.dart';
import 'versions_parts.dart';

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

  /// The recipe shown: [RecipeScreen.id], or another version of it picked
  /// in the Versions row (D-230), switched in place so back still goes
  /// where the page came from.
  late String _id = widget.id;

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
    // A version added from this page's "Add a version" (D-230).
    ref.listen(addedVersionProvider, (_, added) {
      if (added != null && added.from == _id) _showVersion(added.id);
    });
    final async = ref.watch(recipeProvider(_id));
    return switch (async) {
      // A single item's one-line recipe (D-108): its own short page.
      AsyncData(value: final d?) when d.recipe.ownFoodId != null => ItemPage(
        detail: d,
      ),
      AsyncData(value: final d?) => _page(d),
      AsyncData() => _message('This recipe was deleted.'),
      AsyncError() => _message("Couldn't open this recipe."),
      _ => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }

  /// "Save to my recipes" (5c-1): a copy as your own, with Open.
  Future<void> _saveAsMine(String id) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      final mine = await ref.read(recipeFilesProvider).saveAsMine(id);
      if (mine == null) return;
      showSnackOn(
        messenger,
        'Saved to your recipes',
        actionLabel: 'Open',
        onAction: () => router.push(Paths.recipe(mine)),
      );
    } on DuplicateRecipeName catch (e) {
      showSnackOn(messenger, '$e. Rename yours first.');
    }
  }

  /// Shows the version [id] in place of this one, from its top.
  void _showVersion(String id) {
    if (id == _id) return;
    setState(() {
      _id = id;
      _servings = null;
      _variantId = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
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
    final estimate = ref.watch(recipeEstimateProvider(_id));
    // Someone else's, from a shared plan (5c-1, D-281): read only, with
    // "Save to my recipes".
    final meId = ref.watch(meIdProvider);
    final theirs = meId != null && r.ownerId != meId;
    final ownerName = theirs
        ? firstName(ref.watch(profileNamesProvider).value?[r.ownerId] ?? '')
        : null;
    // One of yours has its name: saving would be refused (D-027).
    final saved =
        theirs &&
        (ref
                .watch(myRecipeNamesProvider)
                .value
                ?.contains(recipeNameKey(r.title)) ??
            false);
    final hasVersions =
        (ref.watch(recipeVersionsProvider(_id)).value ?? const []).isNotEmpty;

    return Scaffold(
      // A timer from anywhere on the page, also deep in the steps (D-385).
      // Not while typing a note: it would lie over the send button.
      floatingActionButton: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : FloatingActionButton(
              // No flight to or from another page's button.
              heroTag: null,
              tooltip: 'New timer',
              onPressed: () => _timer(r.id, r.title, steps),
              child: const Icon(Icons.more_time),
            ),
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
              if (theirs)
                LikeButton(
                  place: (id: r.id, isPost: false),
                  color: overPhoto ? Colors.white : null,
                )
              else ...[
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
                  hasVersions: hasVersions,
                  visibility: r.visibility,
                  onWhoCanSee: () => showWhoCanSee(context, ref, [r.id]),
                  onEdit: () => context.push(Paths.editRecipe(r.id)),
                  onCook: () => _cook(d, variant?.id, servings),
                  onSend: () => _send(r.id, r.title),
                  onShareMade: ref.watch(socialRepositoryProvider) == null
                      ? null
                      : () => showShareMade(context, recipeId: r.id),
                  onAsk: ref.watch(boardRepositoryProvider) == null
                      ? null
                      : () => context.push(Paths.newBoardPost(recipe: r.id)),
                  onAddVersion: () => showAddVersionSheet(context, ref, r.id),
                  onVersionOf: () => makeVersionOf(context, ref, r.id),
                  onOwnRecipe: () => leaveVersions(context, ref, r.id),
                  onDelete: () => _delete(r.id),
                ),
              ],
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
                if (ownerName != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.group_outlined,
                        size: 18,
                        color: theme.colorScheme.tertiary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        // To their page (5d), when there's one to see.
                        child: InkWell(
                          onTap:
                              ref.watch(socialRepositoryProvider) == null ||
                                  r.ownerId == SyncService.unknownProfileId
                              ? null
                              : () => context.push(Paths.person(r.ownerId)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              "$ownerName's recipe",
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.tertiary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (saved)
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.bookmark),
                          label: const Text('In your recipes'),
                          onPressed: null,
                        )
                      else
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('Save to my recipes'),
                          onPressed: () => _saveAsMine(r.id),
                        ),
                    ],
                  ),
                ] else ...[
                  // Chili A, B, C (D-230).
                  VersionsRow(recipeId: r.id, onSelected: _showVersion),
                  const SizedBox(height: 4),
                  RatingStars(
                    rating: r.rating,
                    onChanged: (v) => repo.setRating(r.id, v),
                  ),
                ],
                RecipeSocialRow(recipeId: r.id),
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
                Row(
                  children: [
                    if (!theirs) ...[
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
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.timer_outlined),
                        label: const Text('Timer'),
                        onPressed: () => _timer(r.id, r.title, steps),
                      ),
                    ),
                  ],
                ),
                if (!theirs && showsGoesWith(d)) GoesWithSection(detail: d),
                const Divider(height: 32),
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
                      child: Text('Reset to ${r.servings}'),
                    ),
                  ),
                if (d.ingredients.isEmpty)
                  const MutedText('No ingredients yet.')
                else ...[
                  IngredientList(ingredients: d.ingredients, factor: factor),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.shopping_cart_outlined),
                    label: const Text('Shopping list'),
                    onPressed: () =>
                        showRecipeShoppingSheet(context, d, servings),
                  ),
                ],
                const Divider(height: 32),
                Text('Steps', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (steps.isEmpty)
                  const MutedText('No steps yet.')
                else
                  StepList(steps: steps, title: r.title, recipeId: r.id),
                const SizedBox(height: 8),
              ],
            ),
          ),
          SliverList.list(
            children: [
              ..._moreSections(d),
              SocialCommentsSection(place: (id: r.id, isPost: false)),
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
                      'Note deleted',
                      actionLabel: 'Undo',
                      onAction: () => repo.restoreComment(c.id),
                    );
                  },
                ),
              ),
              // Room for the last line to scroll clear of the timer button.
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 88),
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

  /// The Timer button and the clock in the corner: this recipe's step
  /// times, or a quick length.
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

  /// Sends the recipe as a file through Android's share sheet: Messages,
  /// WhatsApp, Quick Share, email (5a, D-275). The other phone opens it
  /// in its own Meal Planner.
  Future<void> _send(String id, String title) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ref.read(recipeFilesProvider).write(id);
      if (file == null) return;
      final shared = await ShareReceiver.shareFile(
        file.bytes,
        name: file.name,
        subject: title,
      );
      if (!shared) showSnackOn(messenger, "Couldn't send the recipe");
    } catch (e) {
      showSnackOn(messenger, "Couldn't send the recipe ($e)");
    }
  }

  /// Deletes at once and offers Undo: no "are you sure?" (CLAUDE.md:
  /// removing things must take no effort).
  Future<void> _delete(String id) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(recipeRepositoryProvider);
    context.pop();
    await repo.delete(id);
    showSnackOn(
      messenger,
      'Recipe deleted',
      actionLabel: 'Undo',
      onAction: () => repo.restore(id),
    );
  }
}

enum _MenuAction {
  edit,
  cook,
  send,
  shareMade,
  ask,
  whoCanSee,
  addVersion,
  versionOf,
  ownRecipe,
  delete,
}

class _RecipeMenu extends StatelessWidget {
  const _RecipeMenu({
    required this.hasVersions,
    required this.visibility,
    required this.onWhoCanSee,
    required this.onEdit,
    required this.onCook,
    required this.onSend,
    required this.onShareMade,
    required this.onAsk,
    required this.onAddVersion,
    required this.onVersionOf,
    required this.onOwnRecipe,
    required this.onDelete,
  });

  /// Versions of its dish (D-230): "Make it its own recipe" rather than
  /// "Make a version of…".
  final bool hasVersions;

  /// Who can see it now (D-301).
  final RecipeVisibility visibility;
  final VoidCallback onWhoCanSee;
  final VoidCallback onEdit;
  final VoidCallback onCook;
  final VoidCallback onSend;

  /// "I made this" for your friends (D-312); null signed out.
  final VoidCallback? onShareMade;

  /// A post about it on the boards (5f); null signed out.
  final VoidCallback? onAsk;
  final VoidCallback onAddVersion;
  final VoidCallback onVersionOf;
  final VoidCallback onOwnRecipe;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_MenuAction>(
      onSelected: (a) => switch (a) {
        _MenuAction.edit => onEdit(),
        _MenuAction.cook => onCook(),
        _MenuAction.send => onSend(),
        _MenuAction.shareMade => onShareMade?.call(),
        _MenuAction.ask => onAsk?.call(),
        _MenuAction.whoCanSee => onWhoCanSee(),
        _MenuAction.addVersion => onAddVersion(),
        _MenuAction.versionOf => onVersionOf(),
        _MenuAction.ownRecipe => onOwnRecipe(),
        _MenuAction.delete => onDelete(),
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: _MenuAction.edit,
          child: ListTile(leading: Icon(Icons.edit), title: Text('Edit')),
        ),
        const PopupMenuItem(
          value: _MenuAction.cook,
          child: ListTile(
            leading: Icon(Icons.play_arrow),
            title: Text('Cook mode'),
          ),
        ),
        const PopupMenuItem(
          value: _MenuAction.send,
          child: ListTile(leading: Icon(Icons.share), title: Text('Share')),
        ),
        if (onShareMade != null)
          const PopupMenuItem(
            value: _MenuAction.shareMade,
            child: ListTile(
              leading: Icon(Icons.post_add),
              title: Text('Make a post'),
            ),
          ),
        if (onAsk != null)
          const PopupMenuItem(
            value: _MenuAction.ask,
            child: ListTile(
              leading: Icon(Icons.forum_outlined),
              title: Text('Ask about this recipe'),
            ),
          ),
        PopupMenuItem(
          value: _MenuAction.whoCanSee,
          child: ListTile(
            leading: Icon(visibilityIcon(visibility)),
            title: const Text('Visibility'),
            subtitle: Text(visibility.label),
          ),
        ),
        const PopupMenuItem(
          value: _MenuAction.addVersion,
          child: ListTile(
            leading: Icon(Icons.layers_outlined),
            title: Text('Add a version'),
          ),
        ),
        if (hasVersions)
          const PopupMenuItem(
            value: _MenuAction.ownRecipe,
            child: ListTile(
              leading: Icon(Icons.call_split),
              title: Text('Make it its own recipe'),
            ),
          )
        else
          const PopupMenuItem(
            value: _MenuAction.versionOf,
            child: ListTile(
              leading: Icon(Icons.merge),
              title: Text('Make a version of…'),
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

/// What a planned single item opens (D-108): it isn't a recipe to cook,
/// so its amount, its label's numbers and the meals it's planned for,
/// with a way to change it in My ingredients.
@visibleForTesting
class ItemPage extends ConsumerWidget {
  const ItemPage({super.key, required this.detail});

  final RecipeDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final food = (ref.watch(ownFoodsProvider).value ?? const [])
        .where((f) => f.id == detail.recipe.ownFoodId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(detail.recipe.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(switch (food?.bought) {
            null => 'A single item from My foods',
            final b =>
              '${b.label} food'
                  '${food!.place.trim().isEmpty ? '' : ' from ${food.place.trim()}'}'
                  ' (More → Restaurant & store food)',
          }, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 16),
          if (food != null) ...[
            Text(
              'One serving: ${food.per.text}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(ownFoodSummary(food), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text(
              ownFoodMealsText(food) ??
                  (food.isRestaurant
                      ? 'Plans have it only when you add it.'
                      : 'Plans add it only where a recipe '
                            'lists it as a side.'),
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Change it'),
                onPressed: () => showOwnFoodSheet(context, food: food),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
