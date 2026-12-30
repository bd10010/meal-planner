/// Friends and other people's recipes, as the server's functions tell
/// them (5d, D-301, D-302). None of it is kept in the phone's database.
library;

import '../nutrition/display.dart';
import '../nutrition/estimate.dart';
import '../planner/day.dart';
import '../recipes/recipe_draft.dart';
import '../recipes/recipe_enums.dart';
import '../recipes/recipe_names.dart';

/// What someone is to you.
enum FriendStatus {
  me,
  friend,

  /// You asked them; they haven't answered.
  sent,

  /// They asked you.
  received,
  none;

  static FriendStatus byName(Object? name) =>
      values.where((s) => s.name == name).firstOrNull ?? none;
}

/// Someone who uses the app.
class Person {
  const Person({
    required this.id,
    required this.name,
    this.username,
    this.isPrivate = false,
    this.status = FriendStatus.none,
  });

  factory Person.fromJson(Map<String, Object?> j) => Person(
    id: j['id']! as String,
    name: (j['name'] as String? ?? '').trim(),
    username: j['username'] as String?,
    isPrivate: j['is_private'] == true,
    status: FriendStatus.byName(j['status']),
  );

  final String id;
  final String name;

  /// Nobody else has it (D-305); without the @.
  final String? username;

  /// Only their friends see their recipes.
  final bool isPrivate;
  final FriendStatus status;

  /// Whether you can look at their recipes.
  bool get canLook =>
      !isPrivate || status == FriendStatus.friend || status == FriendStatus.me;

  /// Whether typing [typed] in the search finds them, as the server does
  /// it: by name or username, "@sam" by username alone.
  bool matches(String typed) {
    final text = typed.trim().toLowerCase();
    final words = searchWords(text);
    if (words.isEmpty) return false;
    return (username?.contains(words) ?? false) ||
        (!text.startsWith('@') && name.toLowerCase().contains(words));
  }
}

/// What's searched for when [typed] is: without the @ of a username.
String searchWords(String typed) =>
    typed.trim().replaceFirst(RegExp('^@+'), '').trim();

/// The longest a username can be.
const usernameLength = 20;

/// What the username box shows for what was typed or pasted: small
/// letters, digits and _, at most [usernameLength].
String typedUsername(String text) {
  final kept = text.toLowerCase().replaceAll(RegExp('[^a-z0-9_]'), '');
  return kept.length > usernameLength
      ? kept.substring(0, usernameLength)
      : kept;
}

/// Why [username] (as [typedUsername] leaves it) can't be one, or null.
/// The server has the same rule (`20261229230000_usernames.sql`).
String? usernameProblem(String username) {
  if (!RegExp('^[a-z]').hasMatch(username)) return 'Start with a letter.';
  if (username.length < 3) return 'Use 3 letters or more.';
  return null;
}

/// Your friend code, username and account's switch, and everyone you're friends
/// with or have a request with, by name.
class MyFriends {
  const MyFriends({
    required this.code,
    this.username,
    required this.isPrivate,
    required this.people,
  });

  factory MyFriends.fromJson(Map<String, Object?> j) => MyFriends(
    code: j['code'] as String? ?? '',
    username: j['username'] as String?,
    isPrivate: j['is_private'] == true,
    people: [for (final p in _maps(j['people'])) Person.fromJson(p)],
  );

  final String code;

  /// Yours, without the @.
  final String? username;
  final bool isPrivate;
  final List<Person> people;

  List<Person> _with(FriendStatus s) => [
    for (final p in people)
      if (p.status == s) p,
  ];

  List<Person> get friends => _with(FriendStatus.friend);
  List<Person> get requests => _with(FriendStatus.received);
}

/// How many people like a recipe, whether you do, and which of your
/// friends (D-310).
class RecipeLikes {
  const RecipeLikes({
    this.count = 0,
    this.mine = false,
    this.friends = const [],
  });

  factory RecipeLikes.fromJson(Map<String, Object?> j) => RecipeLikes(
    count: _count(j['likes']),
    mine: j['liked'] == true,
    friends: [
      for (final f in _maps(j['liked_by']))
        if (f['name'] case final String name when name.trim().isNotEmpty)
          name.trim(),
    ],
  );

  final int count;
  final bool mine;

  /// The latest few friends' names. Anyone else is only counted.
  final List<String> friends;

  /// As it will be once you tap the heart.
  RecipeLikes get toggled => RecipeLikes(
    count: mine ? count - 1 : count + 1,
    mine: !mine,
    friends: friends,
  );

