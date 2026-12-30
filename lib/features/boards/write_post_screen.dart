import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/boards/boards.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/recipe_photo.dart';
import '../common/snack.dart';
import '../library/home_view.dart';
import '../library/post_photos.dart';
import '../library/social_parts.dart';
import '../plan/plan_pickers.dart';
import 'board_parts.dart';
import 'board_picker.dart';
import 'board_providers.dart';
import 'board_sheets.dart';

/// Writes a post, or changes your own [postId] (5f, D-322). [recipeId]
/// goes with a new one ("Ask about this recipe").
class WritePostScreen extends ConsumerWidget {
  const WritePostScreen({super.key, this.postId, this.recipeId});

  final String? postId;
  final String? recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget page(Widget body) => Scaffold(
      appBar: AppBar(title: Text(postId == null ? 'New post' : 'Edit post')),
      body: body,
    );
    if (ref.watch(boardRepositoryProvider) == null) {
      return page(
        const SocialSignIn(
          title: 'Talk about cooking',
          text: 'Sign in to post. Everyone who uses the app can read it.',
        ),
      );
    }
    final id = postId;
    if (id == null) return _PostForm(recipeId: recipeId);
    final async = ref.watch(boardThreadProvider(id));
    if (async.value case final thread?) return _PostForm(post: thread.post);
    return page(
      CustomScrollView(
        slivers: [
          if (async.hasError && !async.isLoading)
            SocialMessage.failed(
              async.error!,
              offlineText: 'Boards need the internet.',
              onRetry: () => ref.invalidate(boardThreadProvider(id)),
            )
          else
            socialLoading,
        ],
      ),
    );
  }
}

class _PostForm extends ConsumerStatefulWidget {
  const _PostForm({this.post, this.recipeId});

  final BoardPost? post;
  final String? recipeId;

  @override
  ConsumerState<_PostForm> createState() => _PostFormState();
}

class _PostFormState extends ConsumerState<_PostForm> {
  late final String _key = widget.post?.id ?? newPost;
  late final BoardPostDraft _start = switch (widget.post) {
    final p? => BoardPostDraft(
      id: p.id,
      boardId: p.boardId,
      title: p.title,
      text: p.text,
      recipeId: p.recipeId,
      photos: [for (final path in p.photos) BoardPhoto.sent(path)],
    ),
    null => BoardPostDraft(id: newId()),
  };
  late BoardPostDraft _draft;
  late final TextEditingController _title;
  late final TextEditingController _text;
  String? _error;
  bool _busy = false;
  bool _posted = false;

