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

/// "Share what you made" (5e, D-312): a photo and a line about [recipeId]
/// for your friends. Nothing is ever posted without its Post button.
Future<void> showShareMade(BuildContext context, {required String recipeId}) =>
    showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (_) => _ShareMadeSheet(recipeId: recipeId),
    );

/// Gets a photo from the camera or gallery; null when nothing was picked.
/// Replaced in tests, which have neither.
final postPhotoPickerProvider =
    Provider<Future<PostPhoto?> Function(ImageSource)>(
      (ref) => (source) async {
        // The editor's limits.
        final picked = await ImagePicker().pickImage(
          source: source,
          maxWidth: 1600,
          imageQuality: 85,
        );
        if (picked == null) return null;
        final dot = picked.name.lastIndexOf('.');
        final ext = dot < 0 ? '' : picked.name.substring(dot).toLowerCase();
        return (
          bytes: await picked.readAsBytes(),
          // The names the server takes.
          extension:
              const {'.jpg', '.jpeg', '.png', '.webp', '.gif'}.contains(ext)
              ? ext
              : '.jpg',
        );
      },
    );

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
  PostPhoto? _photo;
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
    // Closed without posting: a photo that went up already goes again.
    // Still sending: `_send` sees to it.
    if (!_sent && !_sending) unawaited(_social?.dropPost(_draft));
    _text.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto() async {
    final choice = await showAppSheet<PhotoChoice>(
      context,
      builder: (_) => PhotoChoiceSheet(hasPhoto: _photo != null),
    );
    if (choice == null || !mounted) return;
    if (choice == PhotoChoice.remove) {
      setState(() => _photo = null);
      return;
    }
    try {
      final picked = await ref.read(postPhotoPickerProvider)(
        choice == PhotoChoice.camera ? ImageSource.camera : ImageSource.gallery,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _photo = picked;
        _problem = null;
      });
    } on Object {
      if (mounted) setState(() => _problem = "Couldn't get the photo.");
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
        photo: _photo,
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
    final photo = _photo;
    return SheetScaffold(
      title: 'Share what you made',
      avoidKeyboard: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(r?.title ?? '', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (photo == null)
            OutlinedButton.icon(
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Add a photo'),
              onPressed: _sending ? null : _choosePhoto,
            )
          else
            Semantics(
              button: true,
              label: 'Change the photo',
              child: InkWell(
                onTap: _sending ? null : _choosePhoto,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 200,
                    child: Image.memory(
                      photo.bytes,
                      fit: BoxFit.cover,
                      cacheWidth: 1000,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(Icons.image_outlined, size: 48),
                      ),
                    ),
                  ),
                ),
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
