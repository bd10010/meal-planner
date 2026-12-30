import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/boards/boards.dart';
import '../common/sheets.dart';
import '../library/home_view.dart';
import '../library/social_parts.dart';
import '../library/social_providers.dart';
import '../plan/plan_format.dart' show plural;
import 'board_parts.dart';
import 'board_providers.dart';
import 'board_sheets.dart';

/// Discussion boards (5f, D-320, D-322): the posts of every board, or of
/// one.
class BoardsScreen extends ConsumerStatefulWidget {
  const BoardsScreen({super.key});

  @override
  ConsumerState<BoardsScreen> createState() => _BoardsScreenState();
}

class _BoardsScreenState extends ConsumerState<BoardsScreen> {
  final _search = TextEditingController();
  Timer? _wait;

  /// What the list was asked for: the box's text once typing pauses.
  String _query = '';

  @override
  void dispose() {
    _wait?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _typed(String text) {
    setState(() {}); // The box's clear button.
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(boardRepositoryProvider) == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Boards')),
        body: const SocialSignIn(
          title: 'Talk about cooking',
          text:
              'Sign in to ask questions, answer others and make boards of '
              'your own. Everyone who uses the app can read what you post.',
        ),
      );
    }
    final searching = ref.watch(boardSearchProvider);
    // Closed, here or with the back button: the box starts empty next time.
    ref.listen(boardSearchProvider, (_, on) {
      if (on) return;
      _wait?.cancel();
      _search.clear();
      setState(() => _query = '');
    });
    final boards = ref.watch(boardListProvider).value?.boards ?? const [];
    final board = shownBoardOf(boards, ref.watch(pickedBoardProvider));
    final asked = (
      board: board?.id,
      sort: ref.watch(boardSortProvider),
      query: searching ? _query : '',
    );
    return Scaffold(
      appBar: AppBar(
        title: searching
            ? SocialSearchField(
                controller: _search,
                hint: 'Search ${board?.name ?? 'posts'}',
                autofocus: true,
                onChanged: _typed,
              )
            : const Text('Boards'),
        leading: searching
            ? IconButton(
                tooltip: 'Close search',
                icon: const Icon(Icons.arrow_back),
                onPressed: () =>
                    ref.read(boardSearchProvider.notifier).set(false),
              )
            : null,
        actions: searching
            ? const [SizedBox(width: 8)]
            : [
                IconButton(
                  tooltip: 'Search posts',
                  icon: const Icon(Icons.search),
                  onPressed: () =>
                      ref.read(boardSearchProvider.notifier).set(true),
                ),
                IconButton(
                  tooltip: 'All boards',
                  icon: const Icon(Icons.format_list_bulleted),
                  onPressed: () => showAllBoards(context),
                ),
              ],
      ),
      body: Column(
        children: [
          _BoardChips(boards: boards, shown: board),
          Expanded(
            // A list of its own for each choice, from its first post.
            child: _Posts(key: ValueKey(asked), asked: asked, board: board),
          ),
        ],
      ),
    );
  }
}

/// All, then the boards, then [+]. Press and hold one for its menu.
class _BoardChips extends ConsumerWidget {
  const _BoardChips({required this.boards, required this.shown});

  final List<Board> boards;
  final Board? shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pick = ref.read(pickedBoardProvider.notifier).pick;
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          ChoiceChip(
            label: const Text('All'),
            showCheckmark: false,
            selected: shown == null,
            onSelected: (_) => pick(null),
          ),
          for (final b in boards)
            // A hidden one only while it's picked, from "All boards".
            if (!b.hidden || b.id == shown?.id) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onLongPress: () => showBoardMenu(context, b),
                child: ChoiceChip(
                  label: Text(b.name),
                  showCheckmark: false,
                  selected: b.id == shown?.id,
                  // Again: back to All.
                  onSelected: (on) => pick(on ? b.id : null),
                ),
              ),
            ],
          const SizedBox(width: 8),
          ActionChip(
            label: const Icon(Icons.add, size: 18),
            tooltip: 'Make a board',
            onPressed: () => showBoardEditor(context),
          ),
        ],
      ),
    );
  }
}

class _Posts extends ConsumerWidget {
  const _Posts({super.key, required this.asked, required this.board});

