import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/sharing/browse_filter.dart';
import 'package:meal_planner/domain/sharing/social.dart';

/// Sifting through someone's recipes on their page (D-306).
void main() {
  Map<String, Object?> json(
    String title, {
    int? total,
    int? prep,
    int? cook,
    List<(String, String)> tags = const [],
    List<String> ingredients = const [],
  }) => {
    'id': title,
    'owner_id': 'ben',
    'title': title,
    'total_minutes': total,
    'prep_minutes': prep,
    'cook_minutes': cook,
    'tags': [
      for (final (kind, name) in tags) {'kind': kind, 'name': name},
    ],
    'ingredients': ingredients,
  };
  OtherRecipe recipe(Map<String, Object?> j) => OtherRecipe.fromJson(j);
  bool match(BrowseFilter f, OtherRecipe r, {bool liked = false}) =>
      f.matches(r, liked: liked);

  final chili = recipe(
    json(
      'Chili',
      prep: 10,
      cook: 20,
      tags: [('cuisine', 'Mexican'), ('method', 'Stovetop')],
      ingredients: ['Ground Beef'],
    ),
  );

  test('nothing picked: everything', () {
    expect(const BrowseFilter().isEmpty, isTrue);
    expect(const BrowseFilter(search: '  ').isEmpty, isTrue);
    expect(match(const BrowseFilter(search: '  '), chili), isTrue);
  });

  test('search: part of the name or of an ingredient, any capitals', () {
    expect(match(const BrowseFilter(search: ' HIL '), chili), isTrue);
    expect(match(const BrowseFilter(search: 'beef'), chili), isTrue);
    expect(match(const BrowseFilter(search: 'tofu'), chili), isFalse);
  });

  test('time: at most this long; an unknown time never matches', () {
    expect(match(const BrowseFilter(maxMinutes: 30), chili), isTrue);
    expect(match(const BrowseFilter(maxMinutes: 29), chili), isFalse);
    expect(
      match(const BrowseFilter(maxMinutes: 90), recipe(json('Tacos'))),
      isFalse,
    );
  });

  test('tags: one of each kind picked', () {
    final mexican = tasteTag('cuisine', 'Mexican');
    final thai = tasteTag('cuisine', 'Thai');
    final oven = tasteTag('method', 'Oven');
    final f = const BrowseFilter().toggleTag(TagKind.cuisine, thai);
    expect(match(f, chili), isFalse);
    final both = f.toggleTag(TagKind.cuisine, mexican);
    expect(match(both, chili), isTrue);
    expect(match(both.toggleTag(TagKind.method, oven), chili), isFalse);
    final none = both
        .toggleTag(TagKind.cuisine, mexican)
        .toggleTag(TagKind.cuisine, thai);
    expect(none.isEmpty, isTrue);
    expect(match(none, chili), isTrue);
  });

  test('liked: as it is now, whatever the page was fetched with', () {
    const f = BrowseFilter(likedOnly: true);
    expect(f.isEmpty, isFalse);
    expect(match(f, chili), isFalse);
    expect(match(f, chili, liked: true), isTrue);
  });

  test('the tags to pick from: the ones these recipes have, once, by name', () {
    final others = [
      chili,
      recipe(json('Pad thai', tags: [('cuisine', 'Thai')])),
      recipe(json('Tacos', tags: [('cuisine', 'mexican '), ('odd', 'X')])),
    ];
    final cuisines = tagChoices(others, TagKind.cuisine);
    expect(cuisines.map((c) => c.key), ['cuisine:mexican', 'cuisine:thai']);
    expect(cuisines.map((c) => c.name.toLowerCase()), ['mexican', 'thai']);
    expect(tagChoices(others, TagKind.mealType), isEmpty);
  });

  test('two versions of a dish with one name: one tile, and a filter finds '
      'the one that matches', () {
    final page = PersonPage.fromJson({
      'id': 'ben',
      'name': 'Ben',
      'recipes': [json('Chili', total: 90), json('chili', total: 20)],
    });
    expect(page.recipes, hasLength(1));
    const quick = BrowseFilter(maxMinutes: 30);
    expect(page.all.where((r) => match(quick, r)).single.minutes, 20);
  });
}
