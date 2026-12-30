import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/sharing/browse_filter.dart';
import '../../domain/sharing/explore.dart';
import '../../domain/sharing/social.dart';
import 'filter_parts.dart';
import 'home_view.dart' show SocialSignIn;
import 'social_parts.dart';
import 'social_providers.dart';

/// Library → Explore (5e, D-311): everyone's recipes, with a search, My recipes'
/// filters, cost, and sorting. The server searches; filtering and sorting
/// are done here, on what came back.
class LibraryExploreView extends ConsumerStatefulWidget {
  const LibraryExploreView({super.key});

  @override
  ConsumerState<LibraryExploreView> createState() => _LibraryExploreViewState();
}

class _LibraryExploreViewState extends ConsumerState<LibraryExploreView> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  /// What was asked for last: the box, half a second after typing stops.
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _onSearch(String text) {
    setState(() {}); // the clear button
    _debounce?.cancel();
    final query = text.trim();
    if (query.length < 2) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() => _query = query);
      _toTop();
    });
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
    ref.read(exploreProvider.notifier).setFilter(const BrowseFilter());
    _toTop();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(socialRepositoryProvider) == null) {
      return const SocialSignIn(
        title: "Explore everyone's recipes",
        text:
            'Search what other people cook, by time, cost or cuisine, and '
            'save any of it to your own.',
      );
    }
    final searching = _query.isNotEmpty;
    final AsyncValue<List<OtherRecipe>> async = searching
        ? ref.watch(recipeSearchProvider(_query))
        : ref
              .watch(browsedProvider)
              .whenData((b) => forYouFirst(b.all, b.forYou));
    final (:filter, :sort) = ref.watch(exploreProvider);
    final likes = ref.watch(likeChangesProvider);
    final all = async.value;
    final found = all == null
        ? null
        : sortRecipes(
            filter.isEmpty
                ? all
                : all.where(
                    (r) =>
                        filter.matches(r, liked: (likes[r.id] ?? r.likes).mine),
                  ),
            sort,
          );
    final choices = ref.read(exploreProvider.notifier);
    void again() => searching
        ? ref.invalidate(recipeSearchProvider(_query))
        : ref.invalidate(browsedProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SocialSearchField(
            controller: _search,
            hint: "Search everyone's recipes",
            onChanged: _onSearch,
          ),
        ),
        BrowseFilterChips(
          filter: filter,
          recipes: all ?? const [],
          showCost: true,
          leading: SortChip(
            sort: sort,
            onPick: (s) {
              choices.setSort(s);
              _toTop();
            },
          ),
          onChanged: (f) {
            choices.setFilter(f);
            _toTop();
          },
        ),
        if (found != null && (searching || !filter.isEmpty))
          ResultsLine(count: found.length, onClear: _clear),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => searching
                ? pullAgain(ref, recipeSearchProvider(_query).future)
                : pullAgain(ref, browsedProvider.future),
            child: CustomScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (found == null)
                  async.hasError
                      ? SocialMessage.failed(async.error!, onRetry: again)
                      : socialLoading
                else if (found.isNotEmpty)
                  OtherRecipeGrid(recipes: found)
                else if (!filter.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: NoMatches(onClear: _clear),
                  )
                else if (searching)
                  SocialMessage(
                    icon: Icons.search_off,
                    title: 'No recipes match "$_query"',
                  )
                else
                  const SocialMessage(
                    icon: Icons.restaurant_menu,
                    title: 'Nothing here yet',
                    text: 'Recipes show up as other people add them.',
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
