import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/boards/boards.dart';
import '../common/sheets.dart' show unfocus;
import '../library/home_view.dart';
import '../library/social_parts.dart';
import '../library/social_providers.dart';
import 'board_parts.dart';
import 'board_picker.dart';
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
    final hint = 'Search ${board?.name ?? 'posts and boards'}';
    return Scaffold(
      appBar: AppBar(
        titleSpacing: searching ? null : 16,
        title: searching
            ? SocialSearchField(
                controller: _search,
                hint: hint,
                autofocus: true,
                onChanged: _typed,
              )
            : _SearchButton(
                hint: hint,
                onTap: () => ref.read(boardSearchProvider.notifier).set(true),
              ),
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
            child: _Posts(
              key: ValueKey(asked),
              asked: asked,
              board: board,
              found: asked.query.isEmpty
                  ? const []
                  : findBoards(boards, asked.query),
            ),
          ),
        ],
      ),
    );
  }
}

/// Looks like the search box, in the title's place, so it can't be missed
/// (D-323); a tap starts the search. The bottom bar already says "Boards".
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                const SizedBox(width: 12),
                Icon(Icons.search, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(color: color),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// All, a few boards ([chipBoards]), how many more there are, then [+].
/// Press and hold a board for its menu.
class _BoardChips extends ConsumerWidget {
  const _BoardChips({required this.boards, required this.shown});

  final List<Board> boards;
  final Board? shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pick = ref.read(pickedBoardProvider.notifier).pick;
    final chips = chipBoards(
      boards,
      opened: ref.watch(boardsOpenedProvider).value ?? const [],
      shown: shown?.id,
    );
    final more = boards.where((b) => !b.hidden && !chips.contains(b)).length;
    return SizedBox(
      height: 48,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          spacing: 8,
          children: [
            _Chip(
              key: const ValueKey('all'),
              label: 'All',
              selected: shown == null,
              onSelected: (_) => pick(null),
            ),
            for (final b in chips)
              _Chip(
                key: ValueKey(b.id),
                label: b.name,
                selected: b.id == shown?.id,
                // Again: back to All.
                onSelected: (on) => pick(on ? b.id : null),
                onLongPress: () => showBoardMenu(context, b),
              ),
            if (more > 0)
              ActionChip(
                avatar: const Icon(Icons.search, size: 18),
                label: Text('$more more'),
                tooltip: 'Find a board',
                onPressed: () => showAllBoards(context),
              ),
            ActionChip(
              label: const Icon(Icons.add, size: 18),
              tooltip: 'Make a board',
              onPressed: () => showBoardEditor(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// A chip that comes into sight once it's picked, also from a list.
class _Chip extends StatefulWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.onLongPress,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final VoidCallback? onLongPress;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  @override
  void initState() {
    super.initState();
    if (widget.selected) _show();
  }

  @override
  void didUpdateWidget(_Chip old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _show();
  }

  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    unawaited(
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 200),
      ),
    );
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPress: widget.onLongPress,
    child: ChoiceChip(
      label: Text(widget.label),
      showCheckmark: false,
      selected: widget.selected,
      onSelected: widget.onSelected,
    ),
  );
}

class _Posts extends ConsumerWidget {
  const _Posts({
    super.key,
    required this.asked,
    required this.board,
    required this.found,
  });

  final PostsAsked asked;
  final Board? board;

  /// The boards that match the search, above the posts that do.
  final List<Board> found;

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
          if (found.isNotEmpty)
            SliverToBoxAdapter(
              child: _FoundBoards(found: found, query: asked.query),
            ),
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
      ? SocialMessage(
          icon: Icons.search_off,
          title: found.isEmpty ? 'Nothing found' : 'No posts found',
          text: 'Try another word.',
        )
      : const SocialMessage(
          icon: Icons.forum_outlined,
          title: 'No posts here yet',
          text: 'Ask something, or tell what you cooked.',
        );
}

/// The boards a search found, a few at first; a tap opens one and ends the
/// search.
class _FoundBoards extends ConsumerWidget {
  const _FoundBoards({required this.found, required this.query});

  final List<Board> found;
  final String query;

  static const _few = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label('Boards'),
        for (final b in found.take(_few))
          BoardRow(
            board: b,
            onTap: () {
              unfocus();
              ref.read(pickedBoardProvider.notifier).pick(b.id);
              ref.read(boardSearchProvider.notifier).set(false);
            },
          ),
        if (found.length > _few)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: TextButton(
                onPressed: () => showAllBoards(context, search: query),
                child: Text('All ${found.length} boards'),
              ),
            ),
          ),
        const Divider(),
        label('Posts'),
      ],
    );
  }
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
