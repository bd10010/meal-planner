import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../data/providers.dart';
import '../../../domain/planner/day.dart';
import '../../../domain/planner/plan_enums.dart';
import '../../calendar/calendar_providers.dart' show Month;
import '../../common/recipe_photo.dart';
import '../../common/snack.dart';
import '../plan_format.dart';
import 'shared_format.dart';
import 'shared_meal_sheet.dart';
import 'shared_parts.dart';
import 'shared_providers.dart';
import 'shared_sheets.dart';

/// The Shared tab's parts that aren't day blocks (PLAN_5c1): the cards
/// shown signed out or with no plans, the plan bar, the people strip and
/// Shared → Month.

/// Signed out: what shared plans are, and Continue with Google right
/// there. Signed in with no plans: New shared plan and Join with a code.
class SharedStart extends ConsumerStatefulWidget {
  const SharedStart({super.key, required this.onNew, required this.onJoin});

  final VoidCallback onNew;
  final VoidCallback onJoin;

  @override
  ConsumerState<SharedStart> createState() => _SharedStartState();
}

class _SharedStartState extends ConsumerState<SharedStart> {
  bool _busy = false;

  Future<void> _signIn() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(accountRepositoryProvider).signIn();
    } on AccountException catch (e) {
      showSnackOn(messenger, e.message);
    } catch (e) {
      showSnackOn(messenger, 'Something went wrong ($e). Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final account = ref.watch(accountRepositoryProvider);
    final signedIn = ref.watch(sharedPlanRepositoryProvider) != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Card.filled(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.groups_outlined,
                      color: theme.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 8),
                    Text('Plan together', style: theme.textTheme.titleMedium),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Plan meals with friends or housemates: everyone sees the '
                  "same days, says who's eating, and picks what they'll "
                  'make. What you make goes on your shopping list.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
                const SizedBox(height: 12),
                if (!signedIn) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.login),
                    label: const Text('Continue with Google'),
                    onPressed: _busy || !account.available ? null : _signIn,
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                  if (!account.available) ...[
                    const SizedBox(height: 8),
                    Text(
                      "Accounts aren't available right now.",
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ] else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('New shared plan'),
                        onPressed: widget.onNew,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.login),
                        label: const Text('Join with a code'),
                        onPressed: widget.onJoin,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// ‹ "Game night · Sat 9 Jan" ▾ ›: the arrows go to the shared plan
/// before or after; the name lists them all (and New, Join).
class SharedPlanBar extends StatelessWidget {
  const SharedPlanBar({
    super.key,
    required this.shown,
    required this.before,
    required this.after,
    required this.onGo,
    required this.onList,
  });

  final SharedPlanRow shown;
  final SharedPlanRow? before;
  final SharedPlanRow? after;
  final ValueChanged<SharedPlanRow> onGo;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = planTitle(shown);
    final dates = planDates(shown);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous shared plan',
            icon: const Icon(Icons.chevron_left),
            onPressed: before == null ? null : () => onGo(before!),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Shared plan $title. Show all',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onList,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        // The dates on their own line: next to the name,
                        // "Test plan · Mon 28 Dec – Sun 3 J…" was cut off.
                        // The bar is 48 dp high: two lines fit up to 1.2.
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.2,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                shown.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              if (shown.name != dates)
                                Text(
                                  dates,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next shared plan',
            icon: const Icon(Icons.chevron_right),
            onPressed: after == null ? null : () => onGo(after!),
          ),
        ],
      ),
    );
  }
}

/// (Y)(S)(A) "You, Sam and Alex" [Invite], and under it "Sam's plan · Up
/// to date". A tap opens the People sheet. Alone: "Just you so far" and
/// a filled Invite.
class PeopleStrip extends ConsumerWidget {
  const PeopleStrip({super.key, required this.plan});

