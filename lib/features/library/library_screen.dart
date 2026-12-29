import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../data/seed/sample_recipes.dart';
import '../../domain/format/durations.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/money.dart';
import '../common/recipe_photo.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../common/tag_picker.dart';
import '../import/import_screen.dart';
import '../shopping/chosen_recipes.dart';
import 'friends_view.dart';
import 'home_view.dart';
import 'social_providers.dart';
import 'who_can_see.dart';

/// The recipes picked for a bulk action. Long-press a tile to start; empty
/// means not selecting. `HomeShell` reads it too: back clears it, and the
/// "+" button hides while selecting (D-024).
final librarySelectionProvider =
    NotifierProvider<LibrarySelection, Set<String>>(LibrarySelection.new);

class LibrarySelection extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};

  void selectAll(Iterable<String> ids) => state = {...ids};

  void clear() {
    if (state.isNotEmpty) state = const {};
  }
}

/// The Library tab (5d, D-301): Home, other people's recipes; Mine, every
/// recipe of yours in a photo grid, with search and filters; Friends.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  /// Home | Mine | Friends, by a tap, as the Plan tab's.
  late final TabController _tabs;

  // Made in initState, not as a lazy `late final`: an empty library never
  // reads it in build, so the first read would be in dispose(), where `ref`
  // is no longer allowed (L-020).
  late final TextEditingController _search;
  Timer? _debounce;

  /// The panel was opened to search: its keyboard comes up by itself.
  bool _searchPeople = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: LibraryTab.values.length,
      vsync: this,
      animationDuration: const Duration(milliseconds: 150),
    );
    _search = TextEditingController(
      text: ref.read(libraryFilterProvider).search,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String text) {
    setState(() {}); // the clear button
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      final notifier = ref.read(libraryFilterProvider.notifier);
      notifier.set(ref.read(libraryFilterProvider).copyWith(search: text));
    });
  }

  void _clearSearch() {
    _search.clear();
    _onSearchChanged('');
  }

  void _clearFilters() {
    _debounce?.cancel();
    _search.clear();
    ref.read(libraryFilterProvider.notifier).clear();
  }

  /// Deletes the selected recipes at once, with Undo (no "are you sure?",
  /// D-022). A tile with versions stands for all of them (D-230).
  Future<void> _deleteSelected(Set<String> selection) async {
    final repo = ref.read(recipeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final tiles = selection.length;
    ref.read(librarySelectionProvider.notifier).clear();
    final ids = [
      ...{
        for (final id in selection) ...[
          id,
          for (final v in await repo.versionsOf(id)) v.id,
        ],
      },
    ];
    await repo.deleteAll(ids);
    showSnackOn(
      messenger,
      tiles == 1 ? 'Deleted 1 recipe' : 'Deleted $tiles recipes',
      actionLabel: 'Undo',
      onAction: () => repo.restoreAll(ids),
    );
  }

  /// "Shop for these" (1d2, D-300): the selected recipes go on the
  /// shopping list, no days needed, and the list opens. A tile with
  /// versions stands for the one it shows.
  Future<void> _shopForSelected(Set<String> selection) async {
    final router = GoRouter.of(context);
    ref.read(librarySelectionProvider.notifier).clear();
    await shopForRecipes(context, ref, {for (final id in selection) id: null});
    router.go(Paths.shopping);
  }

  AppBar _selectionBar(Set<String> selection, List<RecipeCard> cards) {
    final notifier = ref.read(librarySelectionProvider.notifier);
    final allSelected = cards.every((c) => selection.contains(c.id));
    return AppBar(
      leading: IconButton(
        tooltip: 'Cancel selection',
        icon: const Icon(Icons.close),
        onPressed: notifier.clear,
      ),
      title: Text('${selection.length} selected'),
      actions: [
        if (!allSelected)
          IconButton(
            tooltip: 'Select all',
            icon: const Icon(Icons.select_all),
            onPressed: () => notifier.selectAll(cards.map((c) => c.id)),
          ),
        IconButton(
          tooltip: 'Who can see these',
          icon: const Icon(Icons.visibility_outlined),
          onPressed: () async {
            await showWhoCanSee(context, ref, selection);
            notifier.clear();
          },
        ),
        IconButton(
          tooltip: 'Shop for these',
          icon: const Icon(Icons.add_shopping_cart),
          onPressed: () => _shopForSelected(selection),
        ),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _deleteSelected(selection),
        ),
      ],
      bottom: _tabBar(),
    );
  }

  PreferredSizeWidget _tabBar() => PreferredSize(
    preferredSize: const Size.fromHeight(40),
    child: SizedBox(
      height: 40,
      child: TabBar(
        controller: _tabs,
        tabs: const [
          Tab(height: 40, text: 'Home'),
          Tab(height: 40, text: 'Mine'),
          Tab(height: 40, child: _FriendsTabLabel()),
        ],
        onTap: (i) {
          unfocus();
          ref.read(librarySelectionProvider.notifier).clear();
          final tab = LibraryTab.values[i];
          ref.read(libraryTabProvider.notifier).set(tab);
          if (tab == LibraryTab.friends) askFriendsAgain(ref);
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(recipeCountProvider).value;
    final library = ref.watch(libraryProvider);
    final filter = ref.watch(libraryFilterProvider);
    final selection = ref.watch(librarySelectionProvider);
    // A new search or filter drops the selection, so a delete never hits
    // recipes that are no longer on screen.
    ref.listen(
      libraryFilterProvider,
      (_, _) => ref.read(librarySelectionProvider.notifier).clear(),
    );

    final Widget body;
    if (count == null) {
      body = const SizedBox.shrink();
    } else if (count == 0) {
      body = const _EmptyLibrary();
    } else {
      final cards = library.value;
      body = Column(
        children: [
          _SearchField(
            controller: _search,
            onChanged: _onSearchChanged,
            onClear: _clearSearch,
          ),
          _FilterChips(filter: filter),
          if (!filter.isEmpty && cards != null)
            _ResultsLine(count: cards.length, onClear: _clearFilters),
          Expanded(
            child: cards == null
                ? const SizedBox.shrink()
                : cards.isEmpty
                ? _NoMatches(onClear: _clearFilters)
                : _RecipeGrid(cards: cards, selection: selection),
          ),
        ],
      );
    }

    final tab = libraryTabOf(ref);
    if (_tabs.index != tab.index) _tabs.index = tab.index;
    final friendsPanel =
        tab == LibraryTab.friends &&
        ref.watch(socialRepositoryProvider) != null;
    return Scaffold(
      appBar: selection.isEmpty
          ? AppBar(
              title: const Text('Recipes'),
              actions: [
                if (tab == LibraryTab.mine) const _LibraryMenu(),
                if (friendsPanel)
                  Builder(
                    builder: (context) => IconButton(
                      tooltip: 'Friends and people',
                      icon: const Icon(Icons.group_outlined),
                      onPressed: () => Scaffold.of(context).openEndDrawer(),
                    ),
                  ),
              ],
              bottom: _tabBar(),
            )
          : _selectionBar(selection, library.value ?? const []),
      endDrawer: friendsPanel ? FriendsPanel(autofocus: _searchPeople) : null,
      onEndDrawerChanged: (open) {
        if (open) {
          askFriendsAgain(ref);
        } else if (mounted && _searchPeople) {
          setState(() => _searchPeople = false);
        }
      },
      body: switch (tab) {
        LibraryTab.home => const LibraryHomeView(),
        LibraryTab.mine => body,
        LibraryTab.friends => LibraryFriendsView(
          onSearchPeople: () => setState(() => _searchPeople = true),
        ),
      },
    );
  }
}

/// "Friends", with how many people are asking to be friends.
class _FriendsTabLabel extends ConsumerWidget {
  const _FriendsTabLabel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asking = ref.watch(myFriendsProvider).value?.requests.length ?? 0;
    return Badge(
      isLabelVisible: asking > 0,
      label: Text('$asking'),
      offset: const Offset(14, -4),
      child: const Text('Friends'),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search recipes or ingredients',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                ),
          filled: true,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// Favorites, max time, and a chip per tag kind that opens a picker sheet.
class _FilterChips extends ConsumerWidget {
  const _FilterChips({required this.filter});

  final LibraryFilter filter;

  static const _tagKinds = [TagKind.cuisine, TagKind.method, TagKind.mealType];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(libraryFilterProvider.notifier);
    LibraryFilter current() => ref.read(libraryFilterProvider);

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          FilterChip(
            avatar: Icon(
              filter.favoritesOnly ? Icons.favorite : Icons.favorite_border,
            ),
            showCheckmark: false,
            label: const Text('Favorites'),
            selected: filter.favoritesOnly,
            onSelected: (on) =>
                notifier.set(current().copyWith(favoritesOnly: on)),
          ),
          const SizedBox(width: 8),
          _MenuChip(
            label: switch (filter.maxMinutes) {
              null => 'Time',
              final m => 'Less than ${formatMinutes(m)}',
            },
            selected: filter.maxMinutes != null,
            onTap: () => showAppSheet<void>(
              context,
              builder: (ctx) => _TimeSheet(
                current: current().maxMinutes,
                onPick: (m) =>
                    notifier.set(current().copyWith(maxMinutes: () => m)),
              ),
            ),
          ),
          for (final kind in _tagKinds) ...[
            const SizedBox(width: 8),
            _MenuChip(
              label: switch (filter.tags[kind]?.length ?? 0) {
                0 => kind.label,
                final n => '${kind.label} · $n',
              },
              selected: (filter.tags[kind]?.isNotEmpty ?? false),
              onTap: () => showTagPicker(
                context,
                kind: kind,
                isSelected: (t) => current().hasTag(t),
                onToggle: (t) => notifier.set(current().toggleTag(t)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Ready in": a few common limits, any number of minutes ("Custom…"), or
/// any time. A limit includes recipes that take exactly that long (D-024).
class _TimeSheet extends StatelessWidget {
  const _TimeSheet({required this.current, required this.onPick});

  final int? current;
  final ValueChanged<int?> onPick;

  static const _presets = [15, 30, 45, 60, 90];

  void _pick(BuildContext context, int? minutes) {
    onPick(minutes);
    Navigator.pop(context);
  }

  Future<void> _askCustom(BuildContext context, int? custom) async {
    final text = await askText(
      context,
      title: 'Ready in less than',
      hint: 'Minutes',
      initial: custom?.toString() ?? '',
      action: 'Set',
      keyboardType: TextInputType.number,
      suffix: 'min',
    );
    final minutes = int.tryParse(text ?? '');
    if (minutes == null || minutes <= 0 || !context.mounted) return;
    _pick(context, minutes);
  }

  @override
  Widget build(BuildContext context) {
    final custom = _presets.contains(current) ? null : current;
    ChoiceChip limit(int m) => ChoiceChip(
      label: Text('Less than ${formatMinutes(m)}'),
      selected: current == m,
      onSelected: (_) => _pick(context, m),
    );
    return SheetScaffold(
      title: 'Ready in',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Any time'),
            selected: current == null,
            onSelected: (_) => _pick(context, null),
          ),
          for (final m in _presets) limit(m),
          if (custom != null) limit(custom),
          ActionChip(
            avatar: const Icon(Icons.edit),
            label: const Text('Custom…'),
            onPressed: () => _askCustom(context, custom),
          ),
        ],
      ),
    );
  }
}

/// A filter chip that opens a sheet ("Cuisine ▾").
class _MenuChip extends StatelessWidget {
  const _MenuChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label), const Icon(Icons.arrow_drop_down, size: 18)],
      ),
      showCheckmark: false,
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

/// "3 recipes · Clear filters", shown while any filter is on. It sits under
/// the chips rather than among them, so the chips never move under a finger.
class _ResultsLine extends StatelessWidget {
  const _ResultsLine({required this.count, required this.onClear});

  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              count == 1 ? '1 recipe' : '$count recipes',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onClear, child: const Text('Clear filters')),
        ],
      ),
    );
  }
}

