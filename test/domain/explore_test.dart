import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/sharing/browse_filter.dart';
import 'package:meal_planner/domain/sharing/explore.dart';
import 'package:meal_planner/domain/sharing/social.dart';
import 'package:meal_planner/features/library/social_format.dart';

/// Explore's sorting and cost (5e, D-311), and likes in words (D-310).
void main() {
  OtherRecipe recipe(
    String id, {
    int likes = 0,
    int views = 0,
    int? minutes,
    int? cents,
    int day = 1,
  }) => OtherRecipe(
    id: id,
    ownerId: 'ben',
    ownerName: 'Ben',
    title: id,
    createdAt: DateTime.utc(2027, 1, day),
    likes: RecipeLikes(count: likes),
    views: views,
    minutes: minutes,
    ownCents: cents,
  );
  List<String> order(List<OtherRecipe> recipes, ExploreSort sort) => [
    for (final r in sortRecipes(recipes, sort)) r.id,
  ];

  test('each way of sorting; what nobody knows comes last', () {
    final all = [
      recipe('a', likes: 1, views: 9, minutes: 30, cents: 300, day: 2),
      recipe('b', likes: 5, views: 2, day: 4),
      recipe('c', likes: 3, views: 4, minutes: 10, cents: 150, day: 3),
    ];
    expect(order(all, ExploreSort.forYou), ['a', 'b', 'c']);
    expect(order(all, ExploreSort.liked), ['b', 'c', 'a']);
    expect(order(all, ExploreSort.viewed), ['a', 'c', 'b']);
    expect(order(all, ExploreSort.newest), ['b', 'c', 'a']);
    expect(order(all, ExploreSort.cheapest), ['c', 'a', 'b']);
    expect(order(all, ExploreSort.quickest), ['c', 'a', 'b']);
  });

  test('the same goes by likes, then the newest, whatever came first', () {
    final all = [
      recipe('old', minutes: 20, day: 1),
      recipe('new', minutes: 20, day: 5),
      recipe('liked', minutes: 20, likes: 2),
    ];
    for (final some in [all, all.reversed.toList()]) {
      expect(order(some, ExploreSort.quickest), ['liked', 'new', 'old']);
      // Newest is only about when.
      expect(order(some, ExploreSort.newest).first, 'new');
    }
  });

  test("For you first, then the rest: also what you have already", () {
    final a = recipe('a'), b = recipe('b'), c = recipe('c');
    expect(
      [
        for (final r in forYouFirst([a, b, c], [c, a])) r.id,
      ],
      ['c', 'a', 'b'],
    );
  });

  test("cost: its owner's number, else the estimate from its lines; none "
      "when there's nothing to go by", () {
    OtherRecipe json(Map<String, Object?> j) => OtherRecipe.fromJson({
      'id': 'x',
      'owner_id': 'ben',
      'title': 'Chili',
      'servings': 2,
      ...j,
    });
    const beef = {'name': 'ground beef', 'quantity': 1, 'unit': 'lb'};
    expect(
      json({
        'cost_cents': 215,
        'lines': [beef],
      }).cost,
      (cents: 215, estimated: false),
    );
    final cost = json({
      'lines': [beef],
    }).cost!;
    expect(cost.estimated, isTrue);
    expect(cost.cents, greaterThan(100));
    expect(cost.cents % 10, 0); // As shown (D-082).
    // Half the servings, twice the cost of each.
    final one = json({
      'servings': 1,
      'lines': [beef],
    }).cost!;
    expect(one.cents, closeTo(cost.cents * 2, 10));
    expect(json(const {}).cost, isNull);
    expect(
      json({
        'lines': [
          {'name': 'salt'},
          'junk',
          {'quantity': 2},
        ],
      }).cost,
      isNull,
    );
  });

  test('the cost filter: at most this much; an unknown cost never matches', () {
    bool match(int max, OtherRecipe r) =>
        BrowseFilter(maxCents: max).matches(r, liked: false);
    expect(match(300, recipe('a', cents: 300)), isTrue);
    expect(match(300, recipe('a', cents: 301)), isFalse);
    expect(match(300, recipe('a')), isFalse);
    const some = BrowseFilter(maxCents: 300, maxMinutes: 20);
    expect(some.isEmpty, isFalse);
    expect(some.copyWith(likedOnly: true).maxCents, 300);
    expect(some.copyWith(maxCents: () => null).maxCents, isNull);
    expect(const BrowseFilter(maxCents: 300).isEmpty, isFalse);
  });

  test('likes in words: you, two friends by first name, the rest counted', () {
    String text(int count, {bool mine = false, List<String> by = const []}) =>
        likesText(RecipeLikes(count: count, mine: mine, friends: by));
    expect(text(0), '');
    expect(text(1), '1 person');
    expect(text(4), '4 people');
    expect(text(1, mine: true), 'You');
    expect(text(2, mine: true), 'You and 1 other');
    expect(text(1, by: ['Sam Lee']), 'Sam');
    expect(text(4, by: ['Sam Lee']), 'Sam and 3 others');
    expect(text(2, by: ['Sam Lee', 'Jo Park']), 'Sam and Jo');
    expect(
      text(6, mine: true, by: ['Sam Lee', 'Jo Park', 'Al Ek']),
      'You, Sam, Jo and 3 others',
    );
    // Taking yours back keeps the friends.
    const mine = RecipeLikes(count: 2, mine: true, friends: ['Sam Lee']);
    expect(likesText(mine.toggled), 'Sam');
    expect(mine.toggled.toggled, mine);
    expect(mine == const RecipeLikes(count: 2, mine: true), isFalse);
  });

  test('how long ago, and big numbers', () {
    final now = DateTime.utc(2027, 1, 20, 12);
    String ago(Duration d) => agoText(now.subtract(d), now, (_) => 'a date');
    expect(ago(const Duration(seconds: 59)), 'now');
    // The server's clock may be a little ahead.
    expect(ago(const Duration(minutes: -3)), 'now');
    expect(ago(const Duration(minutes: 5)), '5 min');
    expect(ago(const Duration(hours: 23)), '23 h');
    expect(ago(const Duration(days: 6)), '6 d');
    expect(ago(const Duration(days: 7)), 'a date');
    expect([999, 1000, 1240, 9960, 12400].map(shortCount), [
      '999',
      '1k',
      '1.2k',
      '10k',
      '12k',
    ]);
  });

  test("a line of the bell from a newer server isn't shown", () {
    expect(Activity.tryJson({'kind': 'poke', 'id': 'x'}), isNull);
    expect(Activity.tryJson(const {}), isNull);
  });
}
