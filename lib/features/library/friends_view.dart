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
import 'home_view.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// Library → Friends (5d, D-301): your friends' newest recipes. The list
/// of friends, requests and the search for people are in [FriendsPanel],
/// which opens from the side.
class LibraryFriendsView extends ConsumerWidget {
  const LibraryFriendsView({super.key, required this.onSearchPeople});

  /// Called before "Search" opens the panel, so it opens ready to type.
  final VoidCallback onSearchPeople;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(socialRepositoryProvider) == null) {
      return const SocialSignIn(
        title: 'Add your friends',
        text: "Look through each other's recipes and save the ones you like.",
      );
    }
    final mine = ref.watch(myFriendsProvider);
    final recipes = ref.watch(friendRecipesProvider);
    final friends = mine.value?.friends;
    void openPanel() => Scaffold.of(context).openEndDrawer();
    final error = mine.value == null ? mine.error : recipes.error;
    return RefreshIndicator(
      onRefresh: () {
        ref.invalidate(myFriendsProvider);
        return pullAgain(ref, friendRecipesProvider.future);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (mine.value case final m? when m.people.isNotEmpty)
            SliverToBoxAdapter(
              child: _FriendsRow(mine: m, onTap: openPanel),
            ),
          if (error != null && (friends == null || recipes.value == null))
            SocialMessage.failed(
              error,
              onRetry: () => ref
                ..invalidate(myFriendsProvider)
                ..invalidate(friendRecipesProvider),
            )
          else if (friends == null || recipes.value == null)
            socialLoading
          else if (friends.isEmpty)
            SocialMessage(
              icon: Icons.group_add_outlined,
              title: 'Add your first friend',
              text:
                  'Send them your code, or type in theirs. You can also '
                  'search for people by name.',
              actions: [
                FilledButton.icon(
                  icon: const Icon(Icons.share),
                  label: const Text('Send my code'),
                  onPressed: () => sendFriendCode(context, mine.value!.code),
                ),
                OutlinedButton(
                  onPressed: () => addFriendByCode(context, ref),
                  child: const Text('Type a code'),
                ),
                OutlinedButton(
                  onPressed: () {
                    onSearchPeople();
                    openPanel();
                  },
                  child: const Text('Search'),
                ),
              ],
            )
          else if (recipes.value!.isEmpty)
            const SocialMessage(
              icon: Icons.restaurant_menu,
              title: 'No recipes yet',
              text: "Your friends' recipes show up here.",
            )
          else
            OtherRecipeGrid(recipes: recipes.value!),
        ],
      ),
    );
  }
}

/// "Sam, Alex and 2 more", or who's asking: opens the panel.
class _FriendsRow extends StatelessWidget {
  const _FriendsRow({required this.mine, required this.onTap});

  final MyFriends mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final requests = mine.requests;
    final shown = requests.isNotEmpty
        ? requests
        : mine.friends.isNotEmpty
        ? mine.friends
        : mine.asked;
    return ListTile(
      leading: AvatarRow(
        size: 28,
        max: 3,
        people: [for (final p in shown) (profileId: p.id, name: p.name)],
      ),
      title: Text(
        requests.isNotEmpty
            ? requestsText(requests)
            : mine.friends.isEmpty
            ? 'Waiting for an answer'
            : friendsText(mine.friends),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: requests.isEmpty
            ? null
            : TextStyle(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// "Sam", "Sam and Alex", "Sam, Alex and 3 more".
String friendsText(List<Person> friends) {
  final names = [for (final p in friends) firstName(p.name)];
  return switch (names.length) {
    0 => 'No friends yet',
    1 => names.single,
    2 => '${names[0]} and ${names[1]}',
    3 => '${names[0]}, ${names[1]} and ${names[2]}',
    final n => '${names[0]}, ${names[1]} and ${n - 2} more',
  };
}

/// "Jo wants to be friends", "3 people want to be friends".
String requestsText(List<Person> requests) => requests.length == 1
    ? '${firstName(requests.single.name)} wants to be friends'
    : '${requests.length} people want to be friends';

/// What Send my code sends.
String friendCodeText(String code) =>
    "Add me as a friend in Meal Planner to see each other's recipes: "
    'Library → Friends → Type a code: ${codeText(code)}';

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

/// The panel from the side of the Friends tab: who's asking, your
/// friends, a search through them and then everyone, and your code.
class FriendsPanel extends ConsumerStatefulWidget {
  const FriendsPanel({super.key, this.autofocus = false});

  /// Opened to search: the keyboard comes up at once.
  final bool autofocus;

  @override
  ConsumerState<FriendsPanel> createState() => _FriendsPanelState();
}

class _FriendsPanelState extends ConsumerState<FriendsPanel> {
  final _search = TextEditingController();
  Timer? _debounce;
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

  Future<void> _newCode() async {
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
    if (sure != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    if (await trySocial(messenger, social.newCode) && mounted) {
      ref.invalidate(myFriendsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myFriendsProvider);
    final mine = async.value;
    final typed = _search.text.trim();
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: SocialSearchField(
                controller: _search,
                hint: 'Search people',
                autofocus: widget.autofocus,
                onChanged: _onSearch,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: typed.isNotEmpty
                    ? _found(mine, typed)
                    : mine == null
                    ? [
                        ListTile(
                          title: Text(
                            async.hasError
                                ? '${async.error}'
                                : 'Loading your friends…',
                          ),
                          trailing: async.hasError
                              ? TextButton(
                                  onPressed: () =>
                                      ref.invalidate(myFriendsProvider),
                                  child: const Text('Try again'),
                                )
                              : null,
                        ),
                      ]
                    : _all(mine),
              ),
            ),
          ],
        ),
      ),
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

  List<Widget> _all(MyFriends mine) {
    final me = ref.watch(meProfileProvider).value;
    return [
      if (mine.requests.isNotEmpty) ...[
        _heading('Friend requests'),
        for (final p in mine.requests) _person(p),
      ],
      _heading('Friends'),
      if (mine.friends.isEmpty)
        const ListTile(title: Text('No friends yet'), dense: true),
      for (final p in mine.friends) _person(p),
      if (mine.asked.isNotEmpty) ...[
        _heading('Waiting for an answer'),
        for (final p in mine.asked) _person(p),
      ],
      const Divider(height: 24),
      ListTile(
        leading: const Icon(Icons.dialpad),
        title: const Text('Type a code'),
        subtitle: const Text("A friend's: you're friends right away"),
        onTap: () => addFriendByCode(context, ref),
      ),
      ListTile(
        leading: const Icon(Icons.share),
        title: const Text('Send my code'),
        subtitle: Text(codeText(mine.code)),
        trailing: IconButton(
          tooltip: 'New code',
          icon: const Icon(Icons.refresh),
          onPressed: _newCode,
        ),
        onTap: () => sendFriendCode(context, mine.code),
      ),
      if (me != null)
        ListTile(
          leading: PersonAvatar(
            profileId: me.id,
            name: me.displayName,
            size: 24,
          ),
          title: const Text('My page'),
          subtitle: const Text('What others see'),
          onTap: () => context.push(Paths.person(me.id)),
        ),
    ];
  }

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
      if (known.isNotEmpty) ...[
        _heading('Friends'),
        for (final p in known) _person(p),
      ],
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
