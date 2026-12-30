import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/share_receiver.dart';
import '../../data/providers.dart';
import '../../domain/sharing/social.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/shared/shared_format.dart';
import '../plan/shared/shared_parts.dart';
import '../plan/shared/shared_sheets.dart';
import 'home_view.dart' show SocialSignIn;
import 'social_parts.dart';
import 'social_providers.dart';

/// What Send my code sends.
String friendCodeText(String code) =>
    "Add me as a friend in Meal Planner to see each other's recipes: "
    'Library → Friends → ⋮ → Type a code: ${codeText(code)}';

Future<void> sendFriendCode(BuildContext context, String code) async {
  final messenger = ScaffoldMessenger.of(context);
  final text = friendCodeText(code);
  if (await ShareReceiver.shareText(text, subject: 'Meal Planner')) return;
  await Clipboard.setData(ClipboardData(text: text));
  showSnackOn(messenger, 'Copied: ${codeText(code)}');
}

/// The code box; then you're friends at once (D-301).
Future<void> addFriendByCode(BuildContext context, WidgetRef ref) async {
  final social = ref.read(socialRepositoryProvider);
  if (social == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final name = await showAppSheet<String>(
    context,
    scrollControlled: true,
    builder: (ctx) => JoinCodeSheet(
      title: 'Add a friend',
      action: 'Add',
      text: "Your friend's code: 8 letters and numbers.",
      join: (code) async => (await social.addByCode(code)).name,
    ),
  );
  if (name == null || !context.mounted) return;
  refreshFriends(ref);
  showSnackOn(messenger, "You and ${firstName(name)} are friends now");
}

/// Asks first, as the old code may be on its way to someone.
Future<void> makeNewCode(BuildContext context, WidgetRef ref) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Make a new code?'),
      content: const Text(
        'The old one stops working. Your friends stay your friends.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('New code'),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final social = ref.read(socialRepositoryProvider);
  if (social == null) return;
  if (await trySocial(messenger, social.newCode) && context.mounted) {
    ref.invalidate(myFriendsProvider);
  }
}

enum _FriendsAction { typeCode, sendCode, newCode, myPage }

/// The ⋮ in the app bar on Friends (D-340): friend codes and your own page,
/// so the tab itself is only people.
class FriendsMenu extends ConsumerWidget {
  const FriendsMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Not there until the server has answered once.
    final code = ref.watch(myFriendsProvider).value?.code;
    final me = ref.watch(meProfileProvider).value;
    PopupMenuItem<_FriendsAction> item(
      _FriendsAction action,
      IconData icon,
      String title, {
      String? subtitle,
      bool enabled = true,
    }) => PopupMenuItem(
      value: action,
      enabled: enabled,
      child: ListTile(
        enabled: enabled,
        leading: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
      ),
    );
    return PopupMenuButton<_FriendsAction>(
      tooltip: 'Friend codes and my page',
      onOpened: unfocus,
      onSelected: (action) {
        switch (action) {
          case _FriendsAction.typeCode:
            addFriendByCode(context, ref);
          case _FriendsAction.sendCode:
            if (code != null) sendFriendCode(context, code);
          case _FriendsAction.newCode:
            makeNewCode(context, ref);
          case _FriendsAction.myPage:
            if (me != null) context.push(Paths.person(me.id));
        }
      },
      itemBuilder: (context) => [
        item(
          _FriendsAction.typeCode,
          Icons.dialpad,
          'Type a code',
          subtitle: "You're friends right away",
        ),
        item(
          _FriendsAction.sendCode,
          Icons.share,
          'Send my code',
          subtitle: code == null ? null : codeText(code),
          enabled: code != null,
        ),
        item(
          _FriendsAction.newCode,
          Icons.refresh,
          'Make a new code',
          enabled: code != null,
        ),
        if (me != null)
          item(
            _FriendsAction.myPage,
            Icons.person_outline,
            'My page',
            subtitle: 'What others see',
          ),
      ],
    );
  }
}

/// Library → Friends (5d, D-306): a search for people, and under it who's
/// asking and your friends. A tap on someone opens their page, with their
/// recipes. Codes and your own page are in [FriendsMenu].
class LibraryFriendsView extends ConsumerStatefulWidget {
  const LibraryFriendsView({super.key});

  @override
  ConsumerState<LibraryFriendsView> createState() => _LibraryFriendsViewState();
}

class _LibraryFriendsViewState extends ConsumerState<LibraryFriendsView> {
  final _search = TextEditingController();
  Timer? _debounce;

