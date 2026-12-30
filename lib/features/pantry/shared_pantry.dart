import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/share_receiver.dart';
import '../../data/providers.dart';
import '../../domain/pantry/pantry_choice.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/plan_format.dart';
import '../plan/shared/shared_format.dart';
import '../plan/shared/shared_parts.dart';
import '../plan/shared/shared_sheets.dart';
import 'pantry_providers.dart';

/// Shared pantries on the Pantry tab (5c-3, PLAN_5c3): the switch, the
/// people strip, and the sheets to make, join, invite, leave and stop
/// sharing one, and to pick the pantry a plan uses.

const myPantryName = 'My pantry';

/// What Invite sends: the code comes last, so pasting the whole message
/// into the code box works.
String pantryInviteText(SharedPantryRow p) =>
    'Share my pantry "${p.name}" in Meal Planner: Shopping → Pantry → ⋮ → '
    'Join with a code: ${codeText(p.inviteCode)}';

/// "Apartment", "My pantry" or "None".
String pantryName(PantryChoice c, List<SharedPantryRow> shared) => c.isNone
    ? 'None'
    : shared.where((p) => p.id == c.sharedId).firstOrNull?.name ?? myPantryName;

// ---------------------------------------------------------------------
// The title: "Apartment ▾" once there's a shared pantry.

class PantryTitle extends ConsumerWidget {
  const PantryTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(sharedPantriesProvider).value ?? const [];
    if (shared.isEmpty) return const Text('Pantry');
    final shown = ref.watch(shownPantryProvider);
    final name = shown?.name ?? myPantryName;
    return Semantics(
      button: true,
      label: '$name. Switch pantry',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => switchPantryInteractive(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shown != null) ...[
                Icon(
                  Icons.group_outlined,
                  color: Theme.of(context).colorScheme.tertiary,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }
}

sealed class _Switch {
  const _Switch();
}

class _Show extends _Switch {
  const _Show(this.choice);
  final PantryChoice choice;
}

class _New extends _Switch {
  const _New();
}

class _Join extends _Switch {
  const _Join();
}

/// Every pantry you have, with how much is in it, then New and Join.
Future<void> switchPantryInteractive(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final picked = await showAppSheet<_Switch>(
    context,
    scrollControlled: true,
    builder: (_) => const _SwitchSheet(),
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case _Show(:final choice):
      container.read(pickedPantryProvider.notifier).pick(choice);
    case _New():
      await newPantryInteractive(context);
    case _Join():
      await joinPantryInteractive(context);
  }
}

class _SwitchSheet extends ConsumerWidget {
  const _SwitchSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(sharedPantriesProvider).value ?? const [];
    final items = ref.watch(pantryItemsProvider).value ?? const [];
    final own = ref.watch(pantryChoicesProvider).value?.own;
    final shownId = ref.watch(shownPantryProvider)?.id;
    final primary = Theme.of(context).colorScheme.primary;
    Widget tile(PantryChoice c, String name, IconData icon) {
      final n = items.where(c.has).length;
      final shown = c.sharedId == shownId;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          shown ? Icons.check_circle : icon,
          color: shown ? primary : null,
        ),
        title: Text(name),
        subtitle: Text(
          [
            n == 0 ? 'Empty' : plural(n, 'item'),
            if (c == own) 'your meals use it',
          ].join(' · '),
        ),
        onTap: () => Navigator.pop(context, _Show(c)),
      );
    }

    return SheetScaffold(
      title: 'Pantries',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile(PantryChoice.mine, myPantryName, Icons.kitchen_outlined),
          for (final p in shared)
            tile(PantryChoice.shared(p.id), p.name, Icons.group_outlined),
          const Divider(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add),
            title: const Text('New shared pantry'),
            onTap: () => Navigator.pop(context, const _New()),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.login),
            title: const Text('Join with a code'),
            onTap: () => Navigator.pop(context, const _Join()),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// The ⋮ menu.

class PantryMenu extends ConsumerWidget {
  const PantryMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(shownPantryProvider);
    final hasShared =
        ref.watch(sharedPantriesProvider).value?.isNotEmpty ?? false;
    final signedIn = ref.watch(sharedPantryRepositoryProvider) != null;
    final people = shown == null
        ? const <PlanPerson>[]
        : ref.watch(pantryPeopleProvider(shown.id)).value ?? const [];
    PopupMenuItem<void> item(String text, VoidCallback onTap) =>
        PopupMenuItem(onTap: onTap, child: Text(text));
    return PopupMenuButton<void>(
      tooltip: 'Pantry options',
      itemBuilder: (_) => [
        if (shown != null && signedIn) ...[
          item('Invite people', () => invitePantryPeople(context, shown)),
          item('People', () => showPantryPeople(context, shown)),
          item('Change name', () => renamePantryInteractive(context, shown)),
          if (people.length > 1)
            item('Leave pantry', () => leavePantryInteractive(context, shown))
          else if (people.isNotEmpty)
            item('Stop sharing', () => stopSharingInteractive(context, shown)),
          const PopupMenuDivider(),
        ],
        if (hasShared)
          item(
            'Pantry for your meals',
            () => pickPantryFor(context, sharedPlanId: null),
          ),
        item('New shared pantry', () => newPantryInteractive(context)),
        item('Join with a code', () => joinPantryInteractive(context)),
      ],
    );
  }
}

