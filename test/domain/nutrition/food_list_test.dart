import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/food_list.dart';
import 'package:meal_planner/domain/nutrition/food_table.dart';

void main() {
  group('the groups (D-250)', () {
    test('start at 0, go up, have names of their own and cover every food', () {
      expect(foodTableGroups.first.$2, 0);
      for (var i = 1; i < foodTableGroups.length; i++) {
        expect(
          foodTableGroups[i].$2,
          greaterThan(foodTableGroups[i - 1].$2),
          reason: foodTableGroups[i].$1,
        );
      }
      expect({
        for (final g in foodTableGroups) g.$1,
      }, hasLength(foodTableGroups.length));
      expect(foodTableGroups.last.$2, lessThan(foodTable.length));
    });

    test('a few foods are in the group they belong to', () {
      String groupOf(String id) => searchTableFoods(
        '',
      ).firstWhere((g) => g.foods.any((h) => h.food.id == id)).name;
      expect(groupOf('chicken breast'), 'Poultry');
      expect(groupOf('skim milk'), 'Eggs and dairy');
      expect(groupOf('okra'), 'Vegetables');
      expect(groupOf('kiwi'), 'Fruit');
      expect(groupOf('potato chips'), 'Snacks');
      expect(groupOf('cream of mushroom soup'), 'Ready-made and frozen');
      expect(groupOf('root beer'), 'Drinks');
    });
  });

  group('searchTableFoods', () {
    test('nothing typed: every food, in every group', () {
      final all = searchTableFoods('');
      expect(all, hasLength(foodTableGroups.length));
      expect(all.expand((g) => g.foods).map((h) => h.food.id).toList(), [
        for (final f in foodTable) f.id,
      ]);
      expect(all.expand((g) => g.foods).every((h) => h.via == null), isTrue);
    });

    test('each word typed starts a word of the name', () {
      final hits = searchTableFoods('chick th').expand((g) => g.foods);
      expect(hits.map((h) => h.food.id), contains('chicken thigh'));
      expect(hits.map((h) => h.food.id), isNot(contains('chicken breast')));
    });

    test('another name it counts for finds it, and says which', () {
      final groups = searchTableFoods('tilapia');
      expect(groups.single.name, 'Fish and shellfish');
      final hit = groups.single.foods.single;
      expect(hit.food.id, 'white fish');
      expect(hit.via, 'tilapia');
    });

    test('nothing found: no groups', () {
      expect(searchTableFoods('zzqx'), isEmpty);
    });
  });

  test('foodName', () {
    expect(foodName('chicken breast'), 'Chicken breast');
    expect(foodName('1% milk'), '1% milk');
  });
}