class _RecipeGrid extends StatelessWidget {
  const _RecipeGrid({required this.cards, required this.selection});

  final List<RecipeCard> cards;
  final Set<String> selection;

  @override
  Widget build(BuildContext context) {
    const side = 16.0, gap = 12.0;
    final text = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final tileWidth = (box.maxWidth - side * 2 - gap) / 2;
        // Square photo, then a 2-line title, then the facts (time; protein
        // and cost) next to the heart.
        final extent =
            tileWidth + 6 + text.scale(40) + math.max(40, text.scale(32)) + 4;
        return GridView.builder(
          // Room at the bottom for the "+" button.
          padding: const EdgeInsets.fromLTRB(side, 4, side, 96),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: gap,
            mainAxisSpacing: 8,
            mainAxisExtent: extent,
          ),
          itemCount: cards.length,
          itemBuilder: (context, i) => _RecipeTile(
            card: cards[i],
            selecting: selection.isNotEmpty,
            selected: selection.contains(cards[i].id),
          ),
        );
      },
    );
  }
}

/// A recipe in the grid. Tap opens it; long-press starts selecting, and
/// while selecting, a tap picks or unpicks it.
class _RecipeTile extends ConsumerWidget {
  const _RecipeTile({
    required this.card,
    required this.selecting,
    required this.selected,
  });

