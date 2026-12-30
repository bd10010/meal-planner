import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Refreshable;

import '../../data/providers.dart';
import '../../domain/recipes/recipe_names.dart';
import '../../domain/sharing/browse_filter.dart';
import '../../domain/sharing/explore.dart';
import '../../domain/sharing/social.dart';

/// The Library's tabs (5d, D-301; Explore: 5e, D-311): other people's
/// recipes picked for you, all of them, your own, and people.
enum LibraryTab { home, explore, mine, friends }

/// The tab picked, kept while the app runs; null: the usual one
/// ([libraryTabOf]).
final libraryTabProvider = NotifierProvider<LibraryTabChoice, LibraryTab?>(
  LibraryTabChoice.new,
);

class LibraryTabChoice extends Notifier<LibraryTab?> {
  @override
  LibraryTab? build() => null;

  void set(LibraryTab tab) => state = tab;
}

/// The tab shown: the one picked, else Home once signed in (D-301), and
/// My recipes while signed out, where Home has nothing to show. A function, not
/// a provider made of others: the Library sleeps behind other tabs, and a
/// chain of providers waking up mid-build throws (L-305).
LibraryTab libraryTabOf(WidgetRef ref) {
  final picked = ref.watch(libraryTabProvider);
  final signedIn = ref.watch(socialRepositoryProvider) != null;
  return picked ?? (signedIn ? LibraryTab.home : LibraryTab.mine);
}

/// These ask the server once and keep the answer; pulling down asks
/// again. No automatic retries: the screens say "You're offline" with a
/// button.
Duration? _noRetry(int count, Object error) => null;

/// Everyone's recipes, for Home and Explore: fetched once for both.
final browsedProvider = FutureProvider<BrowsedRecipes>(retry: _noRetry, (
  ref,
) async {
  final repo = ref.watch(socialRepositoryProvider);
  final now = ref.watch(clockProvider);
  if (repo == null) {
    return (
      all: const <OtherRecipe>[],
      forYou: const <OtherRecipe>[],
      at: now(),
    );
  }
  return repo.browse();
});

/// Explore's filters and sorting, kept while the app runs, as My recipes' are.
/// The search box isn't in it: the server searches.
final exploreProvider =
    NotifierProvider<ExploreChoices, ({BrowseFilter filter, ExploreSort sort})>(
      ExploreChoices.new,
    );

class ExploreChoices
    extends Notifier<({BrowseFilter filter, ExploreSort sort})> {
  @override
  ({BrowseFilter filter, ExploreSort sort}) build() =>
      (filter: const BrowseFilter(), sort: ExploreSort.forYou);

  void setFilter(BrowseFilter filter) =>
      state = (filter: filter, sort: state.sort);

  void setSort(ExploreSort sort) => state = (filter: state.filter, sort: sort);
}

/// Your friends, requests, code and private switch; null signed out.
final myFriendsProvider = FutureProvider<MyFriends?>(
  retry: _noRetry,
  (ref) async => ref.watch(socialRepositoryProvider)?.myFriends(),
);

final personPageProvider = FutureProvider.autoDispose
    .family<PersonPage?, String>(
      retry: _noRetry,
      (ref, id) async => ref.watch(socialRepositoryProvider)?.personPage(id),
    );

final recipeSearchProvider = FutureProvider.autoDispose
    .family<List<OtherRecipe>, String>(
      retry: _noRetry,
      (ref, query) async =>
          await ref.watch(socialRepositoryProvider)?.searchRecipes(query) ??
          const [],
    );

final peopleSearchProvider = FutureProvider.autoDispose
    .family<List<Person>, String>(
      retry: _noRetry,
      (ref, query) async =>
          await ref.watch(socialRepositoryProvider)?.searchPeople(query) ??
          const [],
    );

/// Views, likes and comments of your own recipes, by id, for My recipes (D-307);
/// null signed out.
final mySocialProvider = FutureProvider<Map<String, RecipeSocial>?>(
  retry: _noRetry,
  (ref) async => ref.watch(socialRepositoryProvider)?.mySocial(),
);

