import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/share_receiver.dart';
import '../../../data/providers.dart';
import '../../../domain/planner/day.dart';
import '../../common/sheets.dart';
import '../../common/snack.dart';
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

/// Every shared plan you're in, then "New shared plan" and "Join with a
/// code".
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
                "They go on the shared plan. Nobody's making them until "
                "someone says so.",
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

/// Opens the share sheet with the invite. Without one (tests), the invite
/// goes to the clipboard instead.
Future<void> invitePeople(BuildContext context, SharedPlanRow plan) async {
  final messenger = ScaffoldMessenger.of(context);
  final text = inviteText(plan);
  if (await ShareReceiver.shareText(text, subject: plan.name)) return;
  await Clipboard.setData(ClipboardData(text: text));
  showSnackOn(messenger, 'Invite copied: ${codeText(plan.inviteCode)}');
}

/// Leaves [plan]; the dishes you were eating stay on your plan as copies.
/// Says so, or why it couldn't.
Future<void> leavePlanInteractive(
  BuildContext context, {
  required SharedPlanRepository repo,
  required SharedPlanRow plan,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await repo.leave(plan.id);
    showSnackOn(
      messenger,
      'Left ${plan.name}. What you were eating is on your plan.',
    );
  } on SharedPlanException catch (e) {
    showSnackOn(messenger, e.message);
  }
}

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
/// plan to someone else. Invite, then Leave plan or Delete plan.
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
            subtitle: Text('Code ${codeText(plan.inviteCode)}'),
            onTap: () => Navigator.pop(context, _PeopleAction.invite),
          ),
          if (owner)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete plan'),
              subtitle: const Text("Its meals go from everyone's plan"),
              onTap: () => Navigator.pop(context, _PeopleAction.delete),
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout),
              title: const Text('Leave plan'),
              subtitle: const Text('What you were eating stays on your plan'),
              onTap: () => Navigator.pop(context, _PeopleAction.leave),
            ),
        ],
      ),
    );
  }
}
