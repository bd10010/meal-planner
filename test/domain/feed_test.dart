import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/sharing/feed.dart';
import 'package:meal_planner/domain/sharing/social.dart';

/// What Home shows, and in what order (5e, D-311 to D-313).
void main() {
  final now = DateTime(2027, 1, 20, 18);

  OtherRecipe recipe(
    String id, {
    String owner = 'jo',
    bool friend = false,
    int daysAgo = 0,
    int hour = 12,
    int week = 0,
  }) => OtherRecipe(
    id: id,
    ownerId: owner,
    ownerName: owner,
    title: id,
    fromFriend: friend,
    createdAt: DateTime(2027, 1, 20 - daysAgo, hour),
    weekLikes: week,
  );
  MadePost post(String id, {int daysAgo = 0, int hour = 12}) => MadePost(
    id: id,
    authorId: 'ben',
    authorName: 'Ben',
    recipeTitle: id,
    createdAt: DateTime(2027, 1, 20 - daysAgo, hour),
  );
  MaybeFriend maybe(String id) => MaybeFriend(
    person: Person(id: id, name: id),
  );

  List<String> feed({
    List<OtherRecipe> all = const [],
    List<OtherRecipe>? forYou,
    List<MadePost> posts = const [],
    List<MaybeFriend> people = const [],
    Set<String> hidden = const {},
  }) => [
    for (final item in buildFeed(
      all: all,
      forYou: forYou ?? all,
      posts: posts,
      people: people,
      hidden: hidden,
      now: now,
    ))
      switch (item) {
        FeedMade(:final post) => 'made ${post.id}',
        FeedAdded(:final recipes) =>
          'added ${recipes.map((r) => r.id).join('+')}',
        FeedSuggested(:final recipe) => 'maybe ${recipe.id}',
        FeedForYou(:final recipes) =>
          'for you ${recipes.map((r) => r.id).join('+')}',
        FeedPopular(:final recipes) =>
          'popular ${recipes.map((r) => r.id).join('+')}',
        FeedPeople(:final people) =>
          'people ${people.map((p) => p.person.id).join('+')}',
      },
  ];

  test('nothing there: nothing, and no empty rows', () {
    expect(feed(), isEmpty);
    expect(feed(people: [maybe('x')], hidden: {'x'}), isEmpty);
  });

  test('news by time, posts and recipes together, then suggestions', () {
    expect(
      feed(
        all: [
          recipe('new', owner: 'ben', friend: true, daysAgo: 1),
          recipe('jos'),
        ],
        posts: [post('p1', daysAgo: 2), post('p0')],
      ),
      ['made p0', 'added new', 'made p1', 'maybe jos'],
    );
  });

  test('three recipes of one person on one day are one post; two, another '
      "day's or another person's are their own", () {
    OtherRecipe bens(String id, int daysAgo, int hour) =>
        recipe(id, owner: 'ben', friend: true, daysAgo: daysAgo, hour: hour);
    expect(
      feed(
        all: [
          bens('a', 1, 9),
          bens('b', 1, 11),
          bens('c', 1, 10),
          bens('d', 2, 9),
          bens('e', 2, 8),
          recipe('f', owner: 'al', friend: true, daysAgo: 1, hour: 8),
        ],
        forYou: const [],
      ),
      ['added b+c+a', 'added f', 'added d', 'added e'],
    );
  });

  test("a friend's old recipe is no news, but may be suggested", () {
    final old = OtherRecipe(
      id: 'old',
      ownerId: 'ben',
      ownerName: 'Ben',
      title: 'old',
      fromFriend: true,
      createdAt: now.subtract(const Duration(days: feedNewsDays + 1)),
    );
    expect(feed(all: [old]), ['maybe old']);
  });

  test('the rows go between the posts, and a recipe shows once', () {
    final all = [
      for (var i = 0; i < 12; i++) recipe('r$i', week: i == 11 ? 3 : 0),
      recipe('hot', week: 9),
    ];
    final out = feed(
      all: all,
      forYou: [
        for (final r in all)
          if (r.id != 'hot') r,
      ],
      posts: [for (var i = 0; i < 9; i++) post('p$i', hour: 20 - i)],
      people: [maybe('x'), maybe('y')],
      hidden: {'x'},
    );
    expect(out.take(12), [
      'made p0',
      'made p1',
      'for you r0+r1+r2+r3+r4+r5',
      'made p2',
      'made p3',
      'made p4',
      'people y',
      'made p5',
      'made p6',
      'made p7',
      'popular hot+r11',
      'made p8',
    ]);
    final shown = [
      for (final line in out)
        if (!line.startsWith('made') && !line.startsWith('people'))
          ...line
              .replaceFirst(RegExp('^(for you|popular|maybe) '), '')
              .split('+'),
    ];
    expect(shown.toSet(), hasLength(shown.length));
    expect(shown, hasLength(13));
  });

  test('few posts: half the picks in the row, half to scroll through, and '
      'the other rows at the end', () {
    expect(
      feed(
        all: [for (var i = 0; i < 4; i++) recipe('r$i')],
        people: [maybe('x')],
      ),
      ['maybe r2', 'maybe r3', 'for you r0+r1', 'people x'],
    );
    // One or two are no row.
    expect(feed(all: [recipe('a'), recipe('b')]), ['maybe a', 'maybe b']);
  });

  test("the most liked are Popular's, though they'd be picked for you too", () {
    expect(
      feed(
        all: [
          recipe('hot', week: 2),
          for (var i = 0; i < 3; i++) recipe('r$i'),
        ],
      ),
      ['maybe r2', 'for you r0+r1', 'popular hot'],
    );
  });

  test('your own like alone makes nothing popular', () {
    OtherRecipe liked(String id, int week) => OtherRecipe(
      id: id,
      ownerId: 'jo',
      ownerName: 'jo',
      title: id,
      createdAt: now,
      weekLikes: week,
      likes: RecipeLikes(count: week, mine: true),
    );
    expect(popularThisWeek([liked('a', 1), liked('b', 2)]).map((r) => r.id), [
      'b',
    ]);
  });

  test('a long row stops at ten', () {
    final out = feed(all: [for (var i = 0; i < 40; i++) recipe('r$i')]);
    expect(
      out.singleWhere((l) => l.startsWith('for you')).split('+'),
      hasLength(feedRowLength),
    );
    expect(out, hasLength(31));
  });
}
