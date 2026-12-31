import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/share_receiver.dart';
import '../../../data/providers.dart';
import '../../../domain/planner/day.dart';
import '../../../domain/sharing/social.dart' show Person;
import '../../common/sheets.dart';
import '../../common/snack.dart';
import '../../library/social_providers.dart'
    show askFriendsAgain, myFriendsProvider;
import '../../pantry/shared_pantry.dart' show pickPantryFor;
import '../period_sheets.dart' show DateRow;
import '../plan_format.dart';
import 'shared_format.dart';
import 'shared_parts.dart';
import 'shared_providers.dart';

/// The sheets of shared plans (PLAN_5c1): new, change, join, invite,
/// people, and the list of plans.

/// The longest a shared plan can be, in days.
const maxSharedPlanDays = 31;

// ---------------------------------------------------------------------
// The list of plans (the plan bar's ▾).

sealed class SharedPlanChoice {
  const SharedPlanChoice();
}

class ShowSharedPlan extends SharedPlanChoice {
  const ShowSharedPlan(this.id);
  final String id;
}

class NewSharedPlan extends SharedPlanChoice {
  const NewSharedPlan();
}

class JoinSharedPlan extends SharedPlanChoice {
  const JoinSharedPlan();
}

/// A row's ⋮ (D-435).
class SharedPlanOption extends SharedPlanChoice {
  const SharedPlanOption(this.plan, this.action);
  final SharedPlanRow plan;
  final SharedPlanAction action;
}

/// Every shared plan you're in, then "New shared plan" and "Join with a
/// code". Each row's ⋮ has the plan's options: the sheet closes first, so
/// what they open and say isn't behind it.
Future<SharedPlanChoice?> pickSharedPlan(
  BuildContext context, {
  required List<SharedPlanRow> plans,
  required String? shownId,
}) => showAppSheet<SharedPlanChoice>(
  context,
  scrollControlled: true,
  builder: (ctx) => SheetScaffold(
    title: 'Shared plans',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in plans)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              p.id == shownId ? Icons.check_circle : Icons.group_outlined,
              color: p.id == shownId ? Theme.of(ctx).colorScheme.primary : null,
            ),
            title: Text(p.name),
            subtitle: p.name == planDates(p) ? null : Text(planDates(p)),
            trailing: SharedPlanMenu(
              plan: p,
              tooltip: 'Options for ${p.name}',
              onPicked: (a) => Navigator.pop(ctx, SharedPlanOption(p, a)),
            ),
            onTap: () => Navigator.pop(ctx, ShowSharedPlan(p.id)),
          ),
        if (plans.isNotEmpty) const Divider(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.add),
          title: const Text('New shared plan'),
          onTap: () => Navigator.pop(ctx, const NewSharedPlan()),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.login),
          title: const Text('Join with a code'),
          onTap: () => Navigator.pop(ctx, const JoinSharedPlan()),
        ),
      ],
    ),
  ),
);

// ---------------------------------------------------------------------
// A plan's ⋮ menu.

enum SharedPlanAction { invite, people, pantry, edit, leave, delete }

/// What you can do with [plan]: the same menu on the Shared tab and on
/// each row of the list of plans. The owner can leave too once someone
/// else is in it (D-435).
class SharedPlanMenu extends ConsumerWidget {
  const SharedPlanMenu({
    super.key,
    required this.plan,
    required this.tooltip,
    required this.onPicked,
  });

  final SharedPlanRow plan;
  final String tooltip;
  final ValueChanged<SharedPlanAction> onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = plan.ownerId == ref.watch(meIdProvider);
    final people = ref.watch(sharedPeopleProvider(plan.id)).value ?? const [];
    PopupMenuItem<SharedPlanAction> item(SharedPlanAction a, String text) =>
        PopupMenuItem(value: a, child: Text(text));
    return PopupMenuButton<SharedPlanAction>(
      tooltip: tooltip,
      onSelected: onPicked,
      itemBuilder: (_) => [
        item(SharedPlanAction.invite, 'Invite people'),
        item(SharedPlanAction.people, 'People'),
        item(SharedPlanAction.pantry, 'Pantry for this plan'),
        if (owner) item(SharedPlanAction.edit, 'Change name and dates'),
        if (!owner || people.length > 1)
          item(SharedPlanAction.leave, 'Leave plan'),
        if (owner) item(SharedPlanAction.delete, 'Delete plan'),
      ],
    );
  }
}

