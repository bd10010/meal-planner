import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/sharing/browse_filter.dart';
import '../../domain/sharing/social.dart';
import '../common/sheets.dart';
import '../plan/plan_format.dart' show plural;
import '../plan/shared/shared_format.dart';
import '../plan/shared/shared_parts.dart';
import '../recipe/recipe_screen.dart';
import 'filter_parts.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// Someone's page (5d, D-301): being friends, and their recipes you may
/// see, with a search and filters as under Mine (D-306). Your own shows
/// what others see.
class PersonScreen extends ConsumerStatefulWidget {
  const PersonScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends ConsumerState<PersonScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _header = GlobalKey();
  BrowseFilter _filter = const BrowseFilter();

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Shows [filter]'s recipes from the first one, with the search box
  /// staying where it is.
  void _set(BrowseFilter filter) {
    setState(() => _filter = filter);
    final top = _header.currentContext?.size?.height ?? 0;
    if (_scroll.hasClients && _scroll.offset > top) _scroll.jumpTo(top);
  }

  void _clear() {
    _search.clear();
    _set(const BrowseFilter());
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(personPageProvider(widget.id));
    final page = async.value;
    return Scaffold(
      appBar: AppBar(
        // The search box stays under it while scrolling: one color.
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        scrolledUnderElevation: 0,
        title: Text(
          page == null
              ? ''
              : page.person.status == FriendStatus.me
              ? 'My page'
              : page.person.name,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => pullAgain(ref, personPageProvider(widget.id).future),
        child: CustomScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (page != null)
              ..._page(page)
            else if (async.hasError)
              SocialMessage.failed(
                async.error!,
                onRetry: () => ref.invalidate(personPageProvider(widget.id)),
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
      SliverToBoxAdapter(
        child: _Header(key: _header, page: page),
      ),
      if (page.all.isNotEmpty)
        ..._recipes(page, me: me)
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

  /// The search and filters, which stay on screen, and what's left.
  List<Widget> _recipes(PersonPage page, {required bool me}) {
    final likes = ref.watch(likeChangesProvider);
    final found = _filter.isEmpty
        ? page.recipes
        : oncePerName([
            for (final r in page.all)
              if (_filter.matches(r, liked: (likes[r.id] ?? r.likes).mine)) r,
          ]);
    return [
      PinnedHeaderSliver(
        child: _AlwaysOnScreen(
          child: Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: SocialSearchField(
                    controller: _search,
                    hint: 'Search recipes or ingredients',
                    onChanged: (text) => _set(_filter.copyWith(search: text)),
                  ),
                ),
                _chips(page, me: me),
                if (!_filter.isEmpty)
                  ResultsLine(count: found.length, onClear: _clear),
              ],
            ),
          ),
        ),
      ),
      if (found.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: NoMatches(onClear: _clear),
        )
      else
        OtherRecipeGrid(recipes: found, showOwner: false, mine: me),
    ];
  }

  /// Mine's chips, with the ones you like in place of your favorites, and
  /// only the tags these recipes have.
  Widget _chips(PersonPage page, {required bool me}) => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      children: [
        if (!me) ...[
          FilterChip(
            avatar: Icon(
              _filter.likedOnly ? Icons.favorite : Icons.favorite_border,
            ),
            showCheckmark: false,
            label: const Text('Liked'),
            selected: _filter.likedOnly,
            onSelected: (on) => _set(_filter.copyWith(likedOnly: on)),
          ),
          const SizedBox(width: 8),
        ],
        FilterMenuChip(
          label: switch (_filter.maxMinutes) {
            null => 'Time',
            final m => 'Less than ${formatMinutes(m)}',
          },
          selected: _filter.maxMinutes != null,
          onTap: () => showAppSheet<void>(
            context,
            builder: (ctx) => ReadyInSheet(
              current: _filter.maxMinutes,
              onPick: (m) => _set(_filter.copyWith(maxMinutes: () => m)),
            ),
          ),
        ),
        for (final kind in const [
          TagKind.cuisine,
          TagKind.method,
          TagKind.mealType,
        ])
          if (tagChoices(page.all, kind) case final choices
              when choices.isNotEmpty) ...[
            const SizedBox(width: 8),
            FilterMenuChip(
              label: switch (_filter.tags[kind]?.length ?? 0) {
                0 => kind.label,
                final n => '${kind.label} · $n',
              },
              selected: _filter.tags[kind]?.isNotEmpty ?? false,
              onTap: () => _pickTags(kind, choices),
            ),
          ],
      ],
    ),
  );

  Future<void> _pickTags(
    TagKind kind,
    List<({String key, String name})> choices,
  ) => showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SheetScaffold(
        title: kind.label,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in choices)
              FilterChip(
                label: Text(c.name),
                selected: _filter.hasTag(kind, c.key),
                onSelected: (_) {
                  _set(_filter.toggleTag(kind, c.key));
                  setSheet(() {});
                },
              ),
          ],
        ),
      ),
    ),
  );
}

/// For a pinned header with a text box: a tap in the box asks to scroll it
/// into view, and the list would jump to where the header started (L-313).
/// Pinned, it's in view already.
class _AlwaysOnScreen extends SingleChildRenderObjectWidget {
  const _AlwaysOnScreen({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAlwaysOnScreen();
}

class _RenderAlwaysOnScreen extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {}
}

class _Header extends StatelessWidget {
  const _Header({super.key, required this.page});

  final PersonPage page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = page.person;
    final me = p.status == FriendStatus.me;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
