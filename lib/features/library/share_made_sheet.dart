import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/providers.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/sharing/social.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/shared/shared_providers.dart' show meIdProvider;
import '../recipe_edit/editor_parts.dart' show PhotoChoice, PhotoChoiceSheet;
import 'social_parts.dart';
import 'social_providers.dart';

/// "Share what you made" (5e, D-312): photos and a line about [recipeId]
/// for your friends. Nothing is ever posted without its Post button.
Future<void> showShareMade(BuildContext context, {required String recipeId}) =>
    showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (_) => _ShareMadeSheet(recipeId: recipeId),
    );

/// Gets a photo from the camera, or up to [max] from the gallery; empty when
/// nothing was picked. Replaced in tests, which have neither.
final postPhotoPickerProvider =
    Provider<Future<List<PostPhoto>> Function(ImageSource, {required int max})>(
      (ref) => (source, {required max}) async {
        // The editor's limits.
        const width = 1600.0, quality = 85;
        final picker = ImagePicker();
        final picked = source == ImageSource.camera
            ? [
                ?await picker.pickImage(
                  source: source,
                  maxWidth: width,
                  imageQuality: quality,
                ),
              ]
            : await picker.pickMultiImage(
                maxWidth: width,
                imageQuality: quality,
                limit: max,
              );
        return [
          for (final p in picked)
            (bytes: await p.readAsBytes(), extension: _extension(p.name)),
        ];
      },
    );

/// [name]'s, when it's one the server takes.
String _extension(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot).toLowerCase();
  return const {'.jpg', '.jpeg', '.png', '.webp', '.gif'}.contains(ext)
      ? ext
      : '.jpg';
}

class _ShareMadeSheet extends ConsumerStatefulWidget {
  const _ShareMadeSheet({required this.recipeId});

  final String recipeId;

  @override
  ConsumerState<_ShareMadeSheet> createState() => _ShareMadeSheetState();
}

class _ShareMadeSheetState extends ConsumerState<_ShareMadeSheet> {
  final _text = TextEditingController();
  final _draft = PostDraft();
  late final SocialRepository? _social = ref.read(socialRepositoryProvider);
  final _photos = <PostPhoto>[];
  bool _sending = false;
  bool _sent = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _social; // read now: dispose needs it, where `ref` is no longer allowed
  }

  @override
  void dispose() {
    // Closed without posting: photos that went up already go again.
    // Still sending: `_send` sees to it.
    if (!_sent && !_sending) unawaited(_social?.dropPost(_draft));
    _text.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final choice = await showAppSheet<PhotoChoice>(
      context,
      builder: (_) => const PhotoChoiceSheet(hasPhoto: false),
    );
    if (choice == null || !mounted) return;
    final room = maxPostPhotos - _photos.length;
    try {
      final picked = await ref.read(postPhotoPickerProvider)(
        choice == PhotoChoice.camera ? ImageSource.camera : ImageSource.gallery,
        max: room,
      );
      if (picked.isEmpty || !mounted) return;
      setState(() {
        // Not every phone's gallery keeps to the limit.
        _photos.addAll(picked.take(room));
        _problem = picked.length > room
            ? 'A post has up to $maxPostPhotos photos; the rest were left out.'
            : null;
      });
    } on Object {
      if (mounted) setState(() => _problem = "Couldn't get the photos.");
    }
  }

  Future<void> _send() async {
    final social = _social;
    if (social == null || _sending) return;
    unfocus();
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _sending = true;
      _problem = null;
    });
    String? problem;
    try {
      await social.sendPost(
        _draft,
        recipeId: widget.recipeId,
        text: _text.text,
        photos: _photos,
      );
      _sent = true;
    } on SocialException catch (e) {
      problem = e.message;
    }
    if (problem != null) {
      if (mounted) {
        setState(() {
          _sending = false;
          _problem = problem;
        });
      } else {
        // The sheet was closed meanwhile.
        unawaited(social.dropPost(_draft));
        showSnackOn(messenger, "Your post wasn't shared. $problem");
      }
      return;
    }
    container.invalidate(postsProvider);
    if (mounted) navigator.pop();
    showSnackOn(
      messenger,
      'Shared with your friends',
      actionLabel: 'Undo',
      onAction: () async {
        await trySocial(messenger, () => social.removePost(_draft.id));
        container.invalidate(postsProvider);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final recipe = ref.watch(recipeProvider(widget.recipeId)).value;
    final friends = ref.watch(myFriendsProvider).value?.friends;
    final r = recipe?.recipe;
    final onlyMe =
        r != null &&
        r.ownerId == ref.watch(meIdProvider) &&
        r.visibility == RecipeVisibility.private &&
        r.copiedFrom == null;
    return SheetScaffold(
      title: 'Share what you made',
      avoidKeyboard: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(r?.title ?? '', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (_photos.isEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Add photos'),
              onPressed: _sending ? null : _addPhotos,
            )
          else
            SizedBox(
              height: _tile,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final (i, photo) in _photos.indexed)
                          Padding(
                            key: ObjectKey(photo.bytes),
                            padding: const EdgeInsets.only(right: 8),
                            child: _PhotoTile(
                              photo: photo,
                              number: i + 1,
                              onRemove: _sending
                                  ? null
                                  : () => setState(() => _photos.remove(photo)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Beside the photos, not after them: always in sight.
                  if (_photos.length < maxPostPhotos)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: SizedBox(
                        width: 56,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _sending ? null : _addPhotos,
                          child: const Icon(
                            Icons.add_a_photo_outlined,
                            semanticLabel: 'Add more photos',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            enabled: !_sending,
            minLines: 2,
            maxLines: 5,
            maxLength: maxCommentLength,
            buildCounter:
                (
                  _, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => currentLength > maxCommentLength - 100
                ? Text('$currentLength/$maxLength')
                : null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'How did it turn out?',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            friends != null && friends.isEmpty
                ? "Only friends see this, and you don't have any here yet."
                : 'Only your friends see this.',
            style: muted,
          ),
          if (onlyMe)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                "This recipe is Only me: they'll see its name but can't "
                'open it.',
                style: muted,
              ),
            ),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                problem,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sending || r == null ? null : _send,
            child: _sending
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Post'),
          ),
        ],
      ),
    );
  }
}

const _tile = 120.0;

/// One picked photo, with × to take it out.
class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.photo,
    required this.number,
    required this.onRemove,
  });

  final PostPhoto photo;
  final int number;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: _tile,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            photo.bytes,
            semanticLabel: 'Photo $number',
            fit: BoxFit.cover,
            cacheWidth: 600,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) =>
                const Center(child: Icon(Icons.image_outlined, size: 48)),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: IconButton(
            tooltip: 'Remove photo $number',
            // White on dark in both themes: it lies on a photo.
            icon: const DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, size: 18, color: Colors.white),
              ),
            ),
            onPressed: onRemove,
          ),
        ),
      ],
    ),
  );
}