/// A recipe's likes, comments and views as the server has them; null when
/// it won't say (offline, Only me, or one you know only from a shared
/// plan).
final recipeSocialProvider = FutureProvider.autoDispose
    .family<RecipeSocial?, String>(retry: _noRetry, (ref, id) async {
      final repo = ref.watch(socialRepositoryProvider);
      if (repo == null) return null;
      try {
        return await repo.socialOf(id);
      } on SocialException {
        return null;
      }
    });

/// A recipe's or post's comments, oldest first.
final commentsProvider = FutureProvider.autoDispose
    .family<List<SocialComment>, SocialPlace>(
      retry: _noRetry,
      (ref, place) async =>
          await ref.watch(socialRepositoryProvider)?.comments(place) ??
          const [],
    );

/// "I made this" posts, yours and your friends', for Home (D-312).
final postsProvider = FutureProvider<List<MadePost>>(
  retry: _noRetry,
  (ref) async => await ref.watch(socialRepositoryProvider)?.posts() ?? const [],
);

/// One person's, for their page (D-395).
final personPostsProvider = FutureProvider.autoDispose
    .family<List<MadePost>, String>(
      retry: _noRetry,
      (ref, id) async =>
          await ref.watch(socialRepositoryProvider)?.personPosts(id) ??
          const [],
    );

/// The lists a post of yours is in: asked for again once one is added,
/// taken away or put back.
void refreshPosts(ProviderContainer container) => container
  ..invalidate(postsProvider)
  ..invalidate(personPostsProvider);

/// One of them on its own page, from the bell.
final postProvider = FutureProvider.autoDispose.family<MadePost?, String>(
  retry: _noRetry,
  (ref, id) async => ref.watch(socialRepositoryProvider)?.openPost(id),
);

final peopleYouMayKnowProvider = FutureProvider<List<MaybeFriend>>(
  retry: _noRetry,
  (ref) async =>
      await ref.watch(socialRepositoryProvider)?.peopleYouMayKnow() ?? const [],
);

/// People taken off that list, by profile id.
final hiddenPeopleProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(settingsRepositoryProvider).watchHiddenPeople(),
);

/// People asked from "People you may know" since the list was fetched:
/// they stay there as "Asked" rather than jumping away under your finger.
final askedPeopleProvider = NotifierProvider<AskedPeople, Set<String>>(
  AskedPeople.new,
);

class AskedPeople extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.watch(socialRepositoryProvider);
    return const {};
  }

  void add(String profileId) => state = {...state, profileId};
}

/// The bell's lines.
final activityProvider = FutureProvider.autoDispose<BellPage>(
  retry: _noRetry,
  (ref) async =>
      await ref.watch(socialRepositoryProvider)?.activity() ??
      (lines: const <Activity>[], newest: null, anyNew: false),
);

/// How many of them are new; 0 signed out and when the server can't be
/// asked: a number that may be wrong is worse than none.
final activityCountProvider = FutureProvider<int>(retry: _noRetry, (ref) async {
  final repo = ref.watch(socialRepositoryProvider);
  if (repo == null) return 0;
  try {
    return await repo.activityCount();
  } on SocialException {
    return 0;
  }
});

/// Likes given or taken back since the lists were fetched, by the recipe's
/// or post's id, so every tile shows them at once.
final likeChangesProvider =
    NotifierProvider<LikeChanges, Map<String, RecipeLikes>>(LikeChanges.new);

class LikeChanges extends Notifier<Map<String, RecipeLikes>> {
  @override
  Map<String, RecipeLikes> build() {
    // Another account has its own.
    ref.watch(socialRepositoryProvider);
    return const {};
  }

  void put(String id, RecipeLikes likes) => state = {...state, id: likes};
}

/// How many comments recipes and posts have, where that changed since the
/// lists were fetched.
final commentCountsProvider = NotifierProvider<CommentCounts, Map<String, int>>(
  CommentCounts.new,
);

