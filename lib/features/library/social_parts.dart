import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/looks.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/recipes/recipe_names.dart';
import '../../domain/sharing/social.dart';
import '../common/money.dart';
import '../common/recipe_photo.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/shared/shared_format.dart';
import 'comments_sheet.dart';
import 'social_format.dart';
import 'social_providers.dart';
import 'who_can_see.dart';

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

/// A tap on a filled bookmark (D-400): takes the copy you saved of the
/// recipe [id] out of your recipes, with Undo. When yours only has the same
/// name (you wrote it, or saved it from somewhere else), it stays, and the
/// message says so with Open.
Future<void> unsaveOther(
  BuildContext context,
  WidgetRef ref, {
  required String id,
  required String title,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final repo = ref.read(recipeRepositoryProvider);
  final own = await repo.ownNamed(title);
  if (own.isEmpty) return;
  for (final mine in own) {
    if (mine.copiedFrom != id) continue;
    await repo.delete(mine.id);
    showSnackOn(
      messenger,
      'Removed from your recipes',
      actionLabel: 'Undo',
      onAction: () => repo.restore(mine.id),
    );
    return;
  }
  showSnackOn(
    messenger,
    'You have your own recipe called “$title”',
    actionLabel: 'Open',
    onAction: () => router.push(Paths.recipe(own.first.id)),
  );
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
        // Photo, 2-line title, up to two short lines (whose, time and cost)
        // next to the button, then views, likes and comments.
        final lines = showOwner ? 2 : 1;
        final extent =
            tileWidth +
            6 +
            text.scale(40) +
            math.max(40, text.scale(17.0 * lines) + 2) +
            text.scale(17) +
            4;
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
    final saved =
        ref
            .watch(myRecipeNamesProvider)
            .value
            ?.contains(recipeNameKey(r.title)) ??
        false;
    final facts2 = recipeFactsText(r);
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
                  tooltip: saved
                      ? 'Remove from my recipes'
                      : 'Save to my recipes',
                  icon: Icon(
                    saved ? Icons.bookmark : Icons.bookmark_add_outlined,
                    color: saved ? theme.colorScheme.primary : null,
                  ),
                  onPressed: () => saved
                      ? unsaveOther(context, ref, id: r.id, title: r.title)
                      : saveOther(context, ref, r),
                ),
            ],
          ),
          RecipeTileCounts(id: r.id, known: r.social),
        ],
      ),
    );
  }
}

/// "45 min · ≈ \$2.10", what's known of it. The cost is per serving, as on
/// the recipe's page (D-082, D-084).
String recipeFactsText(OtherRecipe r) => [
  if (r.minutes case final m?) formatMinutes(m),
  if (r.cost case (:final cents, :final estimated))
    estimated ? approxMoney(cents.toDouble()) : formatCents(cents),
].join(' · ');

/// A recipe tile's last line: its views, likes and comments, with what
/// changed since the list was fetched.
class RecipeTileCounts extends ConsumerWidget {
  const RecipeTileCounts({super.key, required this.id, required this.known});

  final String id;

  /// As the list has them.
  final RecipeSocial known;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seen = ref.watch(viewCountsProvider.select((v) => v[id])) ?? 0;
    return SocialCounts(
      // Views only ever go up: the higher one is the newer one.
      views: math.max(known.views, seen),
      likes:
          (ref.watch(likeChangesProvider.select((l) => l[id])) ?? known.likes)
              .count,
      comments:
          ref.watch(commentCountsProvider.select((c) => c[id])) ??
          known.comments,
    );
  }
}

/// The same line under your own recipe on My recipes; "Only me" on one nobody
/// else can see. Empty until the server has answered: a 0 that may be wrong
/// is worse than none.
class MyTileCounts extends ConsumerWidget {
  const MyTileCounts({super.key, required this.card});

  final RecipeCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (card.visibility == RecipeVisibility.private) {
      final theme = Theme.of(context);
      final color = theme.colorScheme.onSurfaceVariant;
      return Row(
        children: [
          Icon(
            visibilityIcon(card.visibility),
            size: MediaQuery.textScalerOf(context).scale(13),
            color: color,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              card.visibility.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      );
    }
    final all = ref.watch(mySocialProvider).value;
    if (all == null) return const SizedBox.shrink();
    return RecipeTileCounts(
      id: card.id,
      // Not there: so new that it's still on its way up.
      known: all[card.id] ?? const RecipeSocial(likes: RecipeLikes()),
    );
  }
}

/// Small eye, heart and speech bubble with their numbers, always all three,
/// also at 0 (D-307).
class SocialCounts extends StatelessWidget {
  const SocialCounts({
    super.key,
    required this.views,
    required this.likes,
    required this.comments,
  });