// ---------------------------------------------------------------------
// The people strip under a shared pantry's title.

/// (B)(S) "You and Sam" [Invite], and under it whether your meals use it
/// and how syncing goes. A tap opens the people.
class PantryStrip extends ConsumerWidget {
  const PantryStrip({super.key, required this.pantry});

  final SharedPantryRow pantry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final signedIn = ref.watch(sharedPantryRepositoryProvider) != null;
    final people = ref.watch(pantryPeopleProvider(pantry.id)).value;
    final status = ref.watch(syncStatusProvider).value ?? SyncStatus.idle;
    final own = ref.watch(pantryChoicesProvider).value?.own;
    void invite() => invitePantryPeople(context, pantry);
    return InkWell(
      onTap: signedIn ? () => showPantryPeople(context, pantry) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
        child: Row(
          children: [
            if (people != null && people.isNotEmpty) ...[
              AvatarRow(
                people: [
                  for (final p in people)
                    (profileId: p.profileId, name: p.name),
                ],
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !signedIn
                        ? 'Shared · sign in to sync it'
                        : people == null || people.isEmpty
                        ? 'Shared'
                        : peopleText(people),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge,
                  ),
                  Text(
                    [
                      own?.sharedId == pantry.id
                          ? 'Your meals use it'
                          : 'Not used for your meals',
                      ?syncText(status),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: status == SyncStatus.failed
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (signedIn && people != null)
              if (people.length <= 1)
                FilledButton(onPressed: invite, child: const Text('Invite'))
              else
                TextButton(onPressed: invite, child: const Text('Invite')),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// New, Join (signing in first when needed).

/// The repository, after signing in if you hadn't; null when you closed
/// that sheet.
Future<SharedPantryRepository?> _signedIn(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final now = container.read(sharedPantryRepositoryProvider);
  if (now != null) return now;
  await showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (_) => const _SignInSheet(),
  );
  return container.read(sharedPantryRepositoryProvider);
}

class _SignInSheet extends ConsumerWidget {
  const _SignInSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(sharedPantryRepositoryProvider, (_, repo) {
      if (repo != null) Navigator.pop(context);
    });
    final theme = Theme.of(context);
    return SheetScaffold(
      title: 'Share a pantry',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'One list of the food at home, for you and the people you live '
            'with. When one of you uses the milk up, everyone sees it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          const ContinueWithGoogle(),
        ],
      ),
    );
  }
}

int _mineCount(ProviderContainer c) => (c.read(pantryItemsProvider).value ?? [])
    .where(PantryChoice.mine.has)
    .length;

/// New shared pantry: its name, and whether your food goes in and your
/// meals use it. Then shows it, with Invite.
Future<void> newPantryInteractive(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = await _signedIn(context);
  if (repo == null || !context.mounted) return;
  final id = await showAppSheet<String>(
    context,
    scrollControlled: true,
    builder: (_) => _NewSheet(repo: repo, mine: _mineCount(container)),
  );
  if (id == null) return;
  container.read(pickedPantryProvider.notifier).pick(PantryChoice.shared(id));
  final pantry = await repo.pantry(id);
  if (pantry == null) return;
  showSnackOn(
    messenger,
    'Made ${pantry.name}',
    actionLabel: 'Invite',
    onAction: () => _invite(messenger, pantry),
  );
}

class _NewSheet extends StatefulWidget {
  const _NewSheet({required this.repo, required this.mine});

  final SharedPantryRepository repo;

  /// How much is in My pantry.
  final int mine;

  @override
  State<_NewSheet> createState() => _NewSheetState();
}

class _NewSheetState extends State<_NewSheet> {
  final _name = TextEditingController();
  late bool _bring = widget.mine > 0;
  bool _use = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await widget.repo.create(
        name: _name.text,
        bringMine: _bring,
        useForMyMeals: _use,
      );
      if (mounted) Navigator.pop(context, id);
    } on SharedPlanException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_busy && _name.text.trim().isNotEmpty;
    return SheetScaffold(
      title: 'New shared pantry',
      avoidKeyboard: true,
      actions: [
        FilledButton(
          onPressed: ready ? _create : null,
          child: const Text('Create'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => ready ? _create() : null,
            decoration: InputDecoration(
              labelText: 'Name',
              hintText: 'Apartment',
              errorText: _error,
              counterText: '',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          if (widget.mine > 0)
            _BringSwitch(
              count: widget.mine,
              initial: _bring,
              onChanged: (v) => _bring = v,
            ),
          _UseSwitch(initial: _use, onChanged: (v) => _use = v),
        ],
      ),
    );
  }
}

/// Join with a code, with the same two choices; your food stays yours
/// unless you say so (it may be someone else's home).
Future<void> joinPantryInteractive(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = await _signedIn(context);
  if (repo == null || !context.mounted) return;
  final mine = _mineCount(container);
  var bring = false, use = true;
  final id = await showAppSheet<String>(
    context,
    scrollControlled: true,
    builder: (_) => JoinCodeSheet(
      join: (code) => repo.join(code, bringMine: bring, useForMyMeals: use),
      extra: [
        const SizedBox(height: 8),
        if (mine > 0)
          _BringSwitch(
            count: mine,
            initial: bring,
            onChanged: (v) => bring = v,
          ),
        _UseSwitch(initial: use, onChanged: (v) => use = v),
      ],
    ),
  );
  if (id == null) return;
  container.read(pickedPantryProvider.notifier).pick(PantryChoice.shared(id));
  final pantry = await repo.pantry(id);
  showSnackOn(messenger, 'Joined ${pantry?.name ?? 'the pantry'}');
}

class _BringSwitch extends StatelessWidget {
  const _BringSwitch({
    required this.count,
    required this.initial,
    required this.onChanged,
  });

  final int count;
  final bool initial;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => _SwitchRow(
    title: 'Bring my ${plural(count, 'item')}',
    subtitle: 'Moves everything in My pantry into it',
    initial: initial,
    onChanged: onChanged,
  );
}

class _UseSwitch extends StatelessWidget {
  const _UseSwitch({required this.initial, required this.onChanged});

  final bool initial;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => _SwitchRow(
    title: 'Use it for my meals',
    subtitle:
        'Your shopping list checks it, and marking a meal Made takes from it',
    initial: initial,
    onChanged: onChanged,
  );
}

/// A switch that keeps its own state and reports it.
class _SwitchRow extends StatefulWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.initial,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool initial;
  final ValueChanged<bool> onChanged;

  @override
  State<_SwitchRow> createState() => _SwitchRowState();
}

class _SwitchRowState extends State<_SwitchRow> {
  late bool _on = widget.initial;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(widget.title),
    subtitle: Text(widget.subtitle),
    value: _on,
    onChanged: (v) {
      setState(() => _on = v);
      widget.onChanged(v);
    },
  );
}

// ---------------------------------------------------------------------
// Invite, people, name, leave, stop sharing.

Future<void> invitePantryPeople(BuildContext context, SharedPantryRow p) =>
    _invite(ScaffoldMessenger.of(context), p);

/// The share sheet with the invite; without one, the clipboard.
Future<void> _invite(
  ScaffoldMessengerState messenger,
  SharedPantryRow p,
) async {
  final text = pantryInviteText(p);
  if (await ShareReceiver.shareText(text, subject: p.name)) return;
  await Clipboard.setData(ClipboardData(text: text));
  showSnackOn(messenger, 'Invite copied: ${codeText(p.inviteCode)}');
}

enum _PeopleAction { invite, leave, stop }

/// Who's in it, Invite, then Leave (or Stop sharing for the last one).
Future<void> showPantryPeople(BuildContext context, SharedPantryRow p) async {
  final action = await showAppSheet<_PeopleAction>(
    context,
    scrollControlled: true,
    builder: (_) => _PeopleSheet(pantry: p),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _PeopleAction.invite:
      await invitePantryPeople(context, p);
    case _PeopleAction.leave:
      await leavePantryInteractive(context, p);
    case _PeopleAction.stop:
      await stopSharingInteractive(context, p);
  }
}

class _PeopleSheet extends ConsumerWidget {
  const _PeopleSheet({required this.pantry});