  @override
  void initState() {
    super.initState();
    _draft = ref.read(boardDraftsProvider)[_key] ?? _start;
    if (widget.recipeId case final id?) {
      _draft = _draft.copyWith(recipeId: () => id);
    }
    _title = TextEditingController(text: _draft.title);
    _text = TextEditingController(text: _draft.text);
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Whether there's anything to lose.
  bool get _changed =>
      _draft.title.trim() != _start.title ||
      _draft.text.trim() != _start.text ||
      _draft.recipeId != _start.recipeId ||
      _draft.photos.length != _start.photos.length ||
      [
        for (final (i, p) in _draft.photos.indexed) p.isSame(_start.photos[i]),
      ].contains(false);

  void _set(BoardPostDraft draft) {
    setState(() {
      _draft = draft;
      _error = null;
    });
    final drafts = ref.read(boardDraftsProvider.notifier);
    _changed ? drafts.keep(_key, draft) : drafts.drop(_key);
  }

  Future<void> _pickRecipe() async {
    final card = await pickRecipe(context, title: 'Add a recipe');
    if (card != null && mounted) {
      _set(_draft.copyWith(recipeId: () => card.id));
    }
  }

  Future<void> _addPhotos() async {
    final room = maxBoardPhotos - _draft.photos.length;
    try {
      final picked = await choosePhotos(context, ref, max: room);
      if (picked.isEmpty || !mounted) return;
      _set(
        _draft.copyWith(
          photos: [
            ..._draft.photos,
            // Not every phone's gallery keeps to the limit.
            for (final p in picked.take(room)) BoardPhoto.picked(p),
          ],
        ),
      );
      if (picked.length > room) {
        showSnack(
          context,
          'A post has up to $maxBoardPhotos photos; the rest were left out',
        );
      }
    } on Object catch (e) {
      debugPrint('Photos for a post: $e');
      if (mounted) showSnack(context, "Couldn't get the photos");
    }
  }

  void _removePhoto(int i) {
    final photo = _draft.photos[i];
    _set(_draft.copyWith(photos: [..._draft.photos]..removeAt(i)));
    // One that went up in a try that failed.
    unawaited(ref.read(boardRepositoryProvider)?.dropPhotos([photo]));
  }

  /// Everyone can open the recipe from now on.
  Future<void> _showRecipe(String id) async {
    final messenger = ScaffoldMessenger.of(context);
    final recipes = ref.read(recipeRepositoryProvider);
    final was = await recipes.setVisibility([id], RecipeVisibility.public);
    showSnackOn(
      messenger,
      'Everyone can see it',
      actionLabel: 'Undo',
      onAction: () => recipes.restoreVisibility(was),
    );
  }

  Future<void> _send(String boardId) async {
    final repo = ref.read(boardRepositoryProvider);
    if (_busy || repo == null) return;
    final app = ProviderScope.containerOf(context, listen: false);
    final router = GoRouter.of(context);
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final d = _draft;
    try {
      if (widget.post != null) {
        await repo.editPost(
          d.id,
          title: d.title,
          text: d.text,
          recipeId: d.recipeId,
          photos: d.photos,
          had: widget.post!.photos,
        );
      } else {
        await repo.addPost(
          d.id,
          boardId: boardId,
          title: d.title,
          text: d.text,
          recipeId: d.recipeId,
          photos: d.photos,
        );
        await app.read(settingsRepositoryProvider).setBoardsNoteRead();
      }
      _posted = true;
      app.read(boardDraftsProvider.notifier).drop(_key);
      refreshBoards(app, post: widget.post?.id);
      if (!mounted) return;
      if (widget.post != null) {
        router.pop();
      } else {
        router.pushReplacement(Paths.boardPost(d.id));
      }
    } on SocialException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Left without posting: it's kept, and says so.
  void _left() {
    if (_posted || !_changed) return;
    final app = ProviderScope.containerOf(context, listen: false);
    final repo = ref.read(boardRepositoryProvider);
    final photos = _draft.photos;
    showSnack(
      context,
      widget.post == null ? 'Your post is kept' : 'Your changes are kept',
      actionLabel: 'Throw away',
      onAction: () {
        app.read(boardDraftsProvider.notifier).drop(_key);
        unawaited(repo?.dropPhotos(photos));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = ref.watch(boardListProvider);
    final boards = list.value?.boards ?? const <Board>[];
    final wanted = _draft.boardId ?? ref.watch(pickedBoardProvider);
    final boardId =
        widget.post?.boardId ??
        (shownBoardOf(boards, wanted) ?? boards.firstOrNull)?.id;
    final ready = !_busy && boardId != null && _draft.title.trim().isNotEmpty;
    // A button while there are none.
    final strip = PhotoStrip(
      photos: [
        for (final p in _draft.photos)
          (
            key: p.picked?.bytes ?? p.remote!,
            image: switch (p.picked) {
              final picked? => PickedPhoto(picked),
              null => RemotePhoto(remote: p.remote, title: _draft.title),
            },
          ),
      ],
      max: maxBoardPhotos,
      onAdd: _busy ? null : _addPhotos,
      onRemove: _busy ? null : _removePhoto,
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _left();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.post == null ? 'New post' : 'Edit post'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: ready ? () => _send(boardId) : null,
                child: Text(widget.post == null ? 'Post' : 'Save'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    '$error What you typed is still here.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              if (widget.post == null) ...[
                const BoardsNote(),
                _boardPicker(list, boards, boardId),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _title,
                autofocus: widget.post == null,
                minLines: 1,
                maxLines: 3,
                maxLength: postTitleLength,
                buildCounter: lateCounter,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onChanged: (t) => _set(_draft.copyWith(title: t)),
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'Why is my rice always mushy?',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _text,
                minLines: 5,
                maxLines: null,
                maxLength: postTextLength,
                buildCounter: lateCounter,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (t) => _set(_draft.copyWith(text: t)),
                decoration: const InputDecoration(
                  labelText: 'Text (optional)',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              if (_draft.photos.isNotEmpty) ...[
                strip,
                const SizedBox(height: 16),
              ],
              if (_draft.recipeId case final id?) ...[
                _AttachedRecipe(
                  id: id,
                  onRemove: () => _set(_draft.copyWith(recipeId: () => null)),
                  onShow: () => _showRecipe(id),
                ),
                const SizedBox(height: 16),
              ],
              // What it can still have, side by side.
              Wrap(
                spacing: 8,
                children: [
                  if (_draft.photos.isEmpty) strip,
                  if (_draft.recipeId == null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('Add a recipe'),
                      onPressed: _pickRecipe,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _boardPicker(
    AsyncValue<Object?> list,
    List<Board> boards,
    String? boardId,
  ) {
    if (boards.isEmpty) {
      return list.isLoading
          ? const LinearProgressIndicator()
          : Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text("Couldn't load the boards. Try again"),
                onPressed: () => ref.invalidate(boardListProvider),
              ),
            );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final picked = await pickBoard(context, selected: boardId);
        if (picked != null && mounted) {
          _set(_draft.copyWith(boardId: picked.id));
        }
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Board',
          border: OutlineInputBorder(),
          suffixIcon: Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          shownBoardOf(boards, boardId)?.name ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// The recipe that goes with it, and who can't open it.
class _AttachedRecipe extends ConsumerWidget {
  const _AttachedRecipe({
    required this.id,
    required this.onRemove,
    required this.onShow,
  });

  final String id;
  final VoidCallback onRemove;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final async = ref.watch(recipeProvider(id));
    final recipe = async.value?.recipe;
    final warning = switch (recipe?.visibility) {
      null =>
        async.isLoading ? null : "This recipe isn't in your library any more.",
      RecipeVisibility.private =>
        'Only you can see this recipe. Others will only see that there is '
            'one, not which.',
      RecipeVisibility.friends =>
        'Only your friends can see this recipe. Others will only see that '
            'there is one, not which.',
      RecipeVisibility.public =>
        accountIsPrivate(ref)
            ? 'Your account is private: only friends can open this recipe.'
            : null,
    };
    final canShow =
        recipe != null && recipe.visibility != RecipeVisibility.public;
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
            leading: SizedBox.square(
              dimension: 48,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: RecipePhoto(
                  path: recipe?.coverPhoto,
                  title: recipe?.title ?? '',
                ),
              ),
            ),
            title: Text(
              recipe?.title ?? (async.isLoading ? '' : 'A recipe'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: 'Take the recipe off',
              icon: const Icon(Icons.close),
              onPressed: onRemove,
            ),
          ),
          if (warning != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                warning,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (canShow)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                child: TextButton(
                  onPressed: onShow,
                  child: const Text('Let everyone see it'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
