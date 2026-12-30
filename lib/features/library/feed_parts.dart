import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/recipes/recipe_names.dart';
import '../../domain/sharing/social.dart';
import '../common/snack.dart';
import '../plan/shared/shared_format.dart' show firstName;
import '../plan/shared/shared_parts.dart' show PersonAvatar;
import '../plan/shared/shared_providers.dart' show meIdProvider;
import 'comments_sheet.dart';
import 'social_format.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// Home's posts and sideways rows (5e, D-311 to D-313).

const _side = 16.0;

/// Opens a recipe from a post or row: yours as your own.
void _openRecipe(BuildContext context, WidgetRef ref, OtherRecipe r) =>
    context.push(
      r.ownerId == ref.read(meIdProvider)
          ? Paths.recipe(r.id)
          : Paths.browse(r.id),
    );

/// One post, edge to edge: who and when, the photos, what it's about, who
/// likes it, and Like, Comment and Save.
class _PostFrame extends ConsumerWidget {
  const _PostFrame({
    required this.personId,
    required this.personName,
    required this.headline,
    required this.detail,
    required this.place,
    required this.likes,
    required this.comments,
    this.menu,
    this.text = '',
    this.photos = const [],
    this.photoTitle = '',
    this.photoKey,
    this.title,
    this.facts = '',
    this.onOpen,
    this.onComment,
    this.canLike = true,
    this.save,
    this.linkPerson = true,
  });

  final String personId;
  final String personName;
  final TextSpan headline;

  /// Under it: how long ago, or why it's here.
  final String detail;
  final Widget? menu;
  final String text;

  /// In the bucket, several side by side; none shows the recipe's letter.
  final List<String> photos;
  final String photoTitle;
  final String? photoKey;

  /// The recipe's name and facts under the photo.
  final String? title;
  final String facts;

  /// Opens the recipe; null when you can't.
  final VoidCallback? onOpen;

  /// Null: the comments sheet.
  final VoidCallback? onComment;

  final SocialPlace place;
  final RecipeLikes likes;
  final int comments;
  final bool canLike;

  /// The recipe Save keeps; null when there's nothing to save.
  final OtherRecipe? save;

  /// Whether the name and picture open the person's page: not on that page.
  final bool linkPerson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final likes =
        ref.watch(likeChangesProvider.select((l) => l[place.id])) ?? this.likes;
    final comments =
        ref.watch(commentCountsProvider.select((c) => c[place.id])) ??
        this.comments;
    final openPerson = linkPerson
        ? () => context.push(Paths.person(personId))
        : null;
    final openComments =
        onComment ?? () => showComments(context, place: place, write: false);
    final counts = [
      if (likes.count > 0) likesText(likes),
      if (comments == 1)
        '1 comment'
      else if (comments > 1)
        '$comments comments',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(_side, 12, 4, 8),
          child: Row(
            children: [
              InkWell(
                customBorder: const CircleBorder(),
                onTap: openPerson,
                child: PersonAvatar(
                  profileId: personId,
                  name: personName,
                  size: 40,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: openPerson,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(headline, style: theme.textTheme.bodyLarge),
                      Text(detail, style: muted),
                    ],
                  ),
                ),
              ),
              menu ?? const SizedBox(width: 12),
            ],
          ),
        ),
        if (text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(_side, 0, _side, 8),
            child: Text(text, style: theme.textTheme.bodyLarge),
          ),
        InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // No photo: a low strip with the recipe's letter.
              AspectRatio(
                aspectRatio: photos.isEmpty ? 3 : 4 / 3,
                child: photos.length > 1
                    ? _PostPhotos(
                        key: ValueKey(place.id),
                        photos: photos,
                        title: photoTitle,
                        colorKey: photoKey,
                      )
                    : RemotePhoto(
                        remote: photos.firstOrNull,
                        title: photoTitle,
                        colorKey: photoKey,
                      ),
              ),
              if (title case final title?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(_side, 8, _side, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      if (facts.isNotEmpty) Text(facts, style: muted),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (counts.isNotEmpty)
          InkWell(
            onTap: openComments,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_side, 8, _side, 4),
              child: Row(
                children: [
                  if (likes.count > 0) ...[
                    Icon(
                      Icons.favorite,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Expanded(child: Text(counts.join(' · '), style: muted)),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              if (canLike)
                Expanded(
                  child: LikeButton(place: place, likes: this.likes),
                ),
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: const Text(
                    'Comment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed:
                      onComment ??
                      () => showComments(context, place: place, write: true),
                ),
              ),
              if (save case final r?) Expanded(child: _SaveButton(recipe: r)),
            ],
          ),
        ),
      ],
    );
  }
}

