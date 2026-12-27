import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_names.dart';

/// Versions of a recipe (D-230): Chili A, B, C.
void main() {
  late AppDatabase db;
  late RecipeRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = RecipeRepository(db);
  });
  tearDown(() => db.close());

  Future<String> save(String title, {int? total, String? versionOf}) =>
      repo.saveRecipe(
        RecipeDraft(title: title, totalMinutes: total),
        versionOf: versionOf,
      );

  Future<List<String>> letters(String id) async => [
    for (final v in await repo.versionsOf(id)) '${v.letter} ${v.title}',
  ];

  test('a recipe on its own has no versions', () async {
    final chili = await save('Chili');
    expect(await repo.versionsOf(chili), isEmpty);
  });

  test('versions get letters in the order added, the same name allowed '
      '(D-027 amended)', () async {
    final a = await save('Chili', total: 45);
    final b = await save('Chili', total: 90, versionOf: a);
    final c = await save("Allrecipes' chili", total: 30, versionOf: b);
    for (final id in [a, b, c]) {
      expect(await letters(id), ['A Chili', 'B Chili', "C Allrecipes' chili"]);
    }
    // Outside the dish the name is still taken.
    expect(() => save('chili'), throwsA(isA<DuplicateRecipeName>()));
    // Renaming B to A's name is fine; to C's too.
    await repo.saveRecipe(RecipeDraft(id: b, title: "Allrecipes' chili"));
    expect((await repo.loadRecipe(b))!.recipe.title, "Allrecipes' chili");
  });

  test('deleting B makes C the new B; one left is no versions', () async {
    final a = await save('Chili');
    final b = await save('Chili 2', versionOf: a);
    final c = await save('Chili 3', versionOf: a);
    await repo.delete(b);
    expect(await letters(a), ['A Chili', 'B Chili 3']);
    await repo.delete(c);
    expect(await repo.versionsOf(a), isEmpty);
    // Undo brings it back as it was.
    await repo.restore(b);
    expect(await letters(a), ['A Chili', 'B Chili 2']);
  });

  test(
    'joining two saved recipes; a dish joins with all its versions',
    () async {
      final a = await save('Chili');
      final b = await save('Texas chili');
      await repo.joinDish(b, into: a);
      expect(await letters(b), ['A Chili', 'B Texas chili']);

      final x = await save('Chili con carne');
      final y = await save('Chili con carne 2', versionOf: x);
      await repo.joinDish(x, into: b);
      expect(await letters(y), [
        'A Chili',
        'B Texas chili',
        'C Chili con carne',
        'D Chili con carne 2',
      ]);
      // Joining again changes nothing.
      await repo.joinDish(a, into: y);
      expect((await letters(a)).length, 4);
    },
  );

  test('leaving a dish, with undo', () async {
    final a = await save('Chili');
    final b = await save('Texas chili', versionOf: a);
    final c = await save('Chili verde', versionOf: a);
    final was = await repo.leaveDish(c);
    expect(await letters(a), ['A Chili', 'B Texas chili']);
    expect(await repo.versionsOf(c), isEmpty);
    await repo.undoLeaveDish(c, was!);
    expect(await letters(b), ['A Chili', 'B Texas chili', 'C Chili verde']);
  });

  test('the Library has one tile per dish: the best tasting, with the '
      'number of versions', () async {
    final a = await save('Chili', total: 45);
    final b = await save("Mom's chili", total: 90, versionOf: a);
    await save('Allrecipes chili', total: 30, versionOf: a);
    await save('Tacos');
    await repo.setRating(a, 4);
    await repo.setRating(b, 5);

    final tiles = await repo.watchLibrary(const LibraryFilter()).first;
    expect(
      [for (final t in tiles) (t.title, t.versions)],
      [('Tacos', 1), ("Mom's chili", 3)],
    );
    expect(await repo.watchCount().first, 2);

    // A filter shows the best tasting of the versions that match (Tacos
    // has no time).
    final quick = await repo
        .watchLibrary(const LibraryFilter(maxMinutes: 60))
        .first;
    expect([for (final t in quick) (t.title, t.versions)], [('Chili', 3)]);
  });

  test('the app notices the same dish by name', () async {
    expect(await repo.sameDishAs('Chili'), isNull);
    final a = await save('Chili');
    final same = (await repo.sameDishAs('The Best Easy Chili Recipe'))!;
    expect(
      (same.id, same.title, same.nextLetter, same.exactName),
      (a, 'Chili', 'B', false),
    );
    await save('Texas chili', versionOf: a);
    final exact = (await repo.sameDishAs('chili'))!;
    expect((exact.nextLetter, exact.exactName), ('C', true));
    expect(await repo.sameDishAs('Chili mac'), isNull);
    // Not the recipe being edited, nor its versions.
    expect(await repo.sameDishAs('Chili', exceptId: a), isNull);
  });
}