  final RecipeCard card;
  final bool selecting;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final minutes = card.totalMinutes;
    final facts = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final nutrition = libraryNutritionText(card);
    void toggle() {
      unfocus();
      ref.read(librarySelectionProvider.notifier).toggle(card.id);
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: selecting
          ? toggle
          : () {
              unfocus();
              context.push(Paths.recipe(card.id));
            },
      onLongPress: toggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // A picked photo shrinks a little, as in a gallery app.
                AnimatedPadding(
                  duration: const Duration(milliseconds: 150),
                  padding: EdgeInsets.all(selected ? 10 : 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RecipePhoto(
                      path: card.coverPhoto,
                      title: card.title,
                      colorKey: card.cuisine,
                    ),
                  ),
                ),
                if (selecting)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: _SelectMark(selected: selected),
                  ),
                // Chili A, B, C in one tile (D-230).
                if (card.versions > 1)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: _VersionsPill(count: card.versions),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            card.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (minutes != null)
                      Row(
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          // "1 h 30 min" beside the heart overflowed.
                          Flexible(
                            child: Text(
                              formatMinutes(minutes),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: facts,
                            ),
                          ),
                        ],
                      ),
                    if (nutrition.isNotEmpty)
                      Text(
                        nutrition,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: facts,
                      ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: card.isFavorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                icon: Icon(
                  card.isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: card.isFavorite ? theme.colorScheme.primary : null,
                ),
                // Off while selecting, so a tap there picks the recipe.
                onPressed: selecting
                    ? null
                    : () => ref
                          .read(recipeRepositoryProvider)
                          .setFavorite(card.id, !card.isFavorite),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A tile's protein and cost per serving (1h, D-086): "26 g protein ·
/// ≈ \$2.10"; a cost the owner typed in has no "≈" ("\$2.50"), as on the
/// recipe page (D-084). Empty when neither is known.
String libraryNutritionText(RecipeCard card) => [
  if (card.protein case final g?) '${gramsText(g)} protein',
  if (card.cents case final c?)
    card.costIsEstimate ? approxMoney(c) : formatCents(c.round()),
].join(' · ');

/// "3 versions" on a tile's photo (D-230).
class _VersionsPill extends StatelessWidget {
  const _VersionsPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_outlined, size: 14, color: scheme.onSurface),
            const SizedBox(width: 4),
            Text(
              '$count versions',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: scheme.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}

/// The round tick in a tile's corner while selecting.
class _SelectMark extends StatelessWidget {
  const _SelectMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? colors.surface : Colors.black26,
      ),
      child: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        size: 28,
        color: selected ? colors.primary : Colors.white,
        semanticLabel: selected ? 'Selected' : 'Not selected',
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Add your first recipe', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Or load some sample recipes to try things out. '
              'You can remove them all at once later.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.push(Paths.newRecipe),
              icon: const Icon(Icons.add),
              label: const Text('New recipe'),
            ),
            const SizedBox(height: 8),
            const _LoadSamplesButton(),
          ],
        ),
      ),
    );
  }
}

