import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/boards/boards.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../library/social_parts.dart';
import '../plan/plan_format.dart' show plural;
import 'board_providers.dart';

/// The sheets of Boards: a board's menu, making or changing one, and
/// writing a reply (5f).
///
/// They work through the [ProviderContainer], as Undo can come after the
/// page that asked has closed.

ProviderContainer _app(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false);

/// What you can do with [board].
Future<void> showBoardMenu(BuildContext context, Board board) =>
    showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (ctx) {
        void then(void Function() action) {
          Navigator.pop(ctx);
          action();
        }

        return SheetScaffold(
          title: board.name,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                [
                  if (board.about.isNotEmpty) board.about,
                  plural(board.posts, 'post'),
                ].join(' · '),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  board.hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                title: Text(board.hidden ? 'Show in All' : 'Hide from All'),
                subtitle: board.hidden
                    ? null
                    : const Text('For you only. "All boards" brings it back.'),
                onTap: () =>
                    then(() => hideBoard(context, board, hide: !board.hidden)),
              ),
              if (board.keeper) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.edit),
                  title: const Text('Change its name or line'),
                  onTap: () =>
                      then(() => showBoardEditor(context, board: board)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Delete board'),
                  onTap: () => then(() => _deleteBoard(context, board)),
                ),
              ],
            ],
          ),
        );
      },
    );

/// Leaves [board] out of All for you, or brings it back.
Future<void> hideBoard(
  BuildContext context,
  Board board, {
  required bool hide,
}) async {
  final app = _app(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = app.read(boardRepositoryProvider);
  if (repo == null) return;
  Future<bool> set(bool on) async {
    final ok = await trySocial(
      messenger,
      () => repo.hideBoard(board.id, on: on),
    );
    refreshBoards(app);
    return ok;
  }

  if (!await set(hide)) return;
  if (hide && app.read(pickedBoardProvider) == board.id) {
    app.read(pickedBoardProvider.notifier).pick(null);
  }
  showSnackOn(
    messenger,
    hide ? '${board.name} is hidden from All' : '${board.name} is in All again',
    actionLabel: 'Undo',
    onAction: () => set(!hide),
  );
}

Future<void> _deleteBoard(BuildContext context, Board board) async {
  final app = _app(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = app.read(boardRepositoryProvider);
  final sure = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete ${board.name}?'),
      content: Text(
        board.posts == 0
            ? 'It has no posts.'
            : 'Its ${plural(board.posts, 'post')} '
                  '${board.posts == 1 ? 'goes' : 'go'} with it, for everyone.',
      ),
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
  if (sure != true || repo == null) return;
  if (!await trySocial(messenger, () => repo.deleteBoard(board.id))) return;
  refreshBoards(app);
  showSnackOn(
    messenger,
    'Deleted ${board.name}',
    actionLabel: 'Undo',
    onAction: () async {
      await trySocial(messenger, () => repo.restoreBoard(board.id));
      refreshBoards(app);
    },
  );
}

/// Makes a board, called [name] to begin with, or changes [board]. A new
/// one opens.
Future<void> showBoardEditor(
  BuildContext context, {
  Board? board,
  String name = '',
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _BoardEditor(board: board, name: name),
);

class _BoardEditor extends ConsumerStatefulWidget {
  const _BoardEditor({this.board, this.name = ''});

  final Board? board;
  final String name;

  @override
  ConsumerState<_BoardEditor> createState() => _BoardEditorState();
}

class _BoardEditorState extends ConsumerState<_BoardEditor> {
  late final _name = TextEditingController(
    text: widget.board?.name ?? widget.name,
  );
  late final _about = TextEditingController(text: widget.board?.about);

  /// The same when tried again: it can't be made twice.
  late final _id = widget.board?.id ?? newId();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(boardRepositoryProvider);
    if (_busy || repo == null) return;
    if (boardNameProblem(_name.text) case final problem?) {
      setState(() => _error = problem);
      return;
    }
    final app = _app(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final save = widget.board == null ? repo.createBoard : repo.updateBoard;
      await save(_id, name: _name.text, about: _about.text);
      refreshBoards(app);
      if (widget.board == null) {
        app.read(pickedBoardProvider.notifier).pick(_id);
      }
      if (mounted) Navigator.pop(context);
    } on SocialException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetScaffold(
    title: widget.board == null ? 'Make a board' : 'Change the board',
    avoidKeyboard: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          autofocus: widget.board == null,
          maxLength: boardNameLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Name',
            hintText: 'Air fryer',
            errorText: _error,
            errorMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _about,
          maxLength: boardAboutLength,
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: "What it's about (optional)",
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(widget.board == null ? 'Make it' : 'Save'),
        ),
      ],
    ),
  );
}

