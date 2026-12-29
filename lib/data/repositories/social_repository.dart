import 'package:drift/drift.dart';

import '../../domain/sharing/recommend.dart';
import '../../domain/sharing/social.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import '../sync/sync_backend.dart';
import '../sync/sync_service.dart';

/// Why something with friends or their recipes didn't work, in words for
/// the person.
class SocialException implements Exception {
  const SocialException(this.message, {this.offline = false});
  final String message;

  /// The server couldn't be reached; the rest are its answers.
  final bool offline;

  @override
  String toString() => message;
}

/// Everyone's recipes, the ones picked for you, and when they were fetched.
typedef BrowsedRecipes = ({
  List<OtherRecipe> all,
  List<OtherRecipe> forYou,
  DateTime at,
});

/// Friends, and looking through other people's recipes (5d, D-301,
/// D-302). Everything here asks the server and needs to be online; only
/// a recipe you open, or save, is kept on the phone.
///
/// The server decides what you may see (`private.can_browse`). Nothing
/// about your taste is sent: [forYou] sorts here.
class SocialRepository {
  SocialRepository(
    this._db,
    this._backend,
    this._sync, {
    DateTime Function() now = DateTime.now,
  }) : _now = now;

  final AppDatabase _db;
  final SyncBackend _backend;
  final SyncService _sync;
  final DateTime Function() _now;

  // Recipes

  /// Everyone's recipes you may see, newest first ([BrowsedRecipes.all]),
  /// and the ones likeliest to please, which leaves out what you have.
  Future<BrowsedRecipes> browse() async {
    final all = _recipes(
      await _call('browse_recipes', {'p_friends': false, 'p_limit': 300}),
    );
    final now = _now();
    return (
      all: oncePerName(all),
      forYou: recommend(all, mine: await _taste(), now: now),
      at: now,
    );
  }

  /// Home: [browse]'s picks alone.
  Future<List<OtherRecipe>> forYou() async => (await browse()).forYou;

  /// Everyone's recipes with [query] in the name or an ingredient.
  Future<List<OtherRecipe>> searchRecipes(String query) async => oncePerName(
    _recipes(
      await _call('search_recipes', {'p_query': query.trim(), 'p_limit': 100}),
    ),
  );

  Future<PersonPage> personPage(String profileId) async => PersonPage.fromJson(
    _map(await _call('person_page', {'p_profile': profileId})),
  );

  /// Fetches the recipe [id] to this phone, so the recipe page (and Save
  /// to my recipes) can use it.
  Future<void> open(String id) async {
    final j = _map(await _call('open_recipe', {'p_recipe': id}));
    try {
      await _sync.applyBrowsed(
        _map(j['recipe']),
        j['owner_name'] as String? ?? '',
      );
    } on SyncOffline {
      throw _offline;
    } on SyncRejected catch (e) {
      throw SocialException(_words(e));
    }
  }

  /// The numbers on a recipe's page.
  Future<RecipeSocial> socialOf(String recipeId) async => RecipeSocial.fromJson(
    _map(await _call('recipe_social', {'p_recipe': recipeId})),
  );

  Future<RecipeLikes> like(String recipeId, {required bool on}) async =>
      RecipeLikes.fromJson(
        _map(await _call('like_recipe', {'p_recipe': recipeId, 'p_on': on})),
      );

  // Comments (5e, D-310)

  /// Oldest first.
  Future<List<SocialComment>> comments(String recipeId) async => [
    for (final c in _list(await _call('comments_of', {'p_recipe': recipeId})))
      SocialComment.fromJson(c),
  ];

  /// An id for a comment about to be sent. Trying again with the same one
  /// never says it twice.
  String newCommentId() => newId();

  Future<SocialComment> addComment(
    String recipeId,
    String body, {
    required String id,
  }) async => SocialComment.fromJson(
    _map(
      await _call('add_comment', {
        'p_id': id,
        'p_recipe': recipeId,
        'p_body': body,
      }),
    ),
  );

  Future<void> removeComment(String id) =>
      _call('remove_comment', {'p_id': id});

  /// Undoes your [removeComment].
  Future<void> restoreComment(String id) =>
      _call('restore_comment', {'p_id': id});

  // The bell

  Future<List<Activity>> activity() async => [
    for (final a in _list(await _call('my_activity', const {})))
      ?Activity.tryJson(a),
  ];

  /// How many lines of the bell are new.
  Future<int> activityCount() async =>
      (await _call('activity_count', const {}) as num?)?.toInt() ?? 0;

  /// The bell was looked at, up to its newest line's time.
  Future<void> markActivitySeen(DateTime until) =>
      _call('mark_activity_seen', {'p_until': until.toUtc().toIso8601String()});