/// Does what was picked in [plan]'s menu.
Future<void> runSharedPlanAction(
  BuildContext context,
  SharedPlanAction action, {
  required SharedPlanRepository repo,
  required SharedPlanRow plan,
  required Day today,
}) => switch (action) {
  SharedPlanAction.invite => invitePeople(context, plan),
  SharedPlanAction.people => showPeopleSheet(context, repo: repo, plan: plan),
  SharedPlanAction.pantry => pickPantryFor(
    context,
    sharedPlanId: plan.id,
    planName: plan.name,
  ),
  SharedPlanAction.edit => editSharedPlanInteractive(
    context,
    repo: repo,
    plan: plan,
    today: today,
  ),
  SharedPlanAction.leave => leavePlanInteractive(
    context,
    repo: repo,
    plan: plan,
  ),
  SharedPlanAction.delete => deletePlanInteractive(
    context,
    repo: repo,
    plan: plan,
  ),
};

// ---------------------------------------------------------------------
// New shared plan, and Change name and dates.

/// New shared plan: a name (blank: the dates), first and last day, and
/// with [myMeals] above 0 (Mine's "Share these days…") a switch to bring
/// your meals on those days. Returns the new plan's id; null when closed.
Future<String?> newSharedPlanInteractive(
  BuildContext context, {
  required SharedPlanRepository repo,
  required Day today,
  PlanPeriod? days,
  int myMeals = 0,
}) => showAppSheet<String>(
  context,
  scrollControlled: true,
  builder: (ctx) => _PlanSheet(
    title: days == null ? 'New shared plan' : 'Share these days',
    action: 'Create',
    today: today,
    name: '',
    days: days ?? PlanPeriod(today, today.add(6)),
    myMeals: myMeals,
    save: (name, start, end, bring) =>
        repo.create(name: name, start: start, end: end, bringMyMeals: bring),
  ),
);

/// Change name and dates (the owner only). True when saved.
Future<bool> editSharedPlanInteractive(
  BuildContext context, {
  required SharedPlanRepository repo,
  required SharedPlanRow plan,
  required Day today,
}) async {
  final saved = await showAppSheet<String>(
    context,
    scrollControlled: true,
    builder: (ctx) => _PlanSheet(
      title: 'Change name and dates',
      action: 'Save',
      today: today,
      name: plan.name == planDates(plan) ? '' : plan.name,
      days: PlanPeriod(plan.startDay, plan.endDay),
      save: (name, start, end, _) async {
        await repo.update(plan.id, name: name, start: start, end: end);
        return plan.id;
      },
    ),
  );
  return saved != null;
}

class _PlanSheet extends StatefulWidget {
  const _PlanSheet({
    required this.title,
    required this.action,
    required this.today,
    required this.name,
    required this.days,
    required this.save,
    this.myMeals = 0,
  });

  final String title;
  final String action;
  final Day today;
  final String name;
  final PlanPeriod days;
  final int myMeals;