  final SharedPlanRow plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final people = ref.watch(sharedPeopleProvider(plan.id)).value ?? const [];
    final names = ref.watch(profileNamesProvider).value ?? const {};
    final meId = ref.watch(meIdProvider);
    final status = ref.watch(syncStatusProvider).value ?? SyncStatus.idle;
    final repo = ref.watch(sharedPlanRepositoryProvider);
    final alone = people.length <= 1;
    final second = [
      ownerText(plan.ownerId, meId, names),
      ?syncText(status),
    ].join(' · ');
    return InkWell(
      onTap: repo == null
          ? null
          : () => showPeopleSheet(context, repo: repo, plan: plan),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        child: Row(
          children: [
            AvatarRow(
              people: [
                for (final p in people) (profileId: p.profileId, name: p.name),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    peopleText(people),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge,
                  ),
                  Text(
                    second,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: status == SyncStatus.failed
                          ? theme.colorScheme.error
                          : muted,
                    ),
                  ),
                ],
              ),
            ),
            if (alone)
              FilledButton(
                onPressed: () => invitePeople(context, plan),
                child: const Text('Invite'),
              )
            else
              TextButton(
                onPressed: () => invitePeople(context, plan),
                child: const Text('Invite'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared → Month: a month of every shared plan, a dot per dish (no
/// calories: those are each person's own), and the picked day's dishes
/// by meal under it.
class SharedMonthView extends ConsumerStatefulWidget {
  const SharedMonthView({super.key});

  @override
  ConsumerState<SharedMonthView> createState() => _SharedMonthViewState();
}

class _SharedMonthViewState extends ConsumerState<SharedMonthView> {
  Day? _picked;
  Month? _month;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final today = Day.of(ref.watch(clockProvider)());
    final picked = _picked ?? today;
    final month = _month ?? Month.of(picked);
    final grid = month.grid;
    final meals =
        ref.watch(sharedRangeProvider((grid.first, grid.last))).value ??
        const <MealView>[];
    final plans = ref.watch(sharedPlansProvider).value ?? const [];
    final names = ref.watch(profileNamesProvider).value ?? const {};
    final meId = ref.watch(meIdProvider);
    final byDay = <Day, List<MealView>>{};
    for (final m in meals) {
      byDay.putIfAbsent(m.meal.day, () => []).add(m);
    }
    bool inPlan(Day d) =>
        plans.any((p) => !d.isBefore(p.startDay) && !d.isAfter(p.endDay));

    void showMonth(Month m) => setState(() {
      _month = m;
      _picked = m.contains(today) ? today : Day(m.year, m.month, 1);
    });

    final dayMeals = byDay[picked] ?? const <MealView>[];
    final planName = {for (final p in plans) p.id: p.name};
    return ListView(
      padding: EdgeInsets.only(
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => showMonth(month.add(-1)),
              ),
              Expanded(
                child: Text(
                  DateFormat(
                    'MMMM y',
                  ).format(DateTime(month.year, month.month)),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => showMonth(month.add(1)),
              ),
            ],
          ),
        ),
        GestureDetector(
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() < 300) return;
            showMonth(month.add(v < 0 ? 1 : -1));
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              children: [
                Row(
                  children: [
                    for (final w in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                      Expanded(
                        child: Text(
                          w,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                for (var week = 0; week < grid.length ~/ 7; week++)
                  Row(
                    children: [
                      for (final d in grid.sublist(week * 7, week * 7 + 7))
                        Expanded(
                          child: _SharedDayCell(
                            day: d,
                            dishes: (byDay[d] ?? const []).length,
                            inMonth: month.contains(d),
                            inPlan: inPlan(d),
                            today: d == today,
                            picked: d == picked,
                            onTap: () => setState(() {
                              _picked = d;
                              if (!month.contains(d)) _month = Month.of(d);
                            }),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 24),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            dayHeading(picked, today),
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (dayMeals.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              inPlan(picked)
                  ? 'Nothing planned together that day.'
                  : 'No shared plan that day.',
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
        for (final slot in MealSlot.values)
          if (dayMeals.where((m) => m.meal.slot == slot).toList()
              case final dishes when dishes.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Text(
                slot.label,
                style: theme.textTheme.labelMedium?.copyWith(color: muted),
              ),
            ),
            for (final m in dishes)
              ListTile(
                leading: SizedBox.square(
                  dimension: 40,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: RecipePhoto(
                      path: m.recipe?.coverPhoto,
                      title: m.title,
                      colorKey: m.cuisine,
                    ),
                  ),
                ),
                title: Text(
                  m.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  sharedLine(
                    planName: planName[m.meal.sharedPlanId],
                    people: m.meal.people,
                    days: 1,
                    claimedBy: m.meal.claimedBy,
                    meId: meId,
                    names: names,
                  ).text,
                ),
                onTap: () => showSharedMealSheet(
                  context,
                  plans: ref.read(planRepositoryProvider),
                  view: m,
                  today: today,
                  onShared: true,
                ),
              ),
          ],
      ],
    );
  }
}

/// A day on Shared → Month: its number, tinted when a shared plan covers
/// it, and a dot for each shared dish.
class _SharedDayCell extends StatelessWidget {
  const _SharedDayCell({
    required this.day,
    required this.dishes,
    required this.inMonth,
    required this.inPlan,
    required this.today,
    required this.picked,
    required this.onTap,
  });

  final Day day;
  final int dishes;
  final bool inMonth;
  final bool inPlan;
  final bool today;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Semantics(
      button: true,
      selected: picked,
      label:
          '${shortDay(day)}, ${plural(dishes, 'shared dish', 'shared dishes')}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Opacity(
          opacity: inMonth ? 1 : 0.4,
          child: SizedBox(
            height: 52,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: picked
                        ? c.primary
                        : inPlan
                        ? c.tertiaryContainer
                        : null,
                    border: today && !picked
                        ? Border.all(color: c.primary, width: 1.5)
                        : null,
                  ),
                  child: Text(
                    '${day.day}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: picked
                          ? c.onPrimary
                          : inPlan
                          ? c.onTertiaryContainer
                          : null,
                      fontWeight: today || picked ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < dishes.clamp(0, 5); i++)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.tertiary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