  // People

  Future<MyFriends> myFriends() async =>
      MyFriends.fromJson(_map(await _call('my_friends', const {})));

  /// A new friend code; the old one stops working.
  Future<void> newCode() => _call('new_friend_code', const {});

  /// Changes your username; returns it as the server has it (D-305).
  Future<String> setUsername(String username) async =>
      '${await _call('set_username', {'p_username': username})}';

  /// People with [query] in their name or username ("@sam": usernames
  /// alone), private accounts too.
  Future<List<Person>> searchPeople(String query) async => [
    for (final p in _list(
      await _call('search_people', {'p_query': query.trim()}),
    ))
      Person.fromJson(p),
  ];

  /// Friends at once with whoever's [code] it is (D-301).
  Future<Person> addByCode(String code) =>
      _person('add_friend_by_code', {'p_code': code});

  /// Asks to be friends. If they had asked you, you're friends now.
  Future<Person> request(String profileId) =>
      _person('request_friend', {'p_profile': profileId});

  Future<Person> accept(String profileId) =>
      _person('accept_friend', {'p_profile': profileId});

  /// Unfriends, declines, or takes your request back.
  Future<Person> remove(String profileId) =>
      _person('remove_friend', {'p_profile': profileId});

  /// Private: only friends see your recipes, whatever each one says.
  Future<void> setPrivate(bool on) =>
      _call('set_account_private', {'p_private': on});

  // Inside

  /// Your own recipes, for [recommend].
  Future<List<TasteSource>> _taste() async {
    final recipes =
        await (_db.select(_db.recipes)..where(
              (r) =>
                  r.deletedAt.isNull() &
                  r.ownFoodId.isNull() &
                  r.ownerId.isInQuery(meQuery(_db)),
            ))
            .get();
    final tags = <String, Set<String>>{};
    final tagRows = await _db.select(_db.recipeTags).join([
      innerJoin(_db.tags, _db.tags.id.equalsExp(_db.recipeTags.tagId)),
    ]).get();
    for (final row in tagRows) {
      final t = row.readTable(_db.tags);
      (tags[row.readTable(_db.recipeTags).recipeId] ??= {}).add(
        tasteTag(t.kind.name, t.name),
      );
    }
    final ingredients = <String, Set<String>>{};
    final i = _db.recipeIngredients;
    final lines = await (_db.selectOnly(
      i,
    )..addColumns([i.recipeId, i.name])).get();
    for (final row in lines) {
      final recipe = row.read<String>(i.recipeId)!;
      final name = row.read<String>(i.name)!;
      (ingredients[recipe] ??= {}).add(tasteIngredient(name));
    }
    return [
      for (final r in recipes)
        TasteSource(
          title: r.title,
          isFavorite: r.isFavorite,
          rating: r.rating,
          timesCooked: r.timesCooked,
          tags: tags[r.id] ?? const {},
          ingredients: ingredients[r.id] ?? const {},
        ),
    ];
  }

  Future<Person> _person(String rpc, Map<String, Object?> params) async =>
      Person.fromJson(_map(await _call(rpc, params)));

  Future<Object?> _call(String rpc, Map<String, Object?> params) async {
    try {
      return await _backend.rpc(rpc, params);
    } on SyncOffline {
      throw _offline;
    } on SyncRejected catch (e) {
      throw SocialException(_words(e));
    }
  }

  static const _offline = SocialException("You're offline.", offline: true);

  static String _words(SyncRejected e) => switch (e.key) {
    'no_recipe' => "You can't see this recipe any more.",
    'no_person' => 'This person is gone.',
    'no_comment' => 'This comment is gone.',
    'bad_comment' => 'A comment can have up to 1,000 characters.',
    'no_friend_code' => 'Nobody has that friend code.',
    'username_taken' => 'Someone else has that one.',
    'bad_username' => 'Use 3 to 20 letters and numbers, a letter first.',
    'own_code' => "That's your own code. Send it to a friend.",
    _ => "Something went wrong (${e.key}). Try again.",
  };

  static List<OtherRecipe> _recipes(Object? json) => [
    for (final r in _list(json)) OtherRecipe.fromJson(r),
  ];

  static List<Map<String, Object?>> _list(Object? json) => [
    if (json is List)
      for (final e in json)
        if (e is Map) Map<String, Object?>.from(e),
  ];

  static Map<String, Object?> _map(Object? json) => json is Map
      ? Map<String, Object?>.from(json)
      : throw const SocialException(
          'The server gave an answer this app is too old for.',
        );
}