  /// What the server was asked for: the box, half a second after typing
  /// stops.
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    setState(() {}); // friends match as you type
    _debounce?.cancel();
    final query = text.trim();
    if (searchWords(query).length < 2) {
      _query = '';
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _query = query);
    });
  }

  Future<void> _do(Future<Person> Function(SocialRepository) action) async {
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (await trySocial(messenger, () => action(social)) && mounted) {
      refreshFriends(ref);
    }
  }

  void _open(Person p) {
    unfocus();
    context.push(Paths.person(p.id));
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(socialRepositoryProvider) == null) {
      return const SocialSignIn(
        title: 'Add your friends',
        text: "Look through each other's recipes and save the ones you like.",
      );
    }
    final async = ref.watch(myFriendsProvider);
    final mine = async.value;
    final typed = _search.text.trim();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SocialSearchField(
            controller: _search,
            hint: 'Search people',
            onChanged: _onSearch,
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () {
              ref.invalidate(peopleSearchProvider);
              return pullAgain(ref, myFriendsProvider.future);
            },
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (typed.isNotEmpty)
                  SliverList.list(children: _found(mine, typed))
                else if (mine != null)
                  SliverList.list(children: _all(mine))
                else if (async.hasError)
                  SocialMessage.failed(
                    async.error!,
                    onRetry: () => ref.invalidate(myFriendsProvider),
                  )
                else
                  socialLoading,
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  /// The username, which tells two people with one name apart, so it's
  /// never cut off; and what else there is to say.
  Widget? _under(Person p) {
    final lines = [
      if (p.username case final u?) '@$u',
      if (p.status == FriendStatus.received)
        'Wants to be friends'
      else if (p.status == FriendStatus.none && p.isPrivate)
        'Private account',
    ];
    if (lines.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final l in lines) Text(l)],
    );
  }

  Widget _person(Person p) => ListTile(
    key: ValueKey(p.id),
    leading: PersonAvatar(profileId: p.id, name: p.name),
    title: Text(
      p.name.isEmpty ? 'Someone' : p.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: _under(p),
    trailing: switch (p.status) {
      FriendStatus.received => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'No',
            icon: const Icon(Icons.close),
            onPressed: () => _do((s) => s.remove(p.id)),
          ),
          IconButton.filled(
            tooltip: 'Accept',
            // A ListTile colors the icons in it: dark on dark here.
            style: IconButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            icon: const Icon(Icons.check),
            onPressed: () => _do((s) => s.accept(p.id)),
          ),
        ],
      ),
      FriendStatus.sent => const Text('Asked'),
      FriendStatus.none => TextButton(
        onPressed: () => _do((s) => s.request(p.id)),
        child: const Text('Add'),
      ),
      FriendStatus.friend || FriendStatus.me => null,
    },
    onTap: () => _open(p),
  );

  /// People you're friends with or have a request with, under headings.
  List<Widget> _known(List<Person> people) => [
    for (final (status, heading) in const [
      (FriendStatus.received, 'Friend requests'),
      (FriendStatus.friend, 'Friends'),
      (FriendStatus.sent, 'Waiting for an answer'),
    ])
      if (people.where((p) => p.status == status).toList() case final some
          when some.isNotEmpty) ...[
        _heading(heading),
        for (final p in some) _person(p),
      ],
  ];

  List<Widget> _all(MyFriends mine) => [
    ..._known(mine.people),
    if (mine.people.isEmpty) _NoFriendsYet(code: mine.code),
  ];

  List<Widget> _found(MyFriends? mine, String typed) {
    final known = [
      for (final p in mine?.people ?? const <Person>[])
        if (p.matches(typed)) p,
    ];
    final ids = {for (final p in known) p.id};
    final others = _query.isEmpty
        ? null
        : ref.watch(peopleSearchProvider(_query));
    // What the server found for the last pause in typing, if it still fits.
    final more = [
      for (final p in others?.value ?? const <Person>[])
        if (!ids.contains(p.id) && p.matches(typed)) p,
    ];
    return [
      ..._known(known),
      if (more.isNotEmpty) ...[
        _heading('Other people'),
        for (final p in more) _person(p),
      ],
      if (searchWords(typed).length < 2)
        const ListTile(dense: true, title: Text('Type 2 letters or more'))
      else if (others?.error case final e?)
        ListTile(dense: true, title: Text('$e'))
      else if (_query != typed || (others?.isLoading ?? true))
        const Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(),
        )
      else if (known.isEmpty && more.isEmpty)
        ListTile(dense: true, title: Text('Nobody called "$typed"')),
    ];
  }
}

/// Nobody yet: what the box above is for, and the codes without opening
/// the menu.
class _NoFriendsYet extends ConsumerWidget {
  const _NoFriendsYet({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 24),
      child: Column(
        children: [
          Icon(Icons.group_add_outlined, size: 48, color: muted),
          const SizedBox(height: 12),
          Text('Add your first friend', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Search for their name above, or use a code. A tap on someone '
            'shows their recipes.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => sendFriendCode(context, code),
            icon: const Icon(Icons.share),
            label: const Text('Send my code'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => addFriendByCode(context, ref),
            child: const Text('Type a code'),
          ),
        ],
      ),
    );
  }
}
