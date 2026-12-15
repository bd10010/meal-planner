import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../data/seed/sample_recipes.dart';
import '../../domain/format/durations.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/recipe_photo.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../common/tag_picker.dart';

/// The Library tab: every recipe in a photo grid, with search and filters.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  // Made in initState, not as a lazy `late final`: an empty library never
  // reads it in build, so the first read would be in dispose(), where `ref`
  // is no longer allowed (L-020).
  late final TextEditingController _search;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: ref.read(libraryFilterProvider).search,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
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

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(recipeCountProvider).value;
    final library = ref.watch(libraryProvider);
    final filter = ref.watch(libraryFilterProvider);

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
                : _RecipeGrid(cards: cards),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recipes'),
        actions: const [_LibraryMenu()],
      ),
      body: body,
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
  static const _times = [15, 30, 45, 60, 90];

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
            label: filter.maxMinutes == null
                ? 'Time'
                : '≤ ${formatMinutes(filter.maxMinutes!)}',
            selected: filter.maxMinutes != null,
            onTap: () => showAppSheet<void>(
              context,
              builder: (ctx) => SheetScaffold(
                title: 'Ready in',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in <int?>[null, ..._times])
                      ChoiceChip(
                        label: Text(m == null ? 'Any time' : formatMinutes(m)),
                        selected: current().maxMinutes == m,
                        onSelected: (_) {
                          notifier.set(current().copyWith(maxMinutes: () => m));
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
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
  const _RecipeGrid({required this.cards});

  final List<RecipeCard> cards;

  @override
  Widget build(BuildContext context) {
    const side = 16.0, gap = 12.0;
    final text = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final tileWidth = (box.maxWidth - side * 2 - gap) / 2;
        // Square photo, then a 2-line title, then the time-and-heart row.
        final extent =
            tileWidth + 6 + text.scale(40) + math.max(40, text.scale(20)) + 4;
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
          itemBuilder: (context, i) => _RecipeTile(card: cards[i]),
        );
      },
    );
  }
}

class _RecipeTile extends ConsumerWidget {
  const _RecipeTile({required this.card});

  final RecipeCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final minutes = card.totalMinutes;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        unfocus();
        context.push(Paths.recipe(card.id));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: RecipePhoto(
                path: card.coverPhoto,
                title: card.title,
                colorKey: card.cuisine,
              ),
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
              if (minutes != null) ...[
                Icon(
                  Icons.schedule,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  formatMinutes(minutes),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: card.isFavorite
                    ? 'Remove from favorites'
                    : 'Add to favorites',
                icon: Icon(
                  card.isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: card.isFavorite ? theme.colorScheme.primary : null,
                ),
                onPressed: () => ref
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
            const ListTile(
              enabled: false,
              leading: Icon(Icons.link),
              title: Text('From a link'),
              subtitle: Text('Coming in Phase 1b'),
            ),
            const ListTile(
              enabled: false,
              leading: Icon(Icons.photo_camera_outlined),
              title: Text('From a photo'),
              subtitle: Text('Coming in Phase 2'),
            ),
          ],
        ),
      ),
      child: const Icon(Icons.add),
    );
  }
}
