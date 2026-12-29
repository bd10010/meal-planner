import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Refreshable;

import '../../data/providers.dart';
import '../../domain/recipes/recipe_names.dart';
import '../../domain/sharing/social.dart';

/// The Library's tabs (5d, D-301): other people's recipes, your own, and
/// your friends'.
enum LibraryTab { home, mine, friends }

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
/// Mine while signed out, where Home has nothing to show. A function, not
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

/// Home's "For you", and when it was fetched.
final forYouProvider =
    FutureProvider<({List<OtherRecipe> recipes, DateTime at})>(
      retry: _noRetry,
      (ref) async {
        final repo = ref.watch(socialRepositoryProvider);
        final now = ref.watch(clockProvider);
        if (repo == null) return (recipes: const <OtherRecipe>[], at: now());
        return (recipes: await repo.forYou(), at: now());
      },
    );

/// Friends' newest recipes, for the Friends tab.
final friendRecipesProvider = FutureProvider<List<OtherRecipe>>(
  retry: _noRetry,
  (ref) async =>
      await ref.watch(socialRepositoryProvider)?.fromFriends() ?? const [],
);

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

/// A recipe's likes as the server has them; null when it won't say (a
/// recipe you know only from a shared plan).
final recipeLikesProvider = FutureProvider.autoDispose
    .family<RecipeLikes?, String>(retry: _noRetry, (ref, id) async {
      final repo = ref.watch(socialRepositoryProvider);
      if (repo == null) return null;
      try {
        return await repo.likesOf(id);
      } on SocialException {
        return null;
      }
    });

/// Likes given or taken back since the lists were fetched, so every tile
/// shows them at once.
final likeChangesProvider =
    NotifierProvider<LikeChanges, Map<String, RecipeLikes>>(LikeChanges.new);

class LikeChanges extends Notifier<Map<String, RecipeLikes>> {
  @override
  Map<String, RecipeLikes> build() {
    // Another account has its own.
    ref.watch(socialRepositoryProvider);
    return const {};
  }

  void put(String recipeId, RecipeLikes likes) =>
      state = {...state, recipeId: likes};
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

/// Someone may have asked or accepted since: asked for again when Friends
/// or its panel opens and when the app comes back. What was there stays on
/// screen meanwhile.
void askFriendsAgain(WidgetRef ref) {
  if (!ref.exists(myFriendsProvider)) return;
  if (ref.read(myFriendsProvider).isLoading) return;
  ref.invalidate(myFriendsProvider);
}

/// Back in the app: requests are asked for again, and after ten minutes or
/// more Home and Friends too, when they're next looked at.
void refreshSocialIfOld(WidgetRef ref) {
  askFriendsAgain(ref);
  if (!ref.exists(forYouProvider)) return;
  final at = ref.read(forYouProvider).value?.at;
  final now = ref.read(clockProvider)();
  if (at != null && now.difference(at) < const Duration(minutes: 10)) return;
  ref
    ..invalidate(forYouProvider)
    ..invalidate(friendRecipesProvider);
}

/// Friendships changed: what depends on them is asked for again.
void refreshFriends(WidgetRef ref) {
  ref
    ..invalidate(myFriendsProvider)
    ..invalidate(friendRecipesProvider)
    ..invalidate(forYouProvider)
    ..invalidate(personPageProvider)
    ..invalidate(peopleSearchProvider);
}
