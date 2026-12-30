import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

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

/// The bell's lines, newest first. [newest]: the latest time in the
/// server's answer, a kind of line this app doesn't know included, so
/// looking at them all brings the number to 0.
typedef BellPage = ({List<Activity> lines, DateTime? newest, bool anyNew});

/// A photo for a post: what's in the file, and ".jpg" and the like.
typedef PostPhoto = ({Uint8List bytes, String extension});

/// An "I made this" post being written. Sending it again after a lost
/// answer uses the same id and photos, so it's never there twice.
class PostDraft {
  PostDraft() : id = newId();

  final String id;

  /// The photos that went up for it, and where each is in the bucket.
  final _sent = <PostPhoto, String>{};

  /// Whether the server may have it already.
  bool _maybeSent = false;
}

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

  /// Views, likes and comments of your own recipes, by recipe id. The Only
  /// me ones aren't in it.
  Future<Map<String, RecipeSocial>> mySocial() async {
    final me = await meQuery(_db).getSingleOrNull();
    if (me == null) return const {};
    final page = await personPage(me.read(_db.profiles.id)!);
    return {for (final r in page.all) r.id: r.social};
  }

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

  // Posts (5e, D-312)

  bool _tidied = false;

  /// Yours and your friends', newest first.
  Future<List<MadePost>> posts() async {
    final out = [
      for (final p in _list(await _call('friend_posts', const {})))
        MadePost.fromJson(p),
    ];
    if (!_tidied) {
      _tidied = true;
      unawaited(_forgetRemovedPosts());
    }
    return out;
  }

  /// [profileId]'s, newest first: only a friend's, or your own (D-395).
  Future<List<MadePost>> personPosts(String profileId) async => [
    for (final p in _list(
      await _call('person_posts', {'p_profile': profileId}),
    ))
      MadePost.fromJson(p),
  ];

  Future<MadePost> openPost(String id) async =>
      MadePost.fromJson(_map(await _call('open_post', {'p_post': id})));

  /// Shows your friends that you made [recipeId]. A saved copy's post leads
  /// to the recipe it was copied from, while you can open that one.
  /// [photos]: at most [maxPostPhotos], in the order they're shown.
  Future<MadePost> sendPost(
    PostDraft draft, {
    required String recipeId,
    String text = '',
    List<PostPhoto> photos = const [],
  }) async {
    final recipe = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(recipeId))).getSingleOrNull();
    if (recipe == null) throw const SocialException('This recipe is gone.');
    try {
      await _dropPhotos(draft, keep: photos);
      if (photos.any((p) => !draft._sent.containsKey(p))) {
        final folder = await _myUserId();
        if (folder == null) {
          throw const SocialException('Sign in to send photos.');
        }
        // Side by side, and all of them awaited even when one fails, so
        // [draft] knows every photo that did go up.
        await Future.wait([
          for (final (i, p) in photos.indexed)
            if (!draft._sent.containsKey(p))
              _sendPhoto(
                draft,
                p,
                folder,
                number: photos.length > 1 ? i + 1 : null,
              ),
        ]);
      }
    } on SyncOffline {
      throw _offline;
    } on SyncRejected {
      throw const SocialException('Something went wrong. Try again.');
    }
    draft._maybeSent = true;
    try {
      return MadePost.fromJson(
        _map(
          await _call('add_post', {
            'p_id': draft.id,
            'p_title': recipe.title,
            'p_recipe': recipeId,
            'p_original': recipe.copiedFrom,
            'p_text': text.trim(),
            'p_photos': [for (final p in photos) draft._sent[p]!],
          }),
        ),
      );
    } on SocialException catch (e) {
      if (!e.offline) draft._maybeSent = false;
      rethrow;
    }
  }

  /// [number]: which of several it is, to say so.
  Future<void> _sendPhoto(
    PostDraft draft,
    PostPhoto photo,
    String folder, {
    int? number,
  }) async {
    final remote = '$folder/${newId()}${photo.extension}';
    try {
      await _backend.uploadPhoto(
        remote,
        photo.bytes,
        contentType: SyncService.photoContentType(remote),
      );
    } on SyncRejected {
      throw SocialException(
        "${number == null ? 'This photo' : 'Photo $number'} can't be sent. "
        'Try another.',
      );
    }
    draft._sent[photo] = remote;
  }

  /// [draft] wasn't posted after all: what went up for it goes again.
  Future<void> dropPost(PostDraft draft) async {
    try {
      if (draft._maybeSent) {
        // Usually it never got there, which is the server's "no".
        await removePost(draft.id).catchError(
          (Object _) {},
          test: (e) => e is SocialException && !e.offline,
        );
      }
      await _dropPhotos(draft);
    } on Object catch (e) {
      debugPrint("Post: its photos couldn't be removed: $e");
    }
  }

  /// Takes the photos that went up for [draft] away again, except [keep].
  Future<void> _dropPhotos(
    PostDraft draft, {
    List<PostPhoto> keep = const [],
  }) async {
    final gone = {
      for (final MapEntry(:key, :value) in draft._sent.entries)
        if (!keep.contains(key)) key: value,
    };
    if (gone.isEmpty) return;
    await _backend.deletePhotos([...gone.values]);
    gone.keys.forEach(draft._sent.remove);
  }

  Future<void> removePost(String id) => _call('remove_post', {'p_id': id});

  /// Undoes [removePost].
  Future<void> restorePost(String id) => _call('restore_post', {'p_id': id});

  Future<RecipeLikes> likePost(String id, {required bool on}) async =>
      RecipeLikes.fromJson(
        _map(await _call('like_post', {'p_post': id, 'p_on': on})),
      );

  /// Posts you took away, once Undo is long past: their photos go from the
  /// bucket, then the posts themselves.
  Future<void> _forgetRemovedPosts() async {
    try {
      final gone = _list(await _call('removed_posts', const {}));
      if (gone.isEmpty) return;
      final photos = [
        for (final p in gone)
          ...(p['photos'] as List? ?? const []).cast<String>(),
      ];
      if (photos.isNotEmpty) await _backend.deletePhotos(photos);
      await _call('forget_posts', {
        'p_ids': [for (final p in gone) p['id']],
      });
    } on Object catch (e) {
      // The next start tries again.
      debugPrint('Posts: removed ones not cleared away: $e');
    }
  }

  // Comments (5e, D-310), on a recipe or a post

  static Map<String, Object?> _at(SocialPlace place) => {
    place.isPost ? 'p_post' : 'p_recipe': place.id,
  };

  /// Oldest first.
  Future<List<SocialComment>> comments(SocialPlace place) async => [
    for (final c in _list(await _call('comments_of', _at(place))))
      SocialComment.fromJson(c),
  ];

  /// An id for a comment about to be sent. Trying again with the same one
  /// never says it twice.
  String newCommentId() => newId();

  Future<SocialComment> addComment(
    SocialPlace place,
    String body, {
    required String id,
  }) async => SocialComment.fromJson(
    _map(
      await _call('add_comment', {'p_id': id, ..._at(place), 'p_body': body}),
    ),
  );

  Future<void> removeComment(String id) =>
      _call('remove_comment', {'p_id': id});

  /// Undoes your [removeComment].
  Future<void> restoreComment(String id) =>
      _call('restore_comment', {'p_id': id});

  // The bell

  Future<BellPage> activity() async {
    final all = _list(await _call('my_activity', const {}));
    return (
      lines: [for (final a in all) ?Activity.tryJson(a)],
      newest: DateTime.tryParse('${all.firstOrNull?['at']}'),
      anyNew: all.any((a) => a['new'] == true),
    );
  }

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

  /// Friends of friends first, then people with recipes to see (D-313).
  Future<List<MaybeFriend>> peopleYouMayKnow() async => [
    for (final p in _list(await _call('people_you_may_know', const {})))
      MaybeFriend.fromJson(p),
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

  Future<String?> _myUserId() async => (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).userId;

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
    'no_post' => 'This post is gone.',
    'bad_post' => 'A post can have up to 1,000 characters.',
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
