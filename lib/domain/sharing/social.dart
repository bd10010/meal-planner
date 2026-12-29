/// Friends and other people's recipes, as the server's functions tell
/// them (5d, D-301, D-302). None of it is kept in the phone's database.
library;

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
  List<Person> get asked => _with(FriendStatus.sent);
}

/// How many people like a recipe, and whether you do.
class RecipeLikes {
  const RecipeLikes({this.count = 0, this.mine = false});

  factory RecipeLikes.fromJson(Map<String, Object?> j) => RecipeLikes(
    count: (j['likes'] as num?)?.toInt() ?? 0,
    mine: j['liked'] == true,
  );

  final int count;
  final bool mine;

  /// As it will be once you tap the heart.
  RecipeLikes get toggled =>
      RecipeLikes(count: mine ? count - 1 : count + 1, mine: !mine);

  @override
  bool operator ==(Object other) =>
      other is RecipeLikes && other.count == count && other.mine == mine;

  @override
  int get hashCode => Object.hash(count, mine);
}

/// Someone else's recipe as a tile (or yours, as others see it).
class OtherRecipe {
  const OtherRecipe({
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
      createdAt:
          DateTime.tryParse(j['created_at'] as String? ?? '') ??
          DateTime.utc(2000),
      likes: RecipeLikes.fromJson(j),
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

/// What the server sent as a list of objects; anything else is left out.
List<Map<String, Object?>> _maps(Object? list) => [
  if (list is List)
    for (final e in list)
      if (e is Map) Map<String, Object?>.from(e),
];