  final int views;
  final int likes;
  final int comments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodySmall?.copyWith(color: color);
    final iconSize = MediaQuery.textScalerOf(context).scale(13);
    String said(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    return Semantics(
      label: [
        said(views, 'view', 'views'),
        said(likes, 'like', 'likes'),
        said(comments, 'comment', 'comments'),
      ].join(', '),
      excludeSemantics: true,
      // One line, made smaller rather than cut off on a narrow tile.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            for (final (i, (icon, n)) in [
              (Icons.visibility_outlined, views),
              (likes > 0 ? Icons.favorite : Icons.favorite_border, likes),
              (Icons.chat_bubble_outline, comments),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Icon(icon, size: iconSize, color: color),
              const SizedBox(width: 3),
              Text(shortCount(n), style: style),
            ],
          ],
        ),
      ),
    );
  }
}

/// Under a recipe's name on its page (5e, D-310): who likes it, its
/// comments, and how many people opened it. Nothing when the server won't
/// say: signed out, offline, or Only me.
class RecipeSocialRow extends ConsumerWidget {
  const RecipeSocialRow({super.key, required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The tile it was opened from shows this view too.
    ref.listen(recipeSocialProvider(recipeId), (_, now) {
      if (now.value case final s?) {
        ref.read(viewCountsProvider.notifier).put(recipeId, s.views);
      }
    });
    final social = ref.watch(recipeSocialProvider(recipeId)).value;
    if (social == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodyMedium?.copyWith(color: muted);
    final likes =
        ref.watch(likeChangesProvider.select((l) => l[recipeId])) ??
        social.likes;
    final comments =
        ref.watch(commentCountsProvider.select((c) => c[recipeId])) ??
        social.comments;
    Widget part(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: muted),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: style)),
      ],
    );
    return Wrap(
      spacing: 16,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (likes.count > 0) part(Icons.favorite, likesText(likes)),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () =>
              showComments(context, place: (id: recipeId, isPost: false)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: part(Icons.chat_bubble_outline, switch (comments) {
              0 => 'Comment',
              1 => '1 comment',
              final n => '$n comments',
            }),
          ),
        ),
        if (social.views > 0)
          part(
            Icons.visibility_outlined,
            social.views == 1 ? '1 view' : '${social.views} views',
          ),
      ],
    );
  }
}

/// The latest comments near the end of a recipe's page, or all of them
/// under a post on its own, and a way to write one. Nothing when the
/// server won't say.
class SocialCommentsSection extends ConsumerWidget {
  const SocialCommentsSection({super.key, required this.place});

  final SocialPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!place.isPost &&
        ref.watch(recipeSocialProvider(place.id)).value == null) {
      return const SizedBox.shrink();
    }
    final all = ref.watch(commentsProvider(place)).value;
    if (all == null) return const SizedBox.shrink();
    final most = place.isPost ? all.length : 3;
    void open({bool write = false}) =>
        showComments(context, place: place, write: write);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Comments', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              for (final c in all.skip(math.max(0, all.length - most)))
                CommentLine(comment: c),
              Wrap(
                spacing: 8,
                children: [
                  if (all.length > most)
                    TextButton(
                      onPressed: open,
                      child: Text('See all ${all.length}'),
                    ),
                  TextButton.icon(
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Write a comment'),
                    onPressed: () => open(write: true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The heart on someone else's recipe page: how many like it, and your
/// own like. Hidden when the server won't say. On Home, with [likes] known
/// from the list, it says "Like" instead: the number is above it.
class LikeButton extends ConsumerStatefulWidget {
  const LikeButton({super.key, required this.place, this.likes, this.color});

  final SocialPlace place;
  final RecipeLikes? likes;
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
    final (:id, :isPost) = widget.place;
    changes.put(id, now.toggled);
    final ok = await trySocial(messenger, () async {
      changes.put(
        id,
        isPost
            ? await social.likePost(id, on: !now.mine)
            : await social.like(id, on: !now.mine),
      );
    });
    if (!ok) changes.put(id, now);
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.place.id;
    final known = widget.likes;
    final fetched = known ?? ref.watch(recipeSocialProvider(id)).value?.likes;
    final likes =
        ref.watch(likeChangesProvider.select((l) => l[id])) ?? fetched;
    if (likes == null) return const SizedBox.shrink();
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: widget.color),
      icon: Icon(
        likes.mine ? Icons.favorite : Icons.favorite_border,
        semanticLabel: known != null
            ? null
            : likes.mine
            ? 'Take back your like'
            : 'Like',
      ),
      label: Text(
        known == null
            ? '${likes.count}'
            : likes.mine
            ? 'Liked'
            : 'Like',
      ),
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
    ).borderless,
  );
}
