import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';
import 'package:meal_planner/features/plan/plan_format.dart';

/// Tuesday 15 December 2026.
final today = Day(2026, 12, 15);
Day dec(int d) => Day(2026, 12, d);

const salmon = Perishable('salmon', ShelfLife(1, freezes: true));
const cucumber = Perishable('cucumber', ShelfLife(4));
const frozen = Storage(freeze: [salmon]);
const both = Storage(freeze: [salmon], spoils: [cucumber]);

void main() {
  group('storageSentences (D-048, D-050)', () {
    test('not bought yet: freeze it when you shop', () {
      expect(storageSentences(frozen, day: dec(18), today: today), [
        'Freeze the salmon when you shop; thaw in the fridge on Thu 17 Dec.',
      ]);
      expect(
        storageSentences(frozen, day: dec(18), today: today, boughtOn: today),
        [
          'Freeze the salmon when you shop; thaw in the fridge on Thu 17 '
              'Dec.',
        ],
      );
      expect(storageSentences(frozen, day: dec(16), today: today), [
        'Freeze the salmon when you shop; thaw in the fridge today.',
      ]);
    });

    test('bought: keep it frozen, thaw it; nothing once the thaw day is '
        'gone', () {
      final mon = dec(14);
      expect(
        storageSentences(frozen, day: dec(18), today: today, boughtOn: mon),
        ['Keep the salmon in the freezer; thaw in the fridge on Thu 17 Dec.'],
      );
      expect(
        storageSentences(frozen, day: dec(16), today: today, boughtOn: mon),
        ['Thaw the salmon in the fridge today.'],
      );
      expect(
        storageSentences(frozen, day: today, today: today, boughtOn: mon),
        isEmpty,
      );
    });

    test('food that may not keep, with its days', () {
      expect(
        storageSentences(both, day: dec(19), today: today).last,
        'The cucumber may not keep until then: about 4 days from the shop.',
      );
    });
  });

  group('storageNote (D-048, D-050)', () {
    final mon = dec(14);
    String? note(Storage s, int day, {Day? boughtOn}) =>
        storageNote(s, day: dec(day), boughtOn: boughtOn ?? mon, today: today);

    test('freeze, frozen, thaw: one line', () {
      expect(note(frozen, 18, boughtOn: today), 'Freeze when you shop');
      expect(note(frozen, 18, boughtOn: dec(21)), 'Freeze when you shop');
      expect(note(frozen, 18), 'Frozen · thaw Thu 17');
      expect(note(frozen, 17), 'Frozen · thaw tomorrow');
      expect(note(frozen, 16), 'Thaw today');
      expect(note(frozen, 15), isNull);
      expect(note(const Storage(), 18), isNull);
    });

    test('food that may not keep gets a line of its own', () {
      expect(note(both, 18), 'Frozen · thaw Thu 17\nCucumber may not keep');
      expect(
        note(const Storage(spoils: [cucumber]), 15),
        'Cucumber may not keep',
      );
    });
  });
}
