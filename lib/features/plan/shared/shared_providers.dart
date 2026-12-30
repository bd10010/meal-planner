import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/providers.dart';
import '../../../domain/planner/day.dart';
import '../../../domain/sharing/social.dart' show PlanInvite;

/// The Plan tab's tabs (PLAN_5c1): your own plan, or the plans you share.
enum PlanTab { mine, shared }

/// The tab shown. Kept while the app runs, like `planViewProvider`; the
/// app starts on Mine.
final planTabProvider = NotifierProvider<PlanTabChoice, PlanTab>(
  PlanTabChoice.new,
);

class PlanTabChoice extends Notifier<PlanTab> {
  @override
  PlanTab build() => PlanTab.mine;

  void set(PlanTab tab) => state = tab;
}

/// The live shared plans you're in, by first day; empty signed out.
final sharedPlansProvider = StreamProvider<List<SharedPlanRow>>((ref) {
  final repo = ref.watch(sharedPlanRepositoryProvider);
  return repo == null ? Stream.value(const []) : repo.watchPlans();
});

/// The shared plan Shared → List shows, picked with its arrows or list;
/// null: the usual one ([shownSharedPlanProvider]).
final pickedSharedPlanProvider = NotifierProvider<PickedSharedPlan, String?>(
  PickedSharedPlan.new,
);

class PickedSharedPlan extends Notifier<String?> {
  @override
  String? build() => null;

  void pick(String? id) => state = id;
}

/// The shared plan shown: the one picked, else the first that isn't over,
/// else the last. Null while loading and when there are none.
final shownSharedPlanProvider = Provider<SharedPlanRow?>((ref) {
  final plans = ref.watch(sharedPlansProvider).value;
  if (plans == null || plans.isEmpty) return null;
  final id = ref.watch(pickedSharedPlanProvider);
  final today = Day.of(ref.watch(clockProvider)());
  return plans.where((p) => p.id == id).firstOrNull ??
      plans.where((p) => !p.endDay.isBefore(today)).firstOrNull ??
      plans.last;
});

/// Every dish of a shared plan, in day and meal order.
final sharedDaysProvider = StreamProvider.autoDispose
    .family<List<MealView>, String>(
      (ref, planId) =>
          ref.watch(planRepositoryProvider).watchSharedDays(planId),
    );

/// Every shared dish from the first day to the last (Shared → Month).
final sharedRangeProvider = StreamProvider.autoDispose
    .family<List<MealView>, (Day, Day)>(
      (ref, range) =>
          ref.watch(planRepositoryProvider).watchShared(range.$1, range.$2),
    );

/// A shared plan's people, you first.
final sharedPeopleProvider = StreamProvider.autoDispose
    .family<List<PlanPerson>, String>((ref, planId) {
      final repo = ref.watch(sharedPlanRepositoryProvider);
      return repo == null ? Stream.value(const []) : repo.watchPeople(planId);
    });

/// Who's tapped off each dish of a shared plan: dish id → profile ids.
final sharedOffProvider = StreamProvider.autoDispose
    .family<Map<String, Set<String>>, String>((ref, planId) {
      final repo = ref.watch(sharedPlanRepositoryProvider);
      return repo == null ? Stream.value(const {}) : repo.watchOff(planId);
    });

/// Friends asking you onto their shared plans, newest first (D-345). Empty
/// signed out and when the server can't be asked, as the bell's number: an
/// invite can't be answered then either.
final planInvitesProvider = FutureProvider<List<PlanInvite>>(
  retry: (_, _) => null,
  (ref) async {
    final repo = ref.watch(sharedPlanRepositoryProvider);
    if (repo == null) return const [];
    try {
      return await repo.invites();
    } on SharedPlanException {
      return const [];
    }
  },
);

/// Someone may have asked since: when Shared is tapped or pulled down, and
/// when the app comes back.
void askPlanInvitesAgain(WidgetRef ref) {
  if (!ref.exists(planInvitesProvider)) return;
  if (ref.read(planInvitesProvider).isLoading) return;
  ref.invalidate(planInvitesProvider);
}

/// Who has been asked onto a shared plan and hasn't answered.
final planInvitedProvider = FutureProvider.autoDispose
    .family<Set<String>, String>(
      retry: (_, _) => null,
      (ref, planId) async =>
          await ref.watch(sharedPlanRepositoryProvider)?.invited(planId) ??
          const {},
    );

/// Every profile's name by id (yours and the people you share with).
final profileNamesProvider = StreamProvider<Map<String, String>>(
  (ref) => ref.watch(accountRepositoryProvider).watchNames(),
);

/// Your profile's id; null while it loads.
final meIdProvider = Provider<String?>(
  (ref) => ref.watch(meProfileProvider.select((p) => p.value?.id)),
);
