import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/boards/boards.dart';
import '../../domain/boards/reply_tree.dart';
import '../common/snack.dart';
import '../library/post_photos.dart';
import '../library/social_parts.dart';
import '../library/social_providers.dart';
import '../plan/plan_format.dart' show plural;
import 'board_parts.dart';
import 'board_providers.dart';
import 'board_sheets.dart';

/// A post and its replies (5f, D-322).
class BoardPostScreen extends ConsumerStatefulWidget {
  const BoardPostScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<BoardPostScreen> createState() => _BoardPostScreenState();
}

class _BoardPostScreenState extends ConsumerState<BoardPostScreen> {
  /// Replies folded or opened by hand.
  final _tapped = <String>{};

  void _fold(String id) =>
      setState(() => _tapped.remove(id) || _tapped.add(id));

  /// Takes something down, with Undo, which works after this page closed.
  Future<bool> _remove({
    required String said,
    required Future<void> Function(BoardRepository) remove,
    required Future<void> Function(BoardRepository) restore,
  }) async {
    final app = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(boardRepositoryProvider);
    if (repo == null) return false;
    if (!await trySocial(messenger, () => remove(repo))) return false;
    showSnackOn(
      messenger,
      said,
      actionLabel: 'Undo',
      onAction: () async {
        await trySocial(messenger, () => restore(repo));
        refreshBoards(app, post: widget.id);
      },
    );
    return true;
  }

  Future<void> _removePost(BoardPost post) async {
    final app = ProviderScope.containerOf(context, listen: false);
    final gone = await _remove(
      said: post.mine ? 'Post deleted' : 'Post taken down',
      remove: (r) => r.removePost(post.id),
      restore: (r) => r.restorePost(post.id),
    );
    if (!gone) return;
    if (mounted) context.pop();
    // Not this page's own thread: it would only say the post is gone.
    refreshBoards(app);
  }

