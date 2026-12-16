import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/trips.dart';
import '../plan/plan_providers.dart';

/// Saved plans as shopping trips, from two weeks back.
final planTripsProvider = StreamProvider.autoDispose<List<ShoppingTrip>>((ref) {
  final today = Day.of(ref.watch(clockProvider)());
  return ref.watch(shoppingRepositoryProvider).watchPlanTrips(today.add(-14));
});

/// The trip under way and the next one (D-036); null while loading.
final shoppingTripsProvider =
    Provider.autoDispose<({ShoppingTrip current, ShoppingTrip next})?>((ref) {
      final plans = ref.watch(planTripsProvider).value;
      if (plans == null) return null;
      final today = Day.of(ref.watch(clockProvider)());
      final weekday = ref.watch(startingSettingsProvider).shoppingDay;
      return tripsAround(today, weekday, plans);
    });

/// What every meal cooked in a period needs.
final shoppingSourcesProvider = StreamProvider.autoDispose
    .family<List<ShoppingSource>, PlanPeriod>(
      (ref, period) =>
          ref.watch(shoppingRepositoryProvider).watchSources(period),
    );

/// Ticks and hand-added items of the trip ending on a day.
final shoppingItemsProvider = StreamProvider.autoDispose
    .family<List<ShoppingItem>, Day>(
      (ref, tripEnd) =>
          ref.watch(shoppingRepositoryProvider).watchItems(tripEnd),
    );

final shoppingPrefsProvider =
    StreamProvider.autoDispose<Map<String, ShoppingPref>>(
      (ref) => ref.watch(shoppingRepositoryProvider).watchPrefs(),
    );

/// The trip the owner picked with the chips; null: the usual choice.
final pickedTripProvider = NotifierProvider<PickedTrip, ShoppingTrip?>(
  PickedTrip.new,
);

class PickedTrip extends Notifier<ShoppingTrip?> {
  @override
  ShoppingTrip? build() => null;

  void pick(ShoppingTrip? trip) => state = trip;
}

/// The trip the list shows: the one picked, else the next trip, unless
/// nothing is planned in it yet and the current one has meals (D-036).
/// Null while loading.
final shownTripProvider = Provider.autoDispose<ShoppingTrip?>((ref) {
  final trips = ref.watch(shoppingTripsProvider);
  if (trips == null) return null;
  final (:current, :next) = trips;
  final picked = ref.watch(pickedTripProvider);
  if (picked == current || picked == next) return picked;
  if (current == next) return next;
  final nextNeeds = ref.watch(shoppingSourcesProvider(next.period)).value;
  final currentNeeds = ref.watch(shoppingSourcesProvider(current.period)).value;
  if (nextNeeds == null || currentNeeds == null) return null;
  return nextNeeds.isEmpty && currentNeeds.isNotEmpty ? current : next;
});
