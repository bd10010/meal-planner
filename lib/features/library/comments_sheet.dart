import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/looks.dart';
import '../../data/providers.dart';
import '../../domain/sharing/social.dart';
import '../common/sheets.dart';
import '../plan/shared/shared_parts.dart' show PersonAvatar;
import 'social_format.dart';
import 'social_providers.dart';

/// Opens a recipe's or post's comments (5e, D-310): everyone's who may see
/// it, with a box to add one. [write]: ready to type. [onOpen]: from the
/// bell, where what they're about isn't behind the sheet.
Future<void> showComments(
  BuildContext context, {
  required SocialPlace place,
  bool write = false,
  VoidCallback? onOpen,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (_) => _CommentsSheet(place: place, write: write, onOpen: onOpen),
  );
  // What was added or taken away, for the page behind.
  container.invalidate(commentsProvider(place));
}

class _CommentsSheet extends ConsumerStatefulWidget {
  const _CommentsSheet({
    required this.place,
    required this.write,
    required this.onOpen,
  });

  final SocialPlace place;
  final bool write;
  final VoidCallback? onOpen;

  @override
  ConsumerState<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<_CommentsSheet> {
  final _text = TextEditingController();
  final _scroll = ScrollController();

  /// Written since the list was fetched.
  final _added = <SocialComment>[];

  /// Taken away since: they stay as a line with Undo, as a message at the
  /// bottom of the screen would be behind the sheet.
  final _removed = <String>{};

  /// The id of the comment being sent, kept while its text stays the same:
  /// trying again after a lost answer doesn't say it twice.
  String? _id;
  bool _sending = false;

  /// Why sending or deleting didn't work.
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<SocialComment> _all(List<SocialComment> fetched) {
    final there = {for (final c in fetched) c.id};
    return [
      ...fetched,
      for (final c in _added)
        if (!there.contains(c.id)) c,
    ];
  }

  void _tellCount() {
    final fetched = ref.read(commentsProvider(widget.place)).value;
    if (fetched == null) return;
    final count = _all(fetched).where((c) => !_removed.contains(c.id)).length;
    ref.read(commentCountsProvider.notifier).put(widget.place.id, count);
  }

  /// Runs [action]; when it can't be done, says why under the list.
  Future<bool> _try(Future<void> Function(SocialRepository) action) async {
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return false;
    try {
      await action(social);
      if (mounted) setState(() => _problem = null);
      return true;
    } on SocialException catch (e) {
      if (mounted) setState(() => _problem = e.message);
      return false;
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    await _try((social) async {
      final sent = await social.addComment(
        widget.place,
        body,
        id: _id ??= social.newCommentId(),
      );
      if (!mounted) return;
      _added.add(sent);
      _text.clear();
      _id = null;
    });
    if (!mounted) return;
    setState(() => _sending = false);
    _tellCount();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _remove(SocialComment c) async {
    setState(() => _removed.add(c.id));
    if (!await _try((s) => s.removeComment(c.id)) && mounted) {
      setState(() => _removed.remove(c.id));
    }
    if (mounted) _tellCount();
  }

  Future<void> _restore(SocialComment c) async {
    if (await _try((s) => s.restoreComment(c.id)) && mounted) {
      setState(() => _removed.remove(c.id));
      _tellCount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(commentsProvider(widget.place));
    final comments = async.value == null ? null : _all(async.value!);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // Always wrapped, or the box would lose focus as the keyboard opens
    // (L-127).
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85 - keyboard,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Comments', style: theme.textTheme.titleLarge),
                  ),
                  if (widget.onOpen case final open?)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        open();
                      },
                      child: Text(
                        widget.place.isPost ? 'Open post' : 'Open recipe',
                      ),
                    ),
                ],
              ),
            ),
            Flexible(
              child: switch (comments) {
                null when async.hasError => _Middle(
                  text: '${async.error}',
                  action: TextButton(
                    onPressed: () =>
                        ref.invalidate(commentsProvider(widget.place)),
                    child: const Text('Try again'),
                  ),
                ),
                null => const _Middle(child: CircularProgressIndicator()),
                [] => const _Middle(
                  text: 'No comments yet. Tried it? Say how it went.',
                ),
                final all => ListView.builder(
                  controller: _scroll,
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  itemCount: all.length,
                  itemBuilder: (context, i) => _removed.contains(all[i].id)
                      ? _RemovedLine(onUndo: () => _restore(all[i]))
                      : CommentLine(
                          comment: all[i],
                          onDelete: all[i].canDelete
                              ? () => _remove(all[i])
                              : null,
                        ),
                ),
              },
            ),
            if (_problem case final problem?)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text(
                  problem,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                controller: _text,
                autofocus: widget.write,
                minLines: 1,
                maxLines: 4,
                maxLength: maxCommentLength,
                // The count only near the end.
                buildCounter:
                    (
                      _, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => currentLength > maxCommentLength - 100
                    ? Text('$currentLength/$maxLength')
                    : null,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() => _id = null),
                // Keeps the keyboard up for the next one.
                onEditingComplete: _send,
                decoration: InputDecoration(
                  hintText: 'Write a comment',
                  filled: true,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: IconButton(
                    tooltip: 'Send comment',
                    icon: const Icon(Icons.send),
                    onPressed: _sending || _text.text.trim().isEmpty
                        ? null
                        : _send,
                  ),
                ).borderless,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Middle extends StatelessWidget {
  const _Middle({this.text, this.action, this.child});

  final String? text;
  final Widget? action;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?child,
        if (text case final t?)
          Text(
            t,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ?action,
      ],
    ),
  );
}

class _RemovedLine extends StatelessWidget {
  const _RemovedLine({required this.onUndo});

  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox(width: 44),
      Expanded(
        child: Text(
          'Comment deleted',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      TextButton(onPressed: onUndo, child: const Text('Undo')),
    ],
  );
}

/// One comment: who, what, how long ago. Their picture and name open their
/// page.
class CommentLine extends ConsumerWidget {
  const CommentLine({super.key, required this.comment, this.onDelete});

  final SocialComment comment;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final c = comment;
    void openPerson() {
      unfocus();
      context.push(Paths.person(c.authorId));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            customBorder: const CircleBorder(),
            onTap: openPerson,
            child: PersonAvatar(profileId: c.authorId, name: c.authorName),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: openPerson,
                  child: Text(
                    c.mine ? 'You' : c.authorName,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(c.body, style: theme.textTheme.bodyMedium),
                Text(
                  agoText(
                    c.createdAt,
                    ref.watch(clockProvider)(),
                    DateFormat.MMMd().format,
                  ),
                  style: muted,
                ),
              ],
            ),
          ),
          if (onDelete case final delete?)
            IconButton(
              tooltip: 'Delete comment',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: delete,
            ),
        ],
      ),
    );
  }
}