  final PostsAsked asked;
  final Board? board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(boardPostsProvider(asked));
    final page = async.value;
    final failed = async.hasError && !async.isLoading ? async.error : null;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(boardListProvider);
        await pullAgain(ref, boardPostsProvider(asked).future);
      },
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _Heading(board: board, sort: asked.sort),
          ),
          if (page != null) ...[
            if (failed != null) SliverToBoxAdapter(child: OldNews(failed)),
            if (page.posts.isEmpty)
              _empty(context)
            else ...[
              SliverList.separated(
                itemCount: page.posts.length,
                itemBuilder: (context, i) => PostTile(
                  key: ValueKey(page.posts[i].id),
                  post: page.posts[i],
                  showBoard: board == null,
                ),
                separatorBuilder: (_, _) => const Divider(height: 1),
              ),
              if (page.more)
                SliverToBoxAdapter(
                  // A new one for each page, so it asks again.
                  child: _More(key: ValueKey(page.posts.length), asked: asked),
                ),
              // Room for "+ Post".
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ] else if (async.isLoading)
            socialLoading
          else
            SocialMessage.failed(
              async.error!,
              offlineText: 'Boards need the internet.',
              onRetry: () => ref
                ..invalidate(boardListProvider)
                ..invalidate(boardPostsProvider(asked)),
            ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) => asked.query.isNotEmpty
      ? const SocialMessage(
          icon: Icons.search_off,
          title: 'Nothing found',
          text: 'Try another word.',
        )
      : const SocialMessage(
          icon: Icons.forum_outlined,
          title: 'No posts here yet',
          text: 'Ask something, or tell what you cooked.',
        );
}

/// What the board is about, how the posts are sorted, and its menu.
class _Heading extends ConsumerWidget {
  const _Heading({required this.board, required this.sort});

  final Board? board;
  final BoardSort sort;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final b = board;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (b != null && b.about.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 12),
              child: Text(
                b.about,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Row(
            children: [
              PopupMenuButton<BoardSort>(
                tooltip: 'Sort',
                initialValue: sort,
                onSelected: ref.read(boardSortProvider.notifier).pick,
                itemBuilder: (_) => [
                  for (final s in BoardSort.values)
                    PopupMenuItem(value: s, child: Text(s.label)),
                ],
                child: SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sort.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (b != null)
                IconButton(
                  tooltip: 'About this board',
                  icon: const Icon(Icons.more_vert),
                  onPressed: () => showBoardMenu(context, b),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// At the end of the list: gets the next posts once it comes in sight.
class _More extends ConsumerStatefulWidget {
  const _More({super.key, required this.asked});

  final PostsAsked asked;

  @override
  ConsumerState<_More> createState() => _MoreState();
}

class _MoreState extends ConsumerState<_More> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_get());
  }

  Future<void> _get() async {
    try {
      await ref.read(boardPostsProvider(widget.asked).notifier).more();
    } on SocialException {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Center(
      child: _failed
          ? OutlinedButton(
              onPressed: () {
                setState(() => _failed = false);
                unawaited(_get());
              },
              child: const Text("Couldn't load more. Try again"),
            )
          : const CircularProgressIndicator(),
    ),
  );
}

/// Every board, the hidden ones too: a tap opens one, the eye hides it.
Future<void> showAllBoards(BuildContext context) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => const _AllBoardsSheet(),
);

class _AllBoardsSheet extends ConsumerWidget {
  const _AllBoardsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(boardListProvider);
    final boards = async.value?.boards;
    return SheetScaffold(
      title: 'All boards',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (boards == null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: async.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : OutlinedButton(
                      onPressed: () => ref.invalidate(boardListProvider),
                      child: const Text("Couldn't load them. Try again"),
                    ),
            )
          else
            for (final b in boards)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(b.name),
                subtitle: Text(
                  [
                    if (b.about.isNotEmpty) b.about,
                    plural(b.posts, 'post'),
                    if (b.hidden) 'hidden',
                  ].join(' · '),
                ),
                trailing: IconButton(
                  tooltip: b.hidden ? 'Show in All' : 'Hide from All',
                  icon: Icon(
                    b.hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () => hideBoard(context, b, hide: !b.hidden),
                ),
                onTap: () {
                  ref.read(pickedBoardProvider.notifier).pick(b.id);
                  Navigator.pop(context);
                },
              ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add),
            title: const Text('Make a board'),
            onTap: () {
              final outer = Navigator.of(context, rootNavigator: true).context;
              Navigator.pop(context);
              showBoardEditor(outer);
            },
          ),
        ],
      ),
    );
  }
}

/// "+ Post" (in the shell's Scaffold, see `HomeShell`).
class BoardsFab extends StatelessWidget {
  const BoardsFab({super.key});

  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    icon: const Icon(Icons.add),
    label: const Text('Post'),
    onPressed: () {
      unfocus();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      context.push(Paths.newBoardPost());
    },
  );
}
