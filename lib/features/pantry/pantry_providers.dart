import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_choice.dart';
import '../../domain/planner/day.dart';

/// What's in every pantry you have (2a, D-065; 5c-3): My pantry's and each
/// shared one's. For one pantry's, [shownPantryItemsProvider] or
/// [PantryChoice.has].
final pantryItemsProvider = StreamProvider<List<PantryItem>>(
  (ref) => ref.watch(pantryRepositoryProvider).watchItems(),
);

/// Everything you've put in a pantry, gone or not (D-460).
final putAwayProvider = StreamProvider.autoDispose<List<PutAway>>(
  (ref) => ref.watch(pantryRepositoryProvider).watchPutAway(),
);

/// The shared pantries you're in, by name (5c-3).
final sharedPantriesProvider = StreamProvider<List<SharedPantryRow>>(
  (ref) => ref.watch(pantryRepositoryProvider).watchShared(),
);

/// The pantries picked for your own meals and for each shared plan.
final pantryChoicesProvider = StreamProvider<PantryChoices>(
  (ref) => ref.watch(pantryRepositoryProvider).watchChoices(),
);

/// The pantry picked on the Pantry tab; null: the one your meals use. Kept
/// while the app runs.
final pickedPantryProvider = NotifierProvider<PickedPantry, PantryChoice?>(
  PickedPantry.new,
);

class PickedPantry extends Notifier<PantryChoice?> {
  @override
  PantryChoice? build() => null;

  void pick(PantryChoice? choice) => state = choice;
}

/// The shared pantry the Pantry tab shows; null: My pantry. "+" and the
/// receipt scan put food in it.
final shownPantryProvider = Provider<SharedPantryRow?>((ref) {
  final shared = ref.watch(sharedPantriesProvider).value ?? const [];
  final picked = ref.watch(pickedPantryProvider);
  final own = ref.watch(pantryChoicesProvider).value?.own;
  SharedPantryRow? find(PantryChoice? c) =>
      shared.where((p) => p.id == c?.sharedId).firstOrNull;
  // One picked that you've left since: back to the usual.
  if (picked != null && (picked.isMine || find(picked) != null)) {
    return find(picked);
  }
  return find(own);
});

/// The food in the pantry shown; null while loading.
final shownPantryItemsProvider = Provider<List<PantryItem>?>((ref) {
  final items = ref.watch(pantryItemsProvider).value;
  // Both first, so another pantry's food never flashes by at the start.
  if (items == null ||
      !ref.watch(sharedPantriesProvider).hasValue ||
      !ref.watch(pantryChoicesProvider).hasValue) {
    return null;
  }
  final shown = ref.watch(shownPantryProvider);
  return [
    for (final i in items)
      if (i.pantryId == shown?.id) i,
  ];
});

/// A shared pantry's people, you first; empty while signed out.
final pantryPeopleProvider = StreamProvider.autoDispose
    .family<List<PlanPerson>, String>((ref, pantryId) {
      final repo = ref.watch(sharedPantryRepositoryProvider);
      return repo == null ? Stream.value(const []) : repo.watchPeople(pantryId);
    });

/// The day "Count meals as made" was turned on; null while it's off.
final autoMadeSinceProvider = StreamProvider<Day?>(
  (ref) => ref.watch(settingsRepositoryProvider).watchAutoMadeSince(),
);
