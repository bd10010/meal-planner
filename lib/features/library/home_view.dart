import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../plan/shared/shared_parts.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// Library → Home (5d, D-301): recipes from other people, the ones most
/// like yours first, and a search through all of them.
class LibraryHomeView extends ConsumerStatefulWidget {
  const LibraryHomeView({super.key});

  @override
  ConsumerState<LibraryHomeView> createState() => _LibraryHomeViewState();
}

class _LibraryHomeViewState extends ConsumerState<LibraryHomeView> {
  final _search = TextEditingController();
  Timer? _debounce;

  /// What was asked for last: the box, half a second after typing stops.
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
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
      if (mounted) setState(() => _query = query);
    });
  }

  void _show(LibraryTab tab) => ref.read(libraryTabProvider.notifier).set(tab);

  @override
  Widget build(BuildContext context) {
    if (ref.watch(socialRepositoryProvider) == null) {
      return const SocialSignIn(
        title: 'See what others cook',
        text:
            'Recipes from your friends and everyone else who uses the app, '
            'the ones most like yours first. Save any of them to your own.',
      );
    }
    final searching = _query.isNotEmpty;
    return RefreshIndicator(
      onRefresh: () => searching
          ? pullAgain(ref, recipeSearchProvider(_query).future)
          : pullAgain(ref, forYouProvider.future),
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SocialSearchField(
                controller: _search,
                hint: "Search everyone's recipes",
                onChanged: _onSearch,
              ),
            ),
          ),
          ...searching ? _results() : _forYou(),
        ],
      ),
    );
  }

  List<Widget> _results() {
    final async = ref.watch(recipeSearchProvider(_query));
    return [
      switch (async) {
        AsyncValue(value: final found?) when found.isEmpty => SocialMessage(
          icon: Icons.search_off,
          title: 'No recipes match "$_query"',
        ),
        AsyncValue(value: final found?) => OtherRecipeGrid(recipes: found),
        AsyncValue(:final error?) => SocialMessage.failed(
          error,
          onRetry: () => ref.invalidate(recipeSearchProvider(_query)),
        ),
        _ => socialLoading,
      },
    ];
  }

  List<Widget> _forYou() {
    final theme = Theme.of(context);
    final async = ref.watch(forYouProvider);
    return [
      const SliverToBoxAdapter(child: _SeenByOthersCard()),
      ...switch (async) {
        AsyncValue(value: final page?) when page.recipes.isEmpty => [
          SocialMessage(
            icon: Icons.restaurant_menu,
            title: 'Nothing new here yet',
            text: 'Recipes show up as friends and other people add them.',
            actions: [
              FilledButton.icon(
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Add friends'),
                onPressed: () => _show(LibraryTab.friends),
              ),
              OutlinedButton(
                onPressed: () => _show(LibraryTab.mine),
                child: const Text('My recipes'),
              ),
            ],
          ),
        ],
        AsyncValue(value: final page?) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('For you', style: theme.textTheme.titleMedium),
            ),
          ),
          OtherRecipeGrid(recipes: page.recipes),
        ],
        AsyncValue(:final error?) => [
          SocialMessage.failed(
            error,
            onRetry: () => ref.invalidate(forYouProvider),
            actions: [
              FilledButton(
                onPressed: () => _show(LibraryTab.mine),
                child: const Text('My recipes'),
              ),
            ],
          ),
        ],
        _ => [socialLoading],
      },
    ];
  }
}

/// Said once: accounts start public (D-301), so other people can see your
/// recipes from the day you sign in.
class _SeenByOthersCard extends ConsumerWidget {
  const _SeenByOthersCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(seenByOthersReadProvider).value ?? true) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    void read() => ref.read(settingsRepositoryProvider).setSeenByOthersRead();
    return Card.filled(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Other people can see your recipes too',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'With their notes, but never your stars or what you cook. '
              'To hide some, press and hold them under Mine and tap the eye. '
              'To show them only to friends, make your account private.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                children: [
                  TextButton(
                    onPressed: () {
                      read();
                      context.push(Paths.account);
                    },
                    child: const Text('Account'),
                  ),
                  TextButton(onPressed: read, child: const Text('OK')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Home and Friends while signed out.
class SocialSignIn extends StatelessWidget {
  const SocialSignIn({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Card.filled(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.groups_outlined,
                      color: theme.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                const ContinueWithGoogle(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