  /// Does it; returns the plan's id. Throws [SharedPlanException].
  final Future<String> Function(String name, Day start, Day end, bool bring)
  save;

  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  late final _name = TextEditingController(text: widget.name);
  late Day _start = widget.days.start;
  late Day _end = widget.days.end;
  late bool _bring = widget.myMeals > 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start.localMidnight,
      firstDate: widget.today.add(-60).localMidnight,
      lastDate: widget.today.add(365).localMidnight,
      helpText: 'First day',
    );
    if (picked == null || !mounted) return;
    final length = _end.difference(_start);
    setState(() {
      _start = Day.of(picked);
      _end = _start.add(length);
    });
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end.localMidnight,
      firstDate: _start.localMidnight,
      lastDate: _start.add(maxSharedPlanDays - 1).localMidnight,
      helpText: 'Last day',
    );
    if (picked == null || !mounted) return;
    setState(() => _end = Day.of(picked));
  }

  Future<void> _done() async {
    unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await widget.save(_name.text, _start, _end, _bring);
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
    final theme = Theme.of(context);
    return SheetScaffold(
      title: widget.title,
      avoidKeyboard: true,
      actions: [
        FilledButton(
          onPressed: _busy ? null : _done,
          child: Text(widget.action),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Name',
              hintText: SharedPlanRepository.datesName(_start, _end),
              helperText: 'Blank: the dates',
              border: const OutlineInputBorder(),
            ),
          ),
          DateRow(label: 'First day', day: _start, onTap: _pickStart),
          DateRow(label: 'Last day', day: _end, onTap: _pickEnd),
          if (widget.myMeals > 0)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Bring my ${plural(widget.myMeals, 'meal')}'),
              subtitle: const Text(
                "Someone still has to say they'll make each one",
              ),
              value: _bring,
              onChanged: (v) => setState(() => _bring = v),
            ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Join with a code.

/// The code box (capitals and the dash filled in), Paste and Join.
/// Returns the plan's id; null when closed.
Future<String?> joinSharedPlanInteractive(
  BuildContext context, {
  required SharedPlanRepository repo,
}) => showAppSheet<String>(
  context,
  scrollControlled: true,
  builder: (ctx) => JoinCodeSheet(join: repo.join),
);

/// The code box with Paste and Join, for a shared plan or a shared pantry
/// (5c-3), whose own switches go under it ([extra]).
class JoinCodeSheet extends StatefulWidget {
  const JoinCodeSheet({
    super.key,
    required this.join,
    this.extra = const [],
    this.title = 'Join with a code',
    this.action = 'Join',
    this.text = 'The code is in the invite: 8 letters and numbers.',
  });

  final String title;
  final String action;
  final String text;

  /// Joins with the code; returns what the sheet closes with (the plan's
  /// id). Throws [SharedPlanException] or, for a friend's code (5d),
  /// [SocialException].
  final Future<String> Function(String code) join;
  final List<Widget> extra;

  @override
  State<JoinCodeSheet> createState() => _JoinCodeSheetState();
}

class _JoinCodeSheetState extends State<JoinCodeSheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.replaceAll('-', '').length == 8;

  void _set(String text) {
    final code = typedCode(text);
    _code.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    setState(() => _error = null);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || !mounted) return;
    // A whole invite pasted: the code is its last word.
    final words = text.trim().split(RegExp(r'\s+'));
    _set(words.isEmpty ? text : words.last);
  }

  Future<void> _join() async {
    unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await widget.join(_code.text);
      if (mounted) Navigator.pop(context, id);
    } on SharedPlanException catch (e) {
      _failed(e.message);
    } on SocialException catch (e) {
      _failed(e.message);
    }
  }

  void _failed(String why) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = why;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SheetScaffold(
      title: widget.title,
      avoidKeyboard: true,
      actions: [
        FilledButton(
          onPressed: _busy || !_complete ? null : _join,
          child: Text(widget.action),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text(
            widget.text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 2),
            inputFormatters: [
              TextInputFormatter.withFunction((_, next) {
                final code = typedCode(next.text);
                return TextEditingValue(
                  text: code,
                  selection: TextSelection.collapsed(offset: code.length),
                );
              }),
            ],
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _complete && !_busy ? _join() : null,
            decoration: InputDecoration(
              hintText: 'K7QM-4X2P',
              errorText: _error,
              border: const OutlineInputBorder(),
              suffixIcon: TextButton(
                onPressed: _busy ? null : _paste,
                child: const Text('Paste'),
              ),
            ),
          ),
          ...widget.extra,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Invite, leave, delete.

/// Your friends, each with Invite, and Send a code for anyone else (5h,
/// D-345).
Future<void> invitePeople(BuildContext context, SharedPlanRow plan) async {
  final byCode = await showAppSheet<bool>(
    context,
    scrollControlled: true,
    builder: (ctx) => _InviteSheet(plan: plan),
  );
  if (byCode == true && context.mounted) await _sendCode(context, plan);
}

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet({required this.plan});

  final SharedPlanRow plan;

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  /// Asked (true) or taken back (false) here, on top of what the server
  /// said when the sheet opened.
  final _changed = <String, bool>{};
  final _busy = <String>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    // Someone may have become a friend since.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) askFriendsAgain(ref);
    });
  }

  Future<void> _set(Person person, {required bool invited}) async {
    final repo = ref.read(sharedPlanRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _busy.add(person.id);
      _error = null;
    });
    try {
      invited
          ? await repo.invite(widget.plan.id, person.id)
          : await repo.uninvite(widget.plan.id, person.id);
      _changed[person.id] = invited;
    } on SharedPlanException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy.remove(person.id));
  }

  void _again() {
    ref
      ..invalidate(myFriendsProvider)
      ..invalidate(planInvitedProvider(widget.plan.id));
  }

  Widget _friend(Person p, {required bool onPlan, required bool invited}) {
    final busy = _busy.contains(p.id);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(profileId: p.id, name: p.name),
      title: Text(
        p.name.isEmpty ? 'Someone' : p.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: p.username == null ? null : Text('@${p.username}'),
      trailing: onPlan
          ? const Text('On the plan')
          : invited
          ? Tooltip(
              message: 'Take the invite back',
              child: TextButton.icon(
                onPressed: busy ? null : () => _set(p, invited: false),
                icon: const Icon(Icons.check),
                label: const Text('Invited'),
              ),
            )
          : FilledButton.tonal(
              onPressed: busy ? null : () => _set(p, invited: true),
              child: const Text('Invite'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final plan = widget.plan;
    final mine = ref.watch(myFriendsProvider);
    final asked = ref.watch(planInvitedProvider(plan.id));
    final onPlan = {
      for (final p
          in ref.watch(sharedPeopleProvider(plan.id)).value ?? const [])
        p.profileId,
    };
    final failed = mine.value == null
        ? mine.error
        : asked.value == null
        ? asked.error
        : null;
    final friends = mine.value?.friends;
    final invited = asked.value;
    return SheetScaffold(
      title: 'Invite to ${plan.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (failed != null) ...[
            Text('$failed', style: muted),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _again,
                child: const Text('Try again'),
              ),
            ),
          ] else if (friends == null || invited == null)
            const LinearProgressIndicator()
          else if (friends.isEmpty)
            Text(
              'Friends you add in Recipes → Friends show up here.',
              style: muted,
            )
          else
            for (final p in friends)
              _friend(
                p,
                onPlan: onPlan.contains(p.id),
                invited: _changed[p.id] ?? invited.contains(p.id),
              ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                error,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const Divider(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.share),
            title: const Text('Send a code'),
            subtitle: Text("${codeText(plan.inviteCode)}, for anyone else"),
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
  }
}

/// Opens the share sheet with the invite. Without one (tests), the invite
/// goes to the clipboard instead.
Future<void> _sendCode(BuildContext context, SharedPlanRow plan) async {
  final messenger = ScaffoldMessenger.of(context);
  final text = inviteText(plan);
  if (await ShareReceiver.shareText(text, subject: plan.name)) return;
  await Clipboard.setData(ClipboardData(text: text));
  showSnackOn(messenger, 'Invite copied: ${codeText(plan.inviteCode)}');
}

/// Leaves [plan]; the dishes you were eating stay on your plan as copies.
/// Its owner first says who takes over (D-435); with one other person in
/// it, that's them, and it only asks if you're sure. Says it's done, or
/// why it couldn't.
Future<void> leavePlanInteractive(
  BuildContext context, {
  required SharedPlanRepository repo,
  required SharedPlanRow plan,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // As it is now: its owner or people may have changed since the menu
  // was drawn.
  final people = await repo.people(plan.id);
  final ownerId = (await repo.plan(plan.id) ?? plan).ownerId;
  final others = [
    for (final p in people)
      if (!p.isMe) p,
  ];
  PlanPerson? next;
  if (people.any((p) => p.isMe && p.profileId == ownerId) &&
      others.isNotEmpty) {
    if (!context.mounted) return;
    next = others.length == 1
        ? await _sureToLeave(context, plan, others.single)
        : await _pickNextOwner(context, plan, others);
    if (next == null) return;
  }
  try {
    await repo.leave(plan.id, newOwner: next?.profileId);
    showSnackOn(
      messenger,
      next == null
          ? 'Left ${plan.name}. What you were eating is on your plan.'
          : 'Left ${plan.name}. ${firstName(next.name)} owns it now.',
    );
  } on SharedPlanException catch (e) {
    showSnackOn(messenger, e.message);
  }
}

/// "Leave Game night?": [next], the only other one in it, will own it.
/// Returns them; null when cancelled.
Future<PlanPerson?> _sureToLeave(
  BuildContext context,
  SharedPlanRow plan,
  PlanPerson next,
) => showDialog<PlanPerson>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: Text('Leave ${plan.name}?'),
    content: Text(
      '${firstName(next.name)} will own it. What you were eating stays on '
      'your plan.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(ctx, next),
        child: const Text('Leave'),
      ),
    ],
  ),
);