  final SharedPantryRow pantry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(pantryPeopleProvider(pantry.id)).value ?? const [];
    void close(_PeopleAction a) => Navigator.pop(context, a);
    return SheetScaffold(
      title: 'People',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in people)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: PersonAvatar(profileId: p.profileId, name: p.name),
              title: Text(p.name.isEmpty ? 'Someone' : p.name),
              subtitle: p.isMe ? const Text('You') : null,
            ),
          const Divider(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_add_alt),
            title: const Text('Invite people'),
            subtitle: Text('Code ${codeText(pantry.inviteCode)}'),
            onTap: () => close(_PeopleAction.invite),
          ),
          if (people.length > 1)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout),
              title: const Text('Leave pantry'),
              subtitle: const Text('The food stays for the others'),
              onTap: () => close(_PeopleAction.leave),
            )
          else if (people.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: const Text('Stop sharing'),
              subtitle: const Text('The food moves to My pantry'),
              onTap: () => close(_PeopleAction.stop),
            ),
        ],
      ),
    );
  }
}

Future<void> renamePantryInteractive(
  BuildContext context,
  SharedPantryRow p,
) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final typed = await askText(
    context,
    title: 'Change name',
    hint: 'Apartment',
    initial: p.name,
    action: 'Save',
  );
  final repo = container.read(sharedPantryRepositoryProvider);
  if (typed == null || typed == p.name || repo == null) return;
  // The server takes at most 80 characters.
  final name = typed.characters.take(80).toString();
  await _try(messenger, () => repo.rename(p.id, name));
}

