import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/body/targets.dart';
import '../../domain/body/trend.dart';
import '../../domain/body/weight.dart';
import '../../domain/planner/day.dart';
import '../../services/weigh_in_alerts.dart';
import '../calendar/reminder_providers.dart';

/// The weigh-in reminder's notifications (D-102). `main.dart` puts the
/// phone's in; widget tests keep this one, which does nothing.
final weighInAlertsProvider = Provider<WeighInAlerts>(
  (ref) => const NoWeighInAlerts(),
);

final weightUnitProvider = StreamProvider<WeightUnit>(
  (ref) => ref.watch(settingsRepositoryProvider).watchWeightUnit(),
);

/// The reminder's time, minutes from midnight; null while it's off.
final weighInMinutesProvider = StreamProvider<int?>(
  (ref) => ref.watch(settingsRepositoryProvider).watchWeighInMinutes(),
);

final bodyProfileProvider = StreamProvider<BodyProfile?>(
  (ref) => ref.watch(settingsRepositoryProvider).watchBodyProfile(),
);

/// Every weigh-in, oldest first.
final weighInsProvider = StreamProvider<List<WeighIn>>(
  (ref) => ref.watch(weightRepositoryProvider).watchAll(),
);

/// The weigh-ins with their trend, oldest first; null while loading.
final weightTrendProvider = Provider<List<TrendPoint>?>((ref) {
  final all = ref.watch(weighInsProvider).value;
  return all == null ? null : weightTrend(all);
});

/// The targets (D-102): the owner's own, or worked out at the latest
/// trend; null when there's nothing to go on.
final targetsProvider = Provider<Targets?>((ref) {
  final profile = ref.watch(bodyProfileProvider).value;
  final trend = ref.watch(weightTrendProvider);
  final kg = trend == null || trend.isEmpty ? null : trend.last.trend / 1000;
  return targetsFor(profile, kg: kg, year: ref.watch(clockProvider)().year);
});

/// The weigh-in reminders wanted from now, in the unit to ask in; null
/// while loading. Worked out again when the app comes back.
final weighInTimesProvider =
    Provider<({List<DateTime> times, WeightUnit unit})?>((ref) {
      ref.watch(reminderTickProvider);
      final minutes = ref.watch(weighInMinutesProvider);
      final unit = ref.watch(weightUnitProvider).value;
      final all = ref.watch(weighInsProvider).value;
      if (!minutes.hasValue || unit == null || all == null) return null;
      final now = ref.watch(clockProvider)();
      final today = Day.of(now);
      return (
        times: minutes.value == null
            ? const <DateTime>[]
            : weighInTimes(
                minutes: minutes.value!,
                now: now,
                weighedToday: all.any((w) => w.day == today),
              ),
        unit: unit,
      );
    });

/// A tap on a weigh-in reminder: open the Weight page. A count, so a
/// second tap opens it again.
final openWeightRequestProvider = NotifierProvider<OpenWeightRequest, int>(
  OpenWeightRequest.new,
);

class OpenWeightRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}