/// Writes a reply to the post, or to [answers]; or changes your own
/// [edit]. It stays open when it can't be sent, and what's typed is kept
/// when it's closed.
Future<void> showReplySheet(
  BuildContext context, {
  required String postId,
  BoardReply? answers,
  BoardReply? edit,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _ReplySheet(postId: postId, answers: answers, edit: edit),
);

class _ReplySheet extends ConsumerStatefulWidget {
  const _ReplySheet({required this.postId, this.answers, this.edit});

  final String postId;
  final BoardReply? answers;
  final BoardReply? edit;

  @override
  ConsumerState<_ReplySheet> createState() => _ReplySheetState();
}

class _ReplySheetState extends ConsumerState<_ReplySheet> {
  late final _key =
      widget.edit?.id ?? replyKey(widget.postId, widget.answers?.id);
  late final _draft =
      ref.read(boardDraftsProvider)[_key] ??
      BoardPostDraft(
        id: widget.edit?.id ?? newId(),
        text: widget.edit?.text ?? '',
      );
  late final _text = TextEditingController(text: _draft.text);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _typed(String text) {
    final drafts = ref.read(boardDraftsProvider.notifier);
    if (text.trim() == (widget.edit?.text ?? '')) {
      drafts.drop(_key);
    } else {
      drafts.keep(_key, _draft.copyWith(text: text));
    }
    setState(() => _error = null);
  }

  Future<void> _send() async {
    final repo = ref.read(boardRepositoryProvider);
    if (_busy || repo == null) return;
    final app = _app(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.edit != null) {
        await repo.editReply(_draft.id, _text.text);
      } else {
        await repo.addReply(
          _draft.id,
          postId: widget.postId,
          parentId: widget.answers?.id,
          text: _text.text,
        );
        await app.read(settingsRepositoryProvider).setBoardsNoteRead();
      }
      app.read(boardDraftsProvider.notifier).drop(_key);
      refreshBoards(app, post: widget.postId);
      if (mounted) Navigator.pop(context);
      showSnackOn(messenger, widget.edit == null ? 'Reply posted' : 'Saved');
    } on SocialException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final answers = widget.answers;
    return SheetScaffold(
      title: widget.edit != null
          ? 'Edit your reply'
          : answers == null
          ? 'Reply'
          : 'Reply to ${authorLabel(answers.author)}',
      avoidKeyboard: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.edit == null) const BoardsNote(),
          if (answers != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                answers.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            maxLength: postTextLength,
            // Only near the limit does the count matter.
            buildCounter: lateCounter,
            textCapitalization: TextCapitalization.sentences,
            onChanged: _typed,
            decoration: InputDecoration(
              hintText: 'Your reply',
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy || _text.text.trim().isEmpty ? null : _send,
            child: Text(widget.edit == null ? 'Post' : 'Save'),
          ),
        ],
      ),
    );
  }
}

/// The letters left, once there are few.
Widget? lateCounter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) => maxLength == null || currentLength < maxLength * 0.9
    ? null
    : Text('$currentLength/$maxLength');

/// Who reads what you post, until it's been read once (D-322).
class BoardsNote extends ConsumerWidget {
  const BoardsNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Not known yet: nothing, rather than a flash.
    if (ref.watch(boardsNoteReadProvider).value ?? true) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card.filled(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Everyone who uses the app can read what you post, with '
                'your username, even if your account is private.',
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () =>
                      ref.read(settingsRepositoryProvider).setBoardsNoteRead(),
                  child: const Text('OK'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