/// A post's photos, one at a time (D-360): swipe for the next, with "2/4"
/// in the corner. A tap goes to what's around it.
class _PostPhotos extends StatefulWidget {
  const _PostPhotos({
    super.key,
    required this.photos,
    required this.title,
    this.colorKey,
  });

  /// Two or more.
  final List<String> photos;
  final String title;
  final String? colorKey;

  @override
  State<_PostPhotos> createState() => _PostPhotosState();
}

class _PostPhotosState extends State<_PostPhotos> {
  // Scrolled far away and back, it starts at the first again, as `_at` does.
  final _controller = PageController(keepPage: false);
  int _at = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          // Fetches the next one too, so a swipe finds it there.
          allowImplicitScrolling: true,
          onPageChanged: (i) => setState(() => _at = i),
          itemCount: count,
          itemBuilder: (_, i) => Semantics(
            image: true,
            label: 'Photo ${i + 1} of $count',
            child: RemotePhoto(
              remote: widget.photos[i],
              title: widget.title,
              colorKey: widget.colorKey,
            ),
          ),
        ),
        // White on dark in both themes: it lies on a photo.
        Positioned(
          top: 8,
          right: 8,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    '${_at + 1}/$count',
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 8,
          child: IgnorePointer(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < count; i++)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _at ? Colors.white : Colors.white54,
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 3),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// "Save", or "Saved" once you have one of that name.
class _SaveButton extends ConsumerWidget {
  const _SaveButton({required this.recipe});

  final OtherRecipe recipe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved =
        ref
            .watch(myRecipeNamesProvider)
            .value
            ?.contains(recipeNameKey(recipe.title)) ??
        false;
    return TextButton.icon(
      icon: Icon(saved ? Icons.bookmark : Icons.bookmark_add_outlined),
      label: Text(
        saved ? 'Saved' : 'Save',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: saved ? null : () => saveOther(context, ref, recipe),
    );
  }
}

const _bold = TextStyle(fontWeight: FontWeight.w600);

String _ago(WidgetRef ref, DateTime at) =>
    agoText(at, ref.watch(clockProvider)(), DateFormat.MMMd().format);

/// "Sam made Chili" (D-312). [onComment] and [onRemoved]: on its own page.
/// [linkPerson]: false on its author's page.
class MadePostCard extends ConsumerWidget {
  const MadePostCard({
    super.key,
    required this.post,
    this.onComment,
    this.onRemoved,
    this.linkPerson = true,
  });

  final MadePost post;
  final VoidCallback? onComment;
  final VoidCallback? onRemoved;
  final bool linkPerson;

