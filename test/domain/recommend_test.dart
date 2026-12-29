import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/sharing/recommend.dart';
import 'package:meal_planner/domain/sharing/social.dart';

/// Home's "For you" (D-301, D-302).
void main() {
  final now = DateTime.utc(2027, 1, 8);

  OtherRecipe recipe(
    String title, {
    String owner = 'sam',
    Set<String> tags = const {},
    Set<String> ingredients = const {},
    int likes = 0,
    bool friend = false,
    int daysOld = 100,
  }) => OtherRecipe(
    id: '$owner-$title',
    ownerId: owner,
    ownerName: owner,
    title: title,
    fromFriend: friend,
    tags: tags,
    ingredients: ingredients,
    likes: RecipeLikes(count: likes),
    createdAt: now.subtract(Duration(days: daysOld)),
  );

  List<String> titles(
    List<OtherRecipe> recipes, [
    List<TasteSource> mine = const [],
  ]) => [for (final r in recommend(recipes, mine: mine, now: now)) r.title];

  const thai = {'cuisine:thai'}, italian = {'cuisine:italian'};

  test('what you like comes first: a favorite cuisine beats a cuisine you '
      'only have, and both beat one you rated 1 star', () {
    final others = [
      recipe('Pizza', owner: 'a', tags: italian),
      recipe('Tacos', owner: 'b', tags: {'cuisine:mexican'}),
      recipe('Pad thai', owner: 'c', tags: thai),
    ];
    expect(
      titles(others, const [
        TasteSource(title: 'Lasagna', tags: italian),
        TasteSource(title: 'Curry', tags: thai, isFavorite: true, rating: 5),
        TasteSource(title: 'Nachos', tags: {'cuisine:mexican'}, rating: 1),
      ]),
      ['Pad thai', 'Pizza', 'Tacos'],
    );
  });

  test("one like a recipe you rated 2 stars comes after one you've nothing "
      'like', () {
    expect(
      titles(
        [
          recipe('Tacos', owner: 'a', tags: {'cuisine:mexican'}, daysOld: 99),
          recipe('Pizza', owner: 'b', tags: italian),
        ],
        const [
          TasteSource(title: 'Nachos', tags: {'cuisine:mexican'}, rating: 2),
        ],
      ),
      ['Pizza', 'Tacos'],
    );
  });

  test('ingredients count too, and one everything has (salt) does not', () {
    final others = [
      recipe('Plain rice', owner: 'a', ingredients: {'salt', 'rice'}),
      recipe('Hummus', owner: 'b', ingredients: {'salt', 'chickpeas'}),
    ];
    expect(
      titles(others, const [
        TasteSource(title: 'Falafel', ingredients: {'salt', 'chickpeas'}),
      ]),
      ['Hummus', 'Plain rice'],
    );
  });

  test('with no recipes of your own: likes, then friends, then new', () {
    expect(
      titles([
        recipe('Old', owner: 'a'),
        recipe('New', owner: 'b', daysOld: 1),
        recipe("A friend's", owner: 'c', friend: true, daysOld: 1),
        recipe('Liked', owner: 'd', likes: 9, daysOld: 1),
      ]),
      ['Liked', "A friend's", 'New', 'Old'],
    );
  });

  test('one you have by name already is left out, however it is written', () {
    expect(
      titles(
        [recipe('Mum’s  Chili'), recipe('Tacos')],
        const [TasteSource(title: "mum's chili")],
      ),
      ['Tacos'],
    );
  });

  test("one person's many recipes are spread out, and nothing is lost", () {
    final others = [
      for (var i = 0; i < 6; i++) recipe('S$i', likes: 3),
      recipe('B', owner: 'bo', likes: 2),
      recipe('C', owner: 'cy', likes: 2),
    ];
    final out = titles(others);
    expect(out, hasLength(8));
    expect(out.toSet(), hasLength(8));
    expect(out.take(4), containsAll(['B', 'C']));
    // The same order, whatever order the server sent.
    expect(titles([...others.reversed]), out);
  });

  test('nothing to recommend, and odd numbers, are fine', () {
    expect(titles(const []), isEmpty);
    // A phone with its clock ahead: "made tomorrow".
    expect(titles([recipe('Soup', daysOld: -1)]), ['Soup']);
  });

  test(
    'a tile reads what the server sends, and skips what it does not know',
    () {
      final r = OtherRecipe.fromJson({
        'id': 'r1',
        'owner_id': 'sam',
        'owner_name': ' Sam Lee ',
        'friend': true,
        'title': 'Tacos',
        'cover': 'u/1.jpg',
        'total_minutes': null,
        'prep_minutes': 10,
        'cook_minutes': 20,
        'tags': [
          {'name': 'Mexican', 'kind': 'cuisine'},
          {'kind': 'method'},
          7,
        ],
        'ingredients': ['Beef ', '', null],
        'created_at': '2027-01-01T10:00:00+00:00',
        'likes': 4,
        'liked': true,
      });
      expect(
        (r.ownerName, r.minutes, r.cuisine, r.fromFriend),
        ('Sam Lee', 30, 'Mexican', true),
      );
      expect(r.tags, {'cuisine:mexican'});
      expect(r.ingredients, {'beef'});
      expect(r.likes, const RecipeLikes(count: 4, mine: true));
      expect(r.likes.toggled, const RecipeLikes(count: 3));

      final bare = OtherRecipe.fromJson({'id': 'r', 'owner_id': 'o'});
      expect((bare.minutes, bare.title), (null, ''));
      expect(bare.tags, isEmpty);
    },
  );
}