class _LoadSamplesButton extends ConsumerStatefulWidget {
  const _LoadSamplesButton();

  @override
  ConsumerState<_LoadSamplesButton> createState() => _LoadSamplesButtonState();
}

class _LoadSamplesButtonState extends ConsumerState<_LoadSamplesButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _loading
          ? null
          : () async {
              setState(() => _loading = true);
              await loadSamplesInteractive(context, ref);
              if (mounted) setState(() => _loading = false);
            },
      icon: _loading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.auto_awesome),
      label: const Text('Load sample recipes'),
    );
  }
}

/// Loads the sample recipes and says how many were added.
Future<void> loadSamplesInteractive(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final added = await loadSampleRecipes(
    ref.read(recipeRepositoryProvider),
    ref.read(tagRepositoryProvider),
  );
  showSnackOn(
    messenger,
    added == 0
        ? 'The sample recipes are already in your library'
        : 'Added $added sample recipes',
  );
}

class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('No recipes match', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onClear,
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }
}

enum _MenuAction { loadSamples, removeSamples }

/// The app bar's ⋮ menu: add or remove the sample recipes (D-021).
class _LibraryMenu extends ConsumerWidget {
  const _LibraryMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<_MenuAction>(
      onSelected: (action) async {
        switch (action) {
          case _MenuAction.loadSamples:
            await loadSamplesInteractive(context, ref);
          case _MenuAction.removeSamples:
            final repo = ref.read(recipeRepositoryProvider);
            final messenger = ScaffoldMessenger.of(context);
            final ids = await repo.deleteSamples();
            showSnackOn(
              messenger,
              ids.isEmpty
                  ? 'There are no sample recipes'
                  : 'Removed ${ids.length} sample recipes',
              actionLabel: ids.isEmpty ? null : 'Undo',
              onAction: () => repo.restoreAll(ids),
            );
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _MenuAction.loadSamples,
          child: Text('Load sample recipes'),
        ),
        PopupMenuItem(
          value: _MenuAction.removeSamples,
          child: Text('Remove sample recipes'),
        ),
      ],
    );
  }
}

/// The Library tab's "+" button (shown by `HomeShell`): new recipe now;
/// from a link (1b) and from a photo (Phase 2) later.
class LibraryFab extends StatelessWidget {
  const LibraryFab({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      tooltip: 'Add a recipe',
      onPressed: () => showAppSheet<void>(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('New recipe'),
              subtitle: const Text('Type it in'),
              onTap: () {
                Navigator.pop(ctx);
                context.push(Paths.newRecipe);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('From a link'),
              subtitle: const Text('Paste one, or share it from Chrome'),
              onTap: () {
                Navigator.pop(ctx);
                importFromLink(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.content_paste),
              title: const Text('Paste a recipe'),
              subtitle: const Text('Copy its text on any page first'),
              onTap: () {
                Navigator.pop(ctx);
                pasteRecipe(context);
              },
            ),
            const ListTile(
              enabled: false,
              leading: Icon(Icons.photo_camera_outlined),
              title: Text('From a photo'),
              subtitle: Text('Coming soon'),
            ),
          ],
        ),
      ),
      child: const Icon(Icons.add),
    );
  }
}