  @override
  bool operator ==(Object other) =>
      other is RecipeLikes &&
      other.count == count &&
      other.mine == mine &&
      other.friends.join('\n') == friends.join('\n');

  @override
  int get hashCode => Object.hash(count, mine, friends.join('\n'));
}

/// The numbers on a recipe's page.
class RecipeSocial {
  const RecipeSocial({required this.likes, this.comments = 0, this.views = 0});

  factory RecipeSocial.fromJson(Map<String, Object?> j) => RecipeSocial(
    likes: RecipeLikes.fromJson(j),
    comments: _count(j['comments']),
    views: _count(j['views']),
  );

  final RecipeLikes likes;
  final int comments;

  /// How many people opened it, each once, never its owner.
  final int views;
}

/// Where likes and comments are: a recipe, or someone's "I made this" post.
typedef SocialPlace = ({String id, bool isPost});

/// "I made this" (5e, D-312): something a friend, or you, chose to share.
class MadePost {
  const MadePost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.recipeTitle,
    required this.createdAt,
    this.mine = false,
    this.recipeId,
    this.recipe,
    this.text = '',
    this.photos = const [],
    this.likes = const RecipeLikes(),
    this.comments = 0,
  });

  factory MadePost.fromJson(Map<String, Object?> j) => MadePost(
    id: j['id']! as String,
    authorId: j['author_id']! as String,
    authorName: (j['author_name'] as String? ?? '').trim(),
    mine: j['mine'] == true,
    recipeTitle: j['recipe_title'] as String? ?? '',
    recipeId: j['recipe_id'] as String?,
    recipe: switch (j['recipe']) {
      final Map r => OtherRecipe.fromJson(Map<String, Object?>.from(r)),
      _ => null,
    },
    text: (j['text'] as String? ?? '').trim(),
    photos: [...(j['photos'] as List? ?? const []).cast<String>()],
    createdAt: _time(j['created_at']),
    likes: RecipeLikes.fromJson(j),
    comments: _count(j['comments']),
  );

  final String id;
  final String authorId;
  final String authorName;
  final bool mine;

  /// What was made, as its author has it: there even when you can't open
  /// the recipe.
  final String recipeTitle;

  /// The recipe, when you can open it.
  final String? recipeId;

  /// It as others see it; null too for an Only me recipe of your own.
  final OtherRecipe? recipe;
  final String text;

  /// The post's own photos in the bucket, in the order they're shown.
  final List<String> photos;
  final DateTime createdAt;
  final RecipeLikes likes;
  final int comments;

  SocialPlace get place => (id: id, isPost: true);
}

/// Someone you may know (5e, D-313).
class MaybeFriend {
  const MaybeFriend({
    required this.person,
    this.inCommon = 0,
    this.recipes = 0,
  });

  factory MaybeFriend.fromJson(Map<String, Object?> j) => MaybeFriend(
    person: Person.fromJson(j),
    inCommon: _count(j['friends_in_common']),
    recipes: _count(j['recipes']),
  );

  final Person person;

  /// How many friends you share; never who.
  final int inCommon;

  /// How many of their recipes you can see.
  final int recipes;
}

/// The most a comment holds: the server's rule too (`social_comments`). A
/// post's text as well.
const maxCommentLength = 1000;

/// The most photos a post has (D-360): the server's rule too (`add_post`).
const maxPostPhotos = 10;

/// A comment others can see. (The recipe page's own notes, `Comments` in
/// the phone's database, are never sent.)
class SocialComment {
  const SocialComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAt,
    this.mine = false,
    this.canDelete = false,
  });

  factory SocialComment.fromJson(Map<String, Object?> j) => SocialComment(
    id: j['id']! as String,
    authorId: j['author_id']! as String,
    authorName: (j['author_name'] as String? ?? '').trim(),
    body: j['body'] as String? ?? '',
    createdAt: _time(j['created_at']),
    mine: j['mine'] == true,
    canDelete: j['can_delete'] == true,
  );

  final String id;
  final String authorId;
  final String authorName;
  final String body;
  final DateTime createdAt;
  final bool mine;

  /// Yours, or on a recipe of yours.
  final bool canDelete;
}

/// A friend asks you onto their shared plan (5h, D-345).
class PlanInvite {
  const PlanInvite({
    required this.id,
    required this.fromId,
    required this.fromName,
    required this.planName,
    required this.start,
    required this.end,
  });