  Future<void> _delete(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final social = container.read(socialRepositoryProvider);
    if (social == null) return;
    final ok = await trySocial(messenger, () => social.removePost(post.id));
    refreshPosts(container);
    if (!ok) return;
    showSnackOn(
      messenger,
      'Post deleted',
      actionLabel: 'Undo',
      onAction: () async {
        await trySocial(messenger, () => social.restorePost(post.id));
        refreshPosts(container);
      },
    );
    onRemoved?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = post;
    final r = p.recipe;
    final me = ref.watch(meIdProvider);
    final theirs = r != null && r.ownerId != me;
    return _PostFrame(
      personId: p.authorId,
      personName: p.authorName,
      headline: TextSpan(
        children: [
          TextSpan(text: p.mine ? 'You' : p.authorName, style: _bold),
          const TextSpan(text: ' made '),
          TextSpan(text: p.recipeTitle, style: _bold),
        ],
      ),
      detail: _ago(ref, p.createdAt),
      menu: p.mine
          ? PopupMenuButton<void>(
              tooltip: 'Post options',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => _delete(context),
                  child: const ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Delete post'),
                  ),
                ),
              ],
            )
          : null,
      text: p.text,
      photos: p.photos.isEmpty ? [?r?.cover] : p.photos,
      photoTitle: p.recipeTitle,
      photoKey: r?.cuisine,
      title: r?.title,
      facts: r == null
          ? ''
          : [
              if (r.ownerId != p.authorId)
                r.ownerId == me
                    ? 'Your recipe'
                    : "${firstName(r.ownerName)}'s recipe",
              if (recipeFactsText(r) case final f when f.isNotEmpty) f,
            ].join(' · '),
      onOpen: r != null
          ? () => _openRecipe(context, ref, r)
          : p.recipeId != null && p.mine
          ? () => context.push(Paths.recipe(p.recipeId!))
          : null,
      onComment: onComment,
      place: p.place,
      likes: p.likes,
      comments: p.comments,
      canLike: !p.mine,
      save: theirs ? r : null,
      linkPerson: linkPerson,
    );
  }
}

/// Someone's recipe as a post: a friend's new one, or a suggestion.
class RecipePostCard extends ConsumerWidget {
  const RecipePostCard({
    super.key,
    required this.recipe,
    this.suggested = false,
  });

  final OtherRecipe recipe;
  final bool suggested;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = recipe;
    return _PostFrame(
      personId: r.ownerId,
      personName: r.ownerName,
      headline: TextSpan(
        children: [
          TextSpan(text: r.ownerName, style: _bold),
          if (!suggested) const TextSpan(text: ' added a recipe'),
        ],
      ),
      detail: suggested ? 'Suggested for you' : _ago(ref, r.createdAt),
      photos: [?r.cover],
      photoTitle: r.title,
      photoKey: r.cuisine,
      title: r.title,
      facts: recipeFactsText(r),
      onOpen: () => _openRecipe(context, ref, r),
      place: (id: r.id, isPost: false),
      likes: r.likes,
      comments: r.comments,
      save: r,
    );
  }
}

/// "Sam added 6 recipes": a day of them as one post, sideways.
class RecipesPostCard extends ConsumerWidget {
  const RecipesPostCard({super.key, required this.recipes});

  final List<OtherRecipe> recipes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final first = recipes.first;
    void open() => context.push(Paths.person(first.ownerId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(_side, 12, _side, 8),
            child: Row(
              children: [
                PersonAvatar(
                  profileId: first.ownerId,
                  name: first.ownerName,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: first.ownerName, style: _bold),
                            TextSpan(text: ' added ${recipes.length} recipes'),
                          ],
                        ),
                        style: theme.textTheme.bodyLarge,
                      ),
                      Text(
                        _ago(ref, first.createdAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _RecipeStrip(recipes: recipes, showOwner: false),
      ],
    );
  }
}

/// A sideways row with its name and See more.
class FeedRow extends StatelessWidget {
  const FeedRow({
    super.key,
    required this.title,
    required this.onMore,
    required this.child,
  });

  /// "For you" and "Popular this week".
  FeedRow.recipes({
    super.key,
    required this.title,
    required this.onMore,
    required List<OtherRecipe> recipes,
  }) : child = _RecipeStrip(recipes: recipes);

