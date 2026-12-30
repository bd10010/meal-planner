import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/recipes/recipe_names.dart';
import '../../domain/sharing/social.dart';
import '../common/recipe_photo.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/shared/shared_format.dart';
import 'social_providers.dart';

/// Parts the Home and Friends tabs and people's pages share (5d).

/// Runs [action]; when the server says no, or can't be reached, says why.
/// Returns whether it worked.
Future<bool> trySocial(
  ScaffoldMessengerState messenger,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on SocialException catch (e) {
    showSnackOn(messenger, e.message);
    return false;
  }
}

/// Saves someone else's recipe as your own, straight from its tile, with
/// Open.
Future<void> saveOther(
  BuildContext context,
  WidgetRef ref,
  OtherRecipe recipe,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final social = ref.read(socialRepositoryProvider);
  final files = ref.read(recipeFilesProvider);
  if (social == null) return;
  await trySocial(messenger, () async {
    try {
      await social.open(recipe.id);
      final mine = await files.saveAsMine(recipe.id);
      if (mine == null) return;
      showSnackOn(
        messenger,
        'Saved to your recipes',
        actionLabel: 'Open',
        onAction: () => router.push(Paths.recipe(mine)),
      );
    } on DuplicateRecipeName catch (e) {
      showSnackOn(messenger, '$e. Rename yours first.');
    }
  });
}

/// A photo in the bucket, fetched once and kept; the letter tile until
/// then, or without one.
class RemotePhoto extends ConsumerWidget {
  const RemotePhoto({
    super.key,
    required this.remote,
    required this.title,
    this.colorKey,
  });

  final String? remote;
  final String title;
  final String? colorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RecipePhoto(
    path: switch (remote) {
      final r? => ref.watch(remotePhotoProvider(r)).value,
      null => null,
    },
    title: title,
    colorKey: colorKey,
  );
}

/// Other people's recipes in the Library's two columns, as a sliver.
class OtherRecipeGrid extends StatelessWidget {
  const OtherRecipeGrid({
    super.key,
    required this.recipes,
    this.showOwner = true,
    this.mine = false,
  });

  final List<OtherRecipe> recipes;

  /// Off on a person's own page.
  final bool showOwner;

  /// Your own page: nothing to save.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    const side = 16.0, gap = 12.0;
    final text = MediaQuery.textScalerOf(context);
    return SliverLayoutBuilder(
      builder: (context, box) {
        final tileWidth = (box.crossAxisExtent - side * 2 - gap) / 2;
        // As the Library's own tiles: photo, 2-line title, two short lines
        // next to the button.
        final extent =
            tileWidth + 6 + text.scale(40) + math.max(40, text.scale(34)) + 4;
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(side, 4, side, 96),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: gap,
              mainAxisSpacing: 8,
              mainAxisExtent: extent,
            ),
            itemCount: recipes.length,
            itemBuilder: (context, i) => _OtherTile(
              recipe: recipes[i],
              showOwner: showOwner,
              mine: mine,
            ),
          ),
        );
      },
    );
  }
}

class _OtherTile extends ConsumerWidget {
  const _OtherTile({
    required this.recipe,
    required this.showOwner,
    required this.mine,
  });

  final OtherRecipe recipe;
  final bool showOwner;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final r = recipe;
    final facts = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final likes =
        ref.watch(likeChangesProvider.select((l) => l[r.id])) ?? r.likes;
    final saved =
        ref
            .watch(myRecipeNamesProvider)
            .value
            ?.contains(recipeNameKey(r.title)) ??
        false;
    final facts2 = [
      if (r.minutes case final m?) formatMinutes(m),
      if (likes.count > 0) '♥ ${likes.count}',
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        unfocus();
        context.push(mine ? Paths.recipe(r.id) : Paths.browse(r.id));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: RemotePhoto(
                remote: r.cover,
                title: r.title,
                colorKey: r.cuisine,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            r.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showOwner)
                      Text(
                        firstName(r.ownerName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: facts,
                      ),
                    if (facts2.isNotEmpty)
                      Text(
                        facts2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: facts,
                      ),
                  ],
                ),
              ),
              if (!mine)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: saved ? 'In your recipes' : 'Save to my recipes',
                  icon: Icon(
                    saved ? Icons.bookmark : Icons.bookmark_add_outlined,
                    color: saved ? theme.colorScheme.primary : null,
                  ),
                  onPressed: saved ? null : () => saveOther(context, ref, r),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The heart on someone else's recipe page: how many like it, and your
/// own like. Hidden when the server won't say.
class LikeButton extends ConsumerStatefulWidget {
  const LikeButton({super.key, required this.recipeId, this.color});

  final String recipeId;
  final Color? color;

  @override
  ConsumerState<LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends ConsumerState<LikeButton> {
  bool _busy = false;

  Future<void> _tap(RecipeLikes now) async {
    if (_busy) return;
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final changes = ref.read(likeChangesProvider.notifier);
    // Shown at once; put back if the server says no.
    _busy = true;
    changes.put(widget.recipeId, now.toggled);
    final ok = await trySocial(messenger, () async {
      changes.put(
        widget.recipeId,
        await social.like(widget.recipeId, on: !now.mine),
      );
    });
    if (!ok) changes.put(widget.recipeId, now);
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final fetched = ref.watch(recipeLikesProvider(widget.recipeId)).value;
    final likes =
        ref.watch(likeChangesProvider.select((l) => l[widget.recipeId])) ??
        fetched;
    if (likes == null) return const SizedBox.shrink();
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: widget.color),
      icon: Icon(
        likes.mine ? Icons.favorite : Icons.favorite_border,
        semanticLabel: likes.mine ? 'Take back your like' : 'Like',
      ),
      label: Text('${likes.count}'),
      onPressed: () => _tap(likes),
    );
  }
}

/// A message in the middle of a tab, as a sliver, with what to do next.
class SocialMessage extends StatelessWidget {
  const SocialMessage({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.actions = const [],
  });

  /// The server couldn't be reached, or said no.
  factory SocialMessage.failed(
    Object error, {
    required VoidCallback onRetry,
    List<Widget> actions = const [],
    String offlineText = 'Other people\'s recipes need the internet.',
  }) {
    final offline = error is SocialException && error.offline;
    return SocialMessage(
      icon: offline ? Icons.cloud_off_outlined : Icons.error_outline,
      title: offline ? "You're offline" : "Couldn't load this",
      text: offline
          ? offlineText
          : error is SocialException
          ? error.message
          : 'Something went wrong. Try again.',
      actions: [
        OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ...actions,
      ],
    );
  }

  final IconData icon;
  final String title;
  final String? text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: muted),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (text case final text?) ...[
              const SizedBox(height: 8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const socialLoading = SliverFillRemaining(
  hasScrollBody: false,
  child: Center(child: CircularProgressIndicator()),
);

/// The rounded search box, as the Library's own.
class SocialSearchField extends StatelessWidget {
  const SocialSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
      filled: true,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
