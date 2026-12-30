import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/sharing/explore.dart';
import '../../domain/sharing/feed.dart';
import '../common/settings_parts.dart';
import '../plan/plan_pickers.dart';
import '../plan/shared/shared_parts.dart';
import 'feed_parts.dart';
import 'share_made_sheet.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// Library → Home (5e, D-311): friends' news, recipes you may like and
/// people you may know, as one feed (`buildFeed`).
class LibraryHomeView extends ConsumerWidget {
  const LibraryHomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(socialRepositoryProvider) == null) {
      return const SocialSignIn(
        title: 'See what others cook',
        text:
            'Recipes from your friends and everyone else who uses the app. '
            'Save any of them to your own.',
      );
    }
    return RefreshIndicator(
      onRefresh: () => pullHomeAgain(ref),
      child: CustomScrollView(
        // Where you were, after a look at another tab.
        key: const PageStorageKey('library-home'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: _feed(context, ref),
      ),
    );
  }

  List<Widget> _feed(BuildContext context, WidgetRef ref) {
    void show(LibraryTab tab) => ref.read(libraryTabProvider.notifier).set(tab);
    final browsed = ref.watch(browsedProvider);
    final posts = ref.watch(postsProvider);
    final people = ref.watch(peopleYouMayKnowProvider);
    final hidden = ref.watch(hiddenPeopleProvider).value ?? const {};
    const top = [
      SliverToBoxAdapter(child: _SeenByOthersCard()),
      SliverToBoxAdapter(child: _WhatDidYouMake()),
    ];
    final page = browsed.value;
    if (page == null) {
      return [
        if (browsed.error case final error?)
          SocialMessage.failed(
            error,
            onRetry: () => ref
              ..invalidate(browsedProvider)
              ..invalidate(postsProvider)
              ..invalidate(peopleYouMayKnowProvider),
            actions: [
              FilledButton(
                onPressed: () => show(LibraryTab.mine),
                child: const Text('My recipes'),
              ),
            ],
          )
        else
          socialLoading,
      ];
    }
    // All of it at once, so nothing jumps in while you read.
    bool waiting(AsyncValue<Object?> v) => !v.hasValue && !v.hasError;
    if (waiting(posts) || waiting(people)) return [...top, socialLoading];

    final items = buildFeed(
      all: page.all,
      forYou: page.forYou,
      posts: posts.value ?? const [],
      people: people.value ?? const [],
      hidden: hidden,
      now: page.at,
    );
    return [
      ...top,
      if (!posts.hasValue)
        SliverToBoxAdapter(
          child: ListTile(
            leading: const Icon(Icons.error_outline),
            title: const Text("Couldn't load your friends' posts"),
            trailing: TextButton(
              onPressed: () => ref.invalidate(postsProvider),
              child: const Text('Try again'),
            ),
          ),
        ),
      if (items.isEmpty)
        SocialMessage(
          icon: Icons.restaurant_menu,
          title: 'Nothing new here yet',
          text: 'Recipes show up as friends and other people add them.',
          actions: [
            FilledButton.icon(
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Add friends'),
              onPressed: () => show(LibraryTab.friends),
            ),
            OutlinedButton(
              onPressed: () => show(LibraryTab.mine),
              child: const Text('My recipes'),
            ),
          ],
        )
      else ...[
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, i) => Column(
            key: ValueKey(_keyOf(items[i])),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [const FeedGap(), _item(context, ref, items[i])],
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            children: [
              const FeedGap(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.search),
                  label: const Text('Find more in Explore'),
                  onPressed: () => show(LibraryTab.explore),
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  static String _keyOf(FeedItem item) => switch (item) {
    FeedMade(:final post) => 'post ${post.id}',
    FeedAdded(:final recipes) => 'added ${recipes.first.id}',
    FeedSuggested(:final recipe) => 'suggested ${recipe.id}',
    FeedForYou() => 'for you',
    FeedPopular() => 'popular',
    FeedPeople() => 'people',
  };

  static Widget _item(BuildContext context, WidgetRef ref, FeedItem item) =>
      switch (item) {
        FeedMade(:final post) => MadePostCard(post: post),
        FeedAdded(recipes: [final only]) => RecipePostCard(recipe: only),
        FeedAdded(:final recipes) => RecipesPostCard(recipes: recipes),
        FeedSuggested(:final recipe) => RecipePostCard(
          recipe: recipe,
          suggested: true,
        ),
        FeedForYou(:final recipes) => FeedRow.recipes(
          title: 'For you',
          recipes: recipes,
          onMore: () => context.push(Paths.forYou),
        ),
        FeedPopular(:final recipes) => FeedRow.recipes(
          title: 'Popular this week',
          recipes: recipes,
          onMore: () {
            ref.read(exploreProvider.notifier).setSort(ExploreSort.liked);
            ref.read(libraryTabProvider.notifier).set(LibraryTab.explore);
          },
        ),
        FeedPeople(:final people) => FeedRow(
          title: 'People you may know',
          onMore: () => context.push(Paths.peopleYouMayKnow),
          child: PeopleStrip(people: people),
        ),
      };
}

/// Between two posts, on people's pages too.
class FeedGap extends StatelessWidget {
  const FeedGap({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    child: const SizedBox(height: 8, width: double.infinity),
  );
}

/// A new post: pick what you made, then a photo and a line (D-312).
Future<void> _startPost(BuildContext context) async {
  final card = await pickRecipe(context, title: 'What did you make?');
  if (card == null || !context.mounted) return;
  await showShareMade(context, recipeId: card.id);
}

/// The "+" button on Home (shown by `HomeShell`): a new post, as the box
/// at the top, from anywhere in the feed (D-365).
class HomeFab extends StatelessWidget {
  const HomeFab({super.key});

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    tooltip: 'New post',
    onPressed: () => _startPost(context),
    child: const Icon(Icons.add),
  );
}

/// "What did you make?", at the top of Home.
class _WhatDidYouMake extends ConsumerWidget {
  const _WhatDidYouMake();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final me = ref.watch(meProfileProvider).value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          PersonAvatar(
            profileId: me?.id ?? '',
            name: me?.displayName ?? '',
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Material(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _startPost(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'What did you make?',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.photo_camera_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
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
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Other people can see your recipes too',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const InfoButton(
                  title: 'Hiding your recipes',
                  info:
                      'To hide some, press and hold them under My recipes, '
                      'then tap the eye.\n'
                      'To show them only to friends, make your account '
                      'private.',
                ),
              ],
            ),
            Text(
              'With their notes, but never your stars, or what you cook '
              'unless you share it.',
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