  factory PlanInvite.fromJson(Map<String, Object?> j) {
    final person = _map(j['person']), plan = _map(j['plan']);
    return PlanInvite(
      id: j['id']! as String,
      fromId: person['id']! as String,
      fromName: (person['name'] as String? ?? '').trim(),
      planName: plan['name'] as String? ?? '',
      start: Day.parse(plan['start_day']! as String),
      end: Day.parse(plan['end_day']! as String),
    );
  }

  final String id;
  final String fromId;
  final String fromName;
  final String planName;
  final Day start;
  final Day end;
}

/// What a line of the bell is about.
enum ActivityKind {
  /// On a recipe of yours, or after yours on someone else's.
  comment,

  /// Everyone who likes one of your recipes, in one line.
  likes,

  /// Someone asks to be friends.
  request,

  /// They said yes, or typed your code.
  friends,

  /// A friend shared that they made one of your recipes (D-312).
  made,

  /// A friend asks you onto a shared plan (D-345). Gone once answered.
  invite,
}

/// One line of the bell.
class Activity {
  const Activity({
    required this.kind,
    required this.id,
    required this.at,
    this.isNew = false,
    this.personId,
    this.personName = '',
    this.recipeId,
    this.recipeTitle = '',
    this.recipeCover,
    this.recipeMine = false,
    this.postId,
    this.planName = '',
    this.text = '',
    this.likes = const RecipeLikes(),
  });

  /// Null for a kind a newer server knows and this app doesn't.
  static Activity? tryJson(Map<String, Object?> j) {
    final kind = ActivityKind.values.asNameMap()[j['kind']];
    final id = j['id'];
    if (kind == null || id is! String) return null;
    final person = _map(j['person']), post = _map(j['post']);
    // About a post: what was made stands in for the recipe.
    final recipe = post.isEmpty ? _map(j['recipe']) : post;
    return Activity(
      kind: kind,
      id: id,
      at: _time(j['at']),
      isNew: j['new'] == true,
      personId: person['id'] as String?,
      personName: (person['name'] as String? ?? '').trim(),
      postId: post['id'] as String?,
      recipeId: post.isEmpty ? recipe['id'] as String? : null,
      recipeTitle: recipe['title'] as String? ?? '',
      recipeCover: (post.isEmpty ? recipe['cover'] : post['photo']) as String?,
      recipeMine: recipe['mine'] == true,
      planName: _map(j['plan'])['name'] as String? ?? '',
      text: j['text'] as String? ?? '',
      likes: RecipeLikes.fromJson(_map(j['likes'])),
    );
  }

  final ActivityKind kind;
  final String id;
  final DateTime at;

  /// Not looked at yet.
  final bool isNew;
  final String? personId;
  final String personName;
  final String? recipeId;
  final String recipeTitle;
  final String? recipeCover;

  /// The recipe is yours; or the post, when it's about one.
  final bool recipeMine;

  /// The post it's about, instead of a recipe.
  final String? postId;

  /// The shared plan of an invite.
  final String planName;

  /// The start of a comment.
  final String text;
  final RecipeLikes likes;
}

/// Someone else's recipe as a tile (or yours, as others see it).
class OtherRecipe {
  OtherRecipe({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.title,
    required this.createdAt,
    this.fromFriend = false,
    this.cover,
    this.minutes,
    this.cuisine,
    this.tags = const {},
    this.tagNames = const {},
    this.ingredients = const {},
    this.likes = const RecipeLikes(),
    this.comments = 0,
    this.views = 0,
    this.weekLikes = 0,
    this.servings = 1,
    this.ownCents,
    this.lines = const [],
  });