/// "Who takes over?": a tap on someone picks them, and you leave. Null
/// when closed.
Future<PlanPerson?> _pickNextOwner(
  BuildContext context,
  SharedPlanRow plan,
  List<PlanPerson> others,
) => showAppSheet<PlanPerson>(
  context,
  scrollControlled: true,
  builder: (ctx) => SheetScaffold(
    title: 'Who takes over?',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tap who will own ${plan.name}, and you leave it. What you were '
          'eating stays on your plan.',
          style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        for (final p in others)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: PersonAvatar(profileId: p.profileId, name: p.name),
            title: Text(p.name.isEmpty ? 'Someone' : p.name),
            onTap: () => Navigator.pop(ctx, p),
          ),
      ],
    ),
  ),
);

/// Asks "Delete Game night for everyone?", then deletes it, with Undo.
Future<void> deletePlanInteractive(
  BuildContext context, {
  required SharedPlanRepository repo,
  required SharedPlanRow plan,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final sure = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete ${plan.name} for everyone?'),
      content: const Text("Its meals go from everyone's plan."),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (sure != true) return;
  try {
    await repo.delete(plan.id);
    showSnackOn(
      messenger,
      'Deleted ${plan.name}',
      actionLabel: 'Undo',
      onAction: () async {
        try {
          await repo.restore(plan.id);
        } on SharedPlanException catch (e) {
          showSnackOn(messenger, e.message);
        }
      },
    );
  } on SharedPlanException catch (e) {
    showSnackOn(messenger, e.message);
  }
}

// ---------------------------------------------------------------------
// People.

enum _PeopleAction { invite, leave, delete }

/// The plan's people: avatar, name, Owner/You. The owner can hand the
/// plan to someone else. Invite, then Leave plan (unless it's yours and
/// you're alone in it) and, for the owner, Delete plan.
Future<void> showPeopleSheet(
  BuildContext context, {
  required SharedPlanRepository repo,
  required SharedPlanRow plan,
}) async {
  final action = await showAppSheet<_PeopleAction>(
    context,
    scrollControlled: true,
    builder: (ctx) => _PeopleSheet(planId: plan.id, repo: repo),
  );
  if (action == null || !context.mounted) return;
  // The plan as it is now: its owner may have changed meanwhile.
  final current = await repo.plan(plan.id) ?? plan;
  if (!context.mounted) return;
  switch (action) {
    case _PeopleAction.invite:
      await invitePeople(context, current);
    case _PeopleAction.leave:
      await leavePlanInteractive(context, repo: repo, plan: current);
    case _PeopleAction.delete:
      await deletePlanInteractive(context, repo: repo, plan: current);
  }
}

class _PeopleSheet extends ConsumerWidget {
  const _PeopleSheet({required this.planId, required this.repo});

  final String planId;
  final SharedPlanRepository repo;

  Future<void> _makeOwner(
    BuildContext context,
    SharedPlanRow plan,
    PlanPerson person,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = firstName(person.name);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Make $name the owner?'),
        content: Text(
          '$name will be able to change the plan or delete it, and you '
          "won't.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Make owner'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await repo.makeOwner(plan.id, person.profileId);
      showSnackOn(messenger, '$name owns ${plan.name} now');
    } on SharedPlanException catch (e) {
      showSnackOn(messenger, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = (ref.watch(sharedPlansProvider).value ?? const [])
        .where((p) => p.id == planId)
        .firstOrNull;
    final people = ref.watch(sharedPeopleProvider(planId)).value ?? const [];
    final meId = ref.watch(meIdProvider);
    if (plan == null) return const SizedBox(height: 160);
    final owner = plan.ownerId == meId;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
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
              subtitle: Text(
                [
                  if (p.profileId == plan.ownerId) 'Owner',
                  if (p.isMe) 'You',
                ].join(' · '),
                style: TextStyle(color: muted),
              ),
              trailing: owner && !p.isMe
                  ? PopupMenuButton<void>(
                      tooltip: 'Options for ${firstName(p.name)}',
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          onTap: () => _makeOwner(context, plan, p),
                          child: const Text('Make owner'),
                        ),
                      ],
                    )
                  : null,
            ),
          const Divider(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_add_alt),
            title: const Text('Invite people'),
            subtitle: const Text('Your friends, or anyone with a code'),
            onTap: () => Navigator.pop(context, _PeopleAction.invite),
          ),
          if (!owner || people.length > 1)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout),
              title: const Text('Leave plan'),
              subtitle: const Text('What you were eating stays on your plan'),
              onTap: () => Navigator.pop(context, _PeopleAction.leave),
            ),
          if (owner)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete plan'),
              subtitle: const Text("Its meals go from everyone's plan"),
              onTap: () => Navigator.pop(context, _PeopleAction.delete),
            ),
        ],
      ),
    );
  }
}
