import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/sharing/social.dart';
import '../plan/plan_format.dart' show plural;
import '../plan/shared/shared_format.dart';
import '../plan/shared/shared_parts.dart';
import '../recipe/recipe_screen.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// Someone's page (5d, D-301): their recipes you may see, and being
/// friends. Your own shows what others see.
class PersonScreen extends ConsumerWidget {
  const PersonScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(personPageProvider(id));
    final page = async.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          page == null
              ? ''
              : page.person.status == FriendStatus.me
              ? 'My page'
              : page.person.name,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => pullAgain(ref, personPageProvider(id).future),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (page != null)
              ..._page(page)
            else if (async.hasError)
              SocialMessage.failed(
                async.error!,
                onRetry: () => ref.invalidate(personPageProvider(id)),
              )
            else if (async.isLoading)
              socialLoading
            else
              // Signed out while it was open.
              const SocialMessage(
                icon: Icons.person_off_outlined,
                title: "You're not signed in",
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _page(PersonPage page) {
    final p = page.person;
    final name = firstName(p.name);
    final me = p.status == FriendStatus.me;
    return [
      SliverToBoxAdapter(child: _Header(page: page)),
      if (page.recipes.isNotEmpty)
        OtherRecipeGrid(recipes: page.recipes, showOwner: false, mine: me)
      else if (!p.canLook)
        SocialMessage(
          icon: Icons.lock_outline,
          title: "$name's account is private",
          text: 'Only friends can see their recipes.',
        )
      else
        SocialMessage(
          icon: Icons.restaurant_menu,
          title: me ? 'Others see no recipes of yours' : 'No recipes to show',
        ),
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.page});

  final PersonPage page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = page.person;
    final me = p.status == FriendStatus.me;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          PersonAvatar(profileId: p.id, name: p.name, size: 56),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, style: theme.textTheme.titleMedium),
                if (p.username case final u?)
                  Text('@$u', style: theme.textTheme.bodyMedium),
                Text(
                  me
                      ? '${plural(page.recipes.length, 'recipe')} '
                            '${p.isPrivate ? 'your friends' : 'others'} can see'
                      : p.canLook
                      ? plural(page.recipes.length, 'recipe')
                      : 'Private account',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (!me) ...[const SizedBox(width: 8), FriendButton(person: p)],
        ],
      ),
    );
  }
}

/// Add friend, Asked, Accept, or Friends: what you can do with [person].
class FriendButton extends ConsumerStatefulWidget {
  const FriendButton({super.key, required this.person});

  final Person person;

  @override
  ConsumerState<FriendButton> createState() => _FriendButtonState();
}

class _FriendButtonState extends ConsumerState<FriendButton> {
  bool _busy = false;

  Future<void> _do(Future<Person> Function(SocialRepository) action) async {
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    await trySocial(messenger, () => action(social));
    if (!mounted) return;
    setState(() => _busy = false);
    refreshFriends(ref);
  }

  /// Asks first: becoming friends again needs them (D-301).
  Future<void> _unfriend() async {
    final name = firstName(widget.person.name);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stop being friends with $name?'),
        content: const Text(
          "You won't see each other's friends-only recipes any more. What "
          'you saved stays.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove friend'),
          ),
        ],
      ),
    );
    if (sure == true && mounted) await _do((s) => s.remove(widget.person.id));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    VoidCallback? unlessBusy(VoidCallback f) => _busy ? null : f;
    return switch (p.status) {
      FriendStatus.none => FilledButton.icon(
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add friend'),
        onPressed: unlessBusy(() => _do((s) => s.request(p.id))),
      ),
      FriendStatus.sent => OutlinedButton(
        onPressed: unlessBusy(() => _do((s) => s.remove(p.id))),
        child: const Text('Cancel request'),
      ),
      FriendStatus.received => FilledButton(
        onPressed: unlessBusy(() => _do((s) => s.accept(p.id))),
        child: const Text('Accept'),
      ),
      FriendStatus.friend => OutlinedButton.icon(
        icon: const Icon(Icons.check),
        label: const Text('Friends'),
        onPressed: unlessBusy(_unfriend),
      ),
      FriendStatus.me => const SizedBox.shrink(),
    };
  }
}

/// Someone else's recipe, opened from a tile: fetched, then the usual
/// recipe page. Offline, one opened before still opens.
class BrowsedRecipeScreen extends ConsumerStatefulWidget {
  const BrowsedRecipeScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<BrowsedRecipeScreen> createState() =>
      _BrowsedRecipeScreenState();
}

class _BrowsedRecipeScreenState extends ConsumerState<BrowsedRecipeScreen> {
  bool _ready = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    if (_error != null) setState(() => _error = null);
    final social = ref.read(socialRepositoryProvider);
    final recipes = ref.read(recipeRepositoryProvider);
    Object? error;
    try {
      if (social == null) throw const SocialException("You're not signed in.");
      await social.open(widget.id);
    } on SocialException catch (e) {
      if (!e.offline || await recipes.loadRecipe(widget.id) == null) error = e;
    }
    if (!mounted) return;
    setState(() {
      _error = error;
      _ready = error == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return RecipeScreen(id: widget.id);
    return Scaffold(
      appBar: AppBar(),
      body: CustomScrollView(
        slivers: [
          if (_error case final e?)
            SocialMessage.failed(e, onRetry: _open)
          else
            socialLoading,
        ],
      ),
    );
  }
}