  factory OtherRecipe.fromJson(Map<String, Object?> j) {
    int? minutes(String key) => (j[key] as num?)?.toInt();
    final prep = minutes('prep_minutes'), cook = minutes('cook_minutes');
    String? cuisine;
    final tags = <String>{};
    final tagNames = <TagKind, Set<String>>{};
    for (final t in _maps(j['tags'])) {
      final name = t['name'];
      if (name is! String || name.trim().isEmpty) continue;
      if (t['kind'] == TagKind.cuisine.name) cuisine ??= name;
      if (TagKind.values.asNameMap()['${t['kind']}'] case final kind?) {
        (tagNames[kind] ??= {}).add(name.trim());
      }
      tags.add(tasteTag('${t['kind']}', name));
    }
    return OtherRecipe(
      id: j['id']! as String,
      ownerId: j['owner_id']! as String,
      ownerName: (j['owner_name'] as String? ?? '').trim(),
      fromFriend: j['friend'] == true,
      title: j['title'] as String? ?? '',
      cover: j['cover'] as String?,
      minutes:
          minutes('total_minutes') ??
          (prep == null && cook == null ? null : (prep ?? 0) + (cook ?? 0)),
      cuisine: cuisine,
      tags: tags,
      tagNames: tagNames,
      ingredients: {
        if (j['ingredients'] case final List names)
          for (final n in names)
            if (n is String && n.trim().isNotEmpty) tasteIngredient(n),
      },
      createdAt: _time(j['created_at']),
      likes: RecipeLikes.fromJson(j),
      comments: _count(j['comments']),
      views: _count(j['views']),
      weekLikes: _count(j['week_likes']),
      servings: minutes('servings') ?? 1,
      ownCents: minutes('cost_cents'),
      lines: [
        for (final l in _maps(j['lines']))
          if (l['name'] case final String name)
            IngredientDraft(
              id: '',
              rawText: name,
              name: name,
              quantity: (l['quantity'] as num?)?.toDouble(),
              quantityMax: (l['quantityMax'] as num?)?.toDouble(),
              unit: l['unit'] as String?,
              note: l['note'] as String?,
              optional: l['optional'] == true,
            ),
      ],
    );
  }

  final String id;
  final String ownerId;
  final String ownerName;
  final bool fromFriend;
  final String title;

  /// Its photo's path in the bucket.
  final String? cover;
  final int? minutes;
  final String? cuisine;

  /// For [recommend]: [tasteTag]s and [tasteIngredient]s.
  final Set<String> tags;
  final Set<String> ingredients;

  /// The tags as their owner wrote them, to pick from.
  final Map<TagKind, Set<String>> tagNames;
  final DateTime createdAt;
  final RecipeLikes likes;
  final int comments;

  /// How many people opened it, each once.
  final int views;

  RecipeSocial get social =>
      RecipeSocial(likes: likes, comments: comments, views: views);

  /// Likes given in the last seven days.
  final int weekLikes;
  final int servings;

  /// What its owner typed in as the cost per serving, in cents.
  final int? ownCents;

  /// Names and amounts, for [cost].
  final List<IngredientDraft> lines;

  /// The cost per serving in cents, as on the recipe's own page: its
  /// owner's number, else the estimate to 10 cents (D-082); null when
  /// neither is known. Worked out when first asked for.
  late final ({int cents, bool estimated})? cost = switch (ownCents) {
    final c? => (cents: c, estimated: false),
    null => switch (estimateRecipe(lines, servings).cents) {
      final c when c > 0 => (cents: roundCents(c), estimated: true),
      _ => null,
    },
  };
}

/// Someone's page.
class PersonPage {
  const PersonPage({required this.person, required this.all});

  factory PersonPage.fromJson(Map<String, Object?> j) => PersonPage(
    person: Person.fromJson(j),
    all: [for (final r in _maps(j['recipes'])) OtherRecipe.fromJson(r)],
  );

  final Person person;

  /// Every one, two versions of a dish with one name too: a filter looks
  /// through these, so it finds the version that matches.
  final List<OtherRecipe> all;

  /// As tiles.
  List<OtherRecipe> get recipes => oncePerName(all);
}

/// One tile per name and person, the first: versions of a dish may share
/// a name (D-230), and someone's second phone may have sent the same
/// sample recipes again.
List<OtherRecipe> oncePerName(List<OtherRecipe> recipes) {
  final seen = <(String, String)>{};
  return [
    for (final r in recipes)
      if (seen.add((r.ownerId, recipeNameKey(r.title)))) r,
  ];
}

/// A tag, and an ingredient, as [recommend] compares them.
String tasteTag(String kind, String name) =>
    '$kind:${name.trim().toLowerCase()}';
String tasteIngredient(String name) => name.trim().toLowerCase();

int _count(Object? n) => (n as num?)?.toInt() ?? 0;

DateTime _time(Object? at) =>
    DateTime.tryParse(at as String? ?? '') ?? DateTime.utc(2000);

Map<String, Object?> _map(Object? json) =>
    json is Map ? Map<String, Object?>.from(json) : const {};

/// What the server sent as a list of objects; anything else is left out.
List<Map<String, Object?>> _maps(Object? list) => [
  if (list is List)
    for (final e in list)
      if (e is Map) Map<String, Object?>.from(e),
];