  Future<void> _removeReply(BoardReply reply) async {
    final app = ProviderScope.containerOf(context, listen: false);
    final gone = await _remove(
      said: reply.mine ? 'Reply deleted' : 'Reply taken down',
      remove: (r) => r.removeReply(reply.id),
      restore: (r) => r.restoreReply(reply.id),
    );
    if (gone) refreshBoards(app, post: widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(boardThreadProvider(widget.id));
    final error = async.hasError && !async.isLoading ? async.error : null;
    // Offline, what was there stays; gone from the server, it goes.
    final thread = error == null || (error is SocialException && error.offline)
        ? async.value
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(thread?.post.boardName ?? ''),
        actions: [
          if (thread?.post case final post? when post.canRemove)
            PopupMenuButton<VoidCallback>(
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                if (post.mine)
                  PopupMenuItem(
                    value: () => context.push(Paths.editBoardPost(post.id)),
                    child: const ListTile(
                      leading: Icon(Icons.edit),
                      title: Text('Edit'),
                    ),
                  ),
                PopupMenuItem(
                  value: () => _removePost(post),
                  child: ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: Text(post.mine ? 'Delete' : 'Take down'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => pullAgain(ref, boardThreadProvider(widget.id).future),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (thread != null) ...[
              if (error != null) SliverToBoxAdapter(child: OldNews(error)),
              ..._thread(context, thread),
            ] else if (error != null)
              SocialMessage.failed(
                error,
                offlineText: 'Boards need the internet.',
                onRetry: () => ref.invalidate(boardThreadProvider(widget.id)),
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
      bottomNavigationBar: thread == null
          ? null
          : _ReplyBar(onTap: () => showReplySheet(context, postId: widget.id)),
    );
  }

  List<Widget> _thread(BuildContext context, BoardThread thread) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final post = thread.post;
    final rows = replyTree(thread.replies, tapped: _tapped);
    final people = {
      for (final a in [
        post.author,
        for (final r in thread.replies) r.author,
      ].nonNulls)
        ?a.username: a.id,
    };
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        sliver: SliverList.list(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: AuthorLine(
                author: post.author,
                at: post.createdAt,
                edited: post.edited,
                avatar: 28,
              ),
            ),
            const SizedBox(height: 4),
            Text(post.title, style: theme.textTheme.titleLarge),
            if (post.text.isNotEmpty) ...[
              const SizedBox(height: 8),
              PostText(post.text, people: people),
            ],
            if (post.photos.isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: PostPhotos(
                    // From the first again when they changed.
                    key: ValueKey(post.photos.join(' ')),
                    photos: post.photos,
                    title: post.title,
                    onTap: (i) => showPhotos(context, post.photos, first: i),
                  ),
                ),
              ),
            ],
            if (post.recipe case final recipe?) ...[
              const SizedBox(height: 12),
              PostRecipeCard(recipe: recipe),
            ],
            Row(
              children: [
                Transform.translate(
                  offset: const Offset(-10, 0),
                  child: VoteButtons(
                    id: post.id,
                    votes: post.votes,
                    mine: post.mine,
                  ),
                ),
                Icon(Icons.chat_bubble_outline, size: 16, color: muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    plural(post.replies, 'reply', 'replies'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(color: muted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SliverToBoxAdapter(child: Divider(height: 1)),
      if (rows.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'No replies yet',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => _ReplyTile(
              key: ValueKey(rows[i].reply.id),
              row: rows[i],
              postId: widget.id,
              people: people,
              onFold: () => _fold(rows[i].reply.id),
              onRemove: () => _removeReply(rows[i].reply),
            ),
          ),
        ),
    ];
  }
}

/// One reply, moved right under what it answers. Its side line folds it.
class _ReplyTile extends StatelessWidget {
  const _ReplyTile({
    super.key,
    required this.row,
    required this.postId,
    required this.people,
    required this.onFold,
    required this.onRemove,
  });

  final ReplyRow row;
  final String postId;
  final Map<String, String> people;
  final VoidCallback onFold;
  final VoidCallback onRemove;

  static const _step = 14.0;
  static const _line = 24.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final left = row.indent * _step;
    return Stack(
      children: [
        // The lines of what's above it go on past it.
        for (var i = 0; i < row.indent; i++)
          Positioned(
            left: i * _step + _line / 2,
            top: 0,
            bottom: 0,
            width: 1,
            child: ColoredBox(color: scheme.outlineVariant),
          ),
        Padding(
          padding: EdgeInsets.only(left: left + _line),
          child: row.folded ? _folded(context) : _open(context),
        ),
        Positioned(
          left: left,
          top: 0,
          bottom: 0,
          width: _line,
          child: Semantics(
            button: true,
            label: row.folded ? 'Open this reply' : 'Fold this reply',
            child: InkWell(
              onTap: onFold,
              child: Center(
                child: Container(
                  width: 2,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  color: scheme.outline,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _folded(BuildContext context) {
    final theme = Theme.of(context);
    final r = row.reply;
    return InkWell(
      onTap: onFold,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 8, 10),
        child: Text(
          [
            r.deleted ? 'Deleted' : authorLabel(r.author),
            if (startsFolded(r)) 'voted down',
            if (row.under > 0) plural(row.under, 'reply', 'replies'),
            'tap to open',
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _open(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final r = row.reply;
    if (r.deleted) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 8, 10),
        child: Text(
          'Deleted',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: muted,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthorLine(
            author: r.author,
            at: r.createdAt,
            edited: r.edited,
            after: row.answers == null
                ? null
                : 'answers ${authorLabel(row.answers)}',
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: PostText(r.text, people: people),
          ),
          // Wraps with large text on a deep reply.
          Transform.translate(
            offset: const Offset(-10, 0),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                VoteButtons(
                  id: r.id,
                  votes: r.votes,
                  mine: r.mine,
                  isReply: true,
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: muted,
                  ),
                  onPressed: () =>
                      showReplySheet(context, postId: postId, answers: r),
                  child: const Text('Reply'),
                ),
                if (r.canRemove)
                  PopupMenuButton<VoidCallback>(
                    icon: Icon(Icons.more_horiz, size: 20, color: muted),
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      if (r.mine)
                        PopupMenuItem(
                          value: () =>
                              showReplySheet(context, postId: postId, edit: r),
                          child: const ListTile(
                            leading: Icon(Icons.edit),
                            title: Text('Edit'),
                          ),
                        ),
                      PopupMenuItem(
                        value: onRemove,
                        child: ListTile(
                          leading: const Icon(Icons.delete_outline),
                          title: Text(r.mine ? 'Delete' : 'Take down'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Always at hand under the replies.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Material(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Text(
                  'Write a reply',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