  final String title;
  final VoidCallback onMore;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(_side, 4, 4, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: onMore,
              child: Text('See more', semanticsLabel: 'See more: $title'),
            ),
          ],
        ),
      ),
      child,
    ],
  );
}

class _RecipeStrip extends StatelessWidget {
  const _RecipeStrip({required this.recipes, this.showOwner = true});

  final List<OtherRecipe> recipes;
  final bool showOwner;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(_side, 0, _side, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, r) in recipes.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          _SmallTile(recipe: r, showOwner: showOwner),
        ],
      ],
    ),
  );
}

class _SmallTile extends ConsumerWidget {
  const _SmallTile({required this.recipe, required this.showOwner});

  final OtherRecipe recipe;
  final bool showOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final r = recipe;
    final facts = [
      if (showOwner) firstName(r.ownerName),
      if (recipeFactsText(r) case final f when f.isNotEmpty) f,
    ].join(' · ');
    return SizedBox(
      width: 144,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openRecipe(context, ref, r),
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
            if (facts.isNotEmpty)
              Text(
                facts,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            SocialCounts(
              likes:
                  (ref.watch(likeChangesProvider.select((l) => l[r.id])) ??
                          r.likes)
                      .count,
              comments:
                  ref.watch(commentCountsProvider.select((c) => c[r.id])) ??
                  r.comments,
              views: r.views,
            ),
          ],
        ),
      ),
    );
  }
}

/// "2 friends in common", "5 recipes".
String maybeFriendText(MaybeFriend p) => p.inCommon > 0
    ? '${p.inCommon} ${p.inCommon == 1 ? 'friend' : 'friends'} in common'
    : p.recipes > 0
    ? '${p.recipes} ${p.recipes == 1 ? 'recipe' : 'recipes'}'
    : '@${p.person.username ?? ''}';

/// Add, then "Asked", in "People you may know" (D-313).
class AskButton extends ConsumerWidget {
  const AskButton({super.key, required this.person});

  final Person person;

  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    final asked = ref.read(askedPeopleProvider.notifier);
    final container = ProviderScope.containerOf(context, listen: false);
    await trySocial(ScaffoldMessenger.of(context), () async {
      await social.request(person.id);
      asked.add(person.id);
      container.invalidate(myFriendsProvider);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asked = ref.watch(
      askedPeopleProvider.select((a) => a.contains(person.id)),
    );
    return FilledButton.tonal(
      onPressed: asked ? null : () => _ask(context, ref),
      child: Text(asked ? 'Asked' : 'Add'),
    );
  }
}

/// Takes someone off "People you may know", with Undo.
class HidePersonButton extends ConsumerWidget {
  const HidePersonButton({super.key, required this.person});

  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: 'Remove ${person.name}',
    visualDensity: VisualDensity.compact,
    icon: const Icon(Icons.close, size: 20),
    onPressed: () {
      final settings = ref.read(settingsRepositoryProvider);
      settings.setPersonHidden(person.id, true);
      showSnackOn(
        ScaffoldMessenger.of(context),
        "${firstName(person.name)} won't be suggested",
        actionLabel: 'Undo',
        onAction: () => settings.setPersonHidden(person.id, false),
      );
    },
  );
}

/// People you may know, sideways.
class PeopleStrip extends StatelessWidget {
  const PeopleStrip({super.key, required this.people});

  final List<MaybeFriend> people;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(_side, 0, _side, 12),
    // All as tall as the tallest.
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, p) in people.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            _PersonTile(maybe: p),
          ],
        ],
      ),
    ),
  );
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.maybe});

  final MaybeFriend maybe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = maybe.person;
    return SizedBox(
      width: 152,
      child: Card.outlined(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(Paths.person(p.id)),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: HidePersonButton(person: p),
              ),
              PersonAvatar(profileId: p.id, name: p.name, size: 64),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: Text(
                  p.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  maybeFriendText(maybe),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.all(8),
                child: AskButton(person: p),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