/// Leaves it: the food stays for the others (D-290). Undo joins again.
Future<void> leavePantryInteractive(
  BuildContext context,
  SharedPantryRow p,
) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = container.read(sharedPantryRepositoryProvider);
  if (repo == null) return;
  await _try(messenger, () async {
    await repo.leave(p.id);
    showSnackOn(
      messenger,
      'Left ${p.name}. The food stays there.',
      actionLabel: 'Undo',
      onAction: () => _try(messenger, () => repo.join(p.inviteCode)),
    );
  });
}

/// The last one in it stops sharing: the food moves to My pantry.
Future<void> stopSharingInteractive(
  BuildContext context,
  SharedPantryRow p,
) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = container.read(sharedPantryRepositoryProvider);
  if (repo == null) return;
  await _try(messenger, () async {
    final moved = await repo.stopSharing(p.id);
    showSnackOn(
      messenger,
      moved.isEmpty
          ? 'Stopped sharing ${p.name}'
          : 'Stopped sharing ${p.name}. The food is in My pantry.',
      actionLabel: 'Undo',
      onAction: () => _try(messenger, () => repo.undoStopSharing(p.id, moved)),
    );
  });
}

/// Does [action], or says why it couldn't.
Future<void> _try(
  ScaffoldMessengerState messenger,
  Future<void> Function() action,
) async {
  try {
    await action();
  } on SharedPlanException catch (e) {
    showSnackOn(messenger, e.message);
  }
}

// ---------------------------------------------------------------------
// Which pantry a plan uses (D-279, D-290).

/// Picks the pantry your own meals use ([sharedPlanId] null), or the
/// shared plan [planName]'s on this phone.
Future<void> pickPantryFor(
  BuildContext context, {
  required String? sharedPlanId,
  String? planName,
}) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  // One field, so "same as your meals" (null) isn't the sheet closed.
  final picked = await showAppSheet<({PantryChoice? choice})>(
    context,
    scrollControlled: true,
    builder: (_) => _PickSheet(sharedPlanId: sharedPlanId, planName: planName),
  );
  if (picked == null) return;
  await container
      .read(pantryRepositoryProvider)
      .pick(sharedPlanId, picked.choice);
  final shared = container.read(sharedPantriesProvider).value ?? const [];
  final what = planName ?? 'Your meals';
  final uses = planName == null ? 'use' : 'uses';
  showSnackOn(messenger, switch (picked.choice) {
    null => '$what uses the same pantry as your meals',
    PantryChoice(isNone: true) => '$what $uses no pantry',
    final c => '$what $uses ${pantryName(c, shared)}',
  });
}

class _PickSheet extends ConsumerWidget {
  const _PickSheet({required this.sharedPlanId, required this.planName});

  final String? sharedPlanId;
  final String? planName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final shared = ref.watch(sharedPantriesProvider).value ?? const [];
    final picks = ref.watch(pantryChoicesProvider).value;
    if (picks == null) return const SizedBox(height: 160);
    final plan = sharedPlanId;
    final now = plan != null && !picks.picked(plan)
        ? null
        : picks.forPlan(plan);
    Widget tile(PantryChoice? c, String title, {String? subtitle}) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        c == now ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: c == now ? theme.colorScheme.primary : null,
      ),
      selected: c == now,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: () => Navigator.pop(context, (choice: c)),
    );
    return SheetScaffold(
      title: 'Pantry for ${planName ?? 'your meals'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            plan == null
                ? 'Your shopping list checks it, and marking a meal Made '
                      'takes from it.'
                : 'For the dishes you make: your shopping list checks it, and '
                      'marking one Made takes from it. The others pick their '
                      'own.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          if (plan != null)
            tile(
              null,
              'Same as your meals',
              subtitle: pantryName(picks.own, shared),
            ),
          tile(PantryChoice.mine, myPantryName),
          for (final p in shared) tile(PantryChoice.shared(p.id), p.name),
          tile(
            PantryChoice.none,
            'None',
            subtitle: 'Everything goes on the list',
          ),
        ],
      ),
    );
  }
}
