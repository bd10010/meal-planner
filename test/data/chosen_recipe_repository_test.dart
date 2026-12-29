import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

import '../helpers.dart' show addRecipe;

/// Recipes to shop for without planning them (1d2, D-300).
void main() {
  late AppDatabase db;
  late ChosenRecipeRepository repo;
  final today = Day(2026, 12, 29);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ChosenRecipeRepository(db);
  });
  tearDown(() => db.close());

  Future<List<(String, int, String)>> chosen() async => [
    for (final c in await repo.watch().first)
      (c.title, c.servings, c.bought.join(',')),
  ];

  test('chosen in order, scaled to the servings asked for', () async {
    final chili = await addRecipe(db, 'Chili', ingredients: '2 onions');
    final eggs = await addRecipe(db, 'Eggs', ingredients: '3 eggs\nsalt');
    final bare = await addRecipe(db, 'Bare');
    await repo.choose({eggs: 8, chili: null, bare: null});
    expect(await chosen(), [
      ('Eggs', 8, ''),
      ('Chili', 4, ''),
      ('Bare', 4, ''), // no ingredients, still listed
    ]);
    final all = await repo.watch().first;
    final lines = buildShoppingLines([
      for (final c in all) ...c.sources(today),
    ]);
    expect(
      [for (final l in lines) '${l.name}: ${l.amountText}'],
      ['Onions: 2', 'Eggs: 6', 'Salt: '],
    );
    // Bought and used fresh: nothing to freeze.
    expect(lines.expand((l) => l.freezeDays(today)), isEmpty);
  });

  test('choosing one again sets its servings and starts over, once on the '
      'list; Undo puts it all back', () async {
    final chili = await addRecipe(db, 'Chili', ingredients: '2 onions');
    final eggs = await addRecipe(db, 'Eggs', ingredients: '3 eggs');
    await repo.choose({chili: null});
    final id = (await repo.watch().first).single.id;
    await repo.setBought({id}, 'onion', true);
    final undo = await repo.choose({chili: 6, eggs: null});
    expect(await chosen(), [('Chili', 6, ''), ('Eggs', 4, '')]);
    await repo.undoChoose(undo);
    expect(await chosen(), [('Chili', 4, 'onion')]);
  });

  test('bought marks: only the ones asked for, and cleared with an '
      'undo', () async {
    final chili = await addRecipe(db, 'Chili', ingredients: '2 onions');
    final soup = await addRecipe(db, 'Soup', ingredients: '1 onion');
    await repo.choose({chili: null, soup: null});
    final ids = [for (final c in await repo.watch().first) c.id];
    await repo.setBought({ids.first}, 'onion', true);
    await repo.setBought({ids.first}, 'garlic', true);
    await repo.setBought({ids.first}, 'garlic', false);
    expect(await chosen(), [('Chili', 4, 'onion'), ('Soup', 4, '')]);
    final had = await repo.clearBought(ids);
    expect(had, {
      ids.first: {'onion'},
    });
    expect((await chosen()).every((c) => c.$3.isEmpty), isTrue);
    await repo.restoreBought(had);
    expect((await chosen()).first, ('Chili', 4, 'onion'));
  });

  test('removed, and restored; a deleted recipe is off the list until its '
      'delete is undone', () async {
    final chili = await addRecipe(db, 'Chili', ingredients: '2 onions');
    await repo.choose({chili: null});
    final id = (await repo.watch().first).single.id;
    await repo.remove(id);
    expect(await chosen(), isEmpty);
    await repo.restore(id);
    expect(await chosen(), hasLength(1));

    final recipes = RecipeRepository(db);
    await recipes.delete(chili);
    expect(await chosen(), isEmpty);
    await recipes.restore(chili);
    expect(await chosen(), hasLength(1));
  });
}
