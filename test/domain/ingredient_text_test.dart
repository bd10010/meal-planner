import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';

void main() {
  var n = 0;
  String id() => 'id${n++}';
  setUp(() => n = 0);

  test('lines become drafts, headings become groups', () {
    final drafts = ingredientDraftsFromText(
      '1 lb chicken thighs\n2 tbsp oil\n\nFor the sauce:\n3 tbsp soy sauce\n1 tsp honey',
      newId: id,
    );
    expect(drafts.map((d) => d.name), [
      'chicken thighs',
      'oil',
      'soy sauce',
      'honey',
    ]);
    expect(drafts.map((d) => d.groupName), [null, null, 'Sauce', 'Sauce']);
    expect(drafts.first.quantity, 1);
    expect(drafts.first.unit, 'lb');
    expect(drafts.map((d) => d.id), ['id0', 'id1', 'id2', 'id3']);
  });

  test('round trip: text → drafts → text', () {
    const text =
        '2 cups rice\n1 onion, diced\n\nSauce:\n3 tbsp soy sauce\n1 tsp honey';
    final drafts = ingredientDraftsFromText(text, newId: id);
    expect(ingredientTextFromDrafts(drafts), text);
  });

  test('unchanged lines keep their ids', () {
    final drafts = ingredientDraftsFromText(
      '2 cups rice\n1 onion',
      newId: id,
      keepIds: {'1 onion': 'old-onion'},
    );
    expect(drafts.map((d) => d.id), ['id0', 'old-onion']);
  });

  test('pasted steps lose their numbering', () {
    expect(
      stepTextsFromPaste(
        '1. Boil water.\n\nStep 2: Add pasta.\n3) Drain.\nServe hot.',
      ),
      ['Boil water.', 'Add pasta.', 'Drain.', 'Serve hot.'],
    );
  });
}