class CommentCounts extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() {
    ref.watch(socialRepositoryProvider);
    return const {};
  }

  void put(String id, int count) {
    if (state[id] != count) state = {...state, id: count};
  }
}

/// How many people opened recipes, as last seen on their pages: opening
/// one counts a view the lists don't have yet.
final viewCountsProvider = NotifierProvider<ViewCounts, Map<String, int>>(
  ViewCounts.new,
);

class ViewCounts extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() {
    ref.watch(socialRepositoryProvider);
    return const {};
  }

  void put(String id, int count) {
    if (state[id] != count) state = {...state, id: count};
  }
}

/// A bucket photo's path on this phone, fetched the first time.
final remotePhotoProvider = FutureProvider.autoDispose.family<String?, String>(
  retry: _noRetry,
  (ref, remote) => ref.watch(remotePhotosProvider).get(remote),
);

/// The names of your own recipes, as [recipeNameKey]: a tile whose name is
/// here is one you have already.
final myRecipeNamesProvider = StreamProvider<Set<String>>(
  (ref) => ref
      .watch(recipeRepositoryProvider)
      .watchLibrary(const LibraryFilter())
      .map((cards) => {for (final c in cards) recipeNameKey(c.title)}),
);

/// "Other people can see your recipes" was read (D-302).
final seenByOthersReadProvider = StreamProvider<bool>(
  (ref) => ref.watch(settingsRepositoryProvider).watchSeenByOthersRead(),
);

/// Pulling down: asks the server again and waits for the answer. When it
/// fails, the page itself says why.
Future<void> pullAgain(WidgetRef ref, Refreshable<Future<Object?>> list) async {
  try {
    final _ = await ref.refresh(list);
  } on Object {
    // Shown by the page.
  }
}

/// Pulling Home down: everything on it, asked for at once.
Future<void> pullHomeAgain(WidgetRef ref) => Future.wait([
  pullAgain(ref, browsedProvider.future),
  pullAgain(ref, postsProvider.future),
  pullAgain(ref, peopleYouMayKnowProvider.future),
]);

/// Someone may have asked or accepted since: asked for again when Friends
/// opens and when the app comes back. What was there stays on
/// screen meanwhile.
void askFriendsAgain(WidgetRef ref) {
  if (!ref.exists(myFriendsProvider)) return;
  if (ref.read(myFriendsProvider).isLoading) return;
  ref.invalidate(myFriendsProvider);
}

/// Someone may have looked at your recipes since: asked for again when My
/// recipes opens and when the app comes back.
void askMySocialAgain(WidgetRef ref) {
  if (!ref.exists(mySocialProvider)) return;
  if (ref.read(mySocialProvider).isLoading) return;
  ref.invalidate(mySocialProvider);
}

/// Back in the app: requests and the bell's number are asked for again, and
/// after ten minutes or more Home and Explore too, when they're next looked
/// at.
void refreshSocialIfOld(WidgetRef ref) {
  askFriendsAgain(ref);
  askMySocialAgain(ref);
  if (ref.exists(activityCountProvider)) ref.invalidate(activityCountProvider);
  if (!ref.exists(browsedProvider)) return;
  final at = ref.read(browsedProvider).value?.at;
  final now = ref.read(clockProvider)();
  if (at != null && now.difference(at) < const Duration(minutes: 10)) return;
  ref
    ..invalidate(browsedProvider)
    ..invalidate(postsProvider)
    ..invalidate(peopleYouMayKnowProvider);
}

/// Friendships changed: what depends on them is asked for again.
void refreshFriends(WidgetRef ref) {
  ref
    ..invalidate(myFriendsProvider)
    ..invalidate(browsedProvider)
    ..invalidate(postsProvider)
    ..invalidate(peopleYouMayKnowProvider)
    ..invalidate(personPageProvider)
    ..invalidate(personPostsProvider)
    ..invalidate(peopleSearchProvider);
}
