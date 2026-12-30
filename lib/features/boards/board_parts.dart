import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/boards/boards.dart';
import '../../domain/boards/post_text.dart';
import '../../domain/format/durations.dart';
import '../../domain/recipes/recipe_names.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../library/post_photos.dart';
import '../library/social_parts.dart';
import '../library/social_providers.dart';
import '../plan/plan_format.dart' show plural;
import '../plan/shared/shared_format.dart';
import '../plan/shared/shared_parts.dart';
import '../plan/shared/shared_providers.dart';
import 'board_providers.dart';

/// Parts the Boards tab and a post's page share (5f).

/// Up, the score, and down: on a post, or on a reply ([isReply]). Shown at
/// once, and put back if the server says no.
class VoteButtons extends ConsumerStatefulWidget {
  const VoteButtons({
    super.key,
    required this.id,
    required this.votes,
    required this.mine,
    this.isReply = false,
  });

  final String id;

  /// As fetched.
  final BoardVotes votes;

  /// Your own: only the score.
  final bool mine;
  final bool isReply;

  @override
  ConsumerState<VoteButtons> createState() => _VoteButtonsState();
}

class _VoteButtonsState extends ConsumerState<VoteButtons> {
  bool _busy = false;

  Future<void> _tap(BoardVotes now, int vote) async {
    final repo = ref.read(boardRepositoryProvider);
    if (_busy || repo == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final changes = ref.read(voteChangesProvider.notifier);
    final next = now.tapped(vote);
    _busy = true;
    changes.put(widget.id, next);
    final ok = await trySocial(messenger, () async {
      changes.put(
        widget.id,
        widget.isReply
            ? await repo.voteReply(widget.id, next.mine)
            : await repo.votePost(widget.id, next.mine),
      );
    });
    if (!ok) changes.put(widget.id, now);
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final votes =
        ref.watch(voteChangesProvider.select((v) => v[widget.id])) ??
        widget.votes;
    final score = Text(
      '${votes.score}',
      semanticsLabel: 'Score ${votes.score}',
      style: theme.textTheme.labelLarge?.copyWith(
        color: votes.mine == 0 ? muted : theme.colorScheme.primary,
      ),
    );
    if (widget.mine) {
      return Padding(
        // As tall as the buttons others have here.
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert, size: 18, color: muted),
            const SizedBox(width: 4),
            score,
          ],
        ),
      );
    }
    Widget button(int vote) {
      final on = votes.mine == vote;
      return IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: on
            ? 'Take back your vote'
            : vote > 0
            ? 'Vote up'
            : 'Vote down',
        isSelected: on,
        color: on ? theme.colorScheme.primary : muted,
        icon: Icon(
          vote > 0
              ? (on ? Icons.thumb_up : Icons.thumb_up_outlined)
              : (on ? Icons.thumb_down : Icons.thumb_down_outlined),
          size: 18,
        ),
        onPressed: () => _tap(votes, vote),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [button(1), score, button(-1)],
    );
  }
}

/// "@ben · 2 h · edited", with the avatar; a tap opens their page.
class AuthorLine extends ConsumerWidget {
  const AuthorLine({
    super.key,
    required this.author,
    required this.at,
    this.edited = false,
    this.before,
    this.after,
    this.avatar = 20,
  });

  final BoardAuthor? author;
  final DateTime at;
  final bool edited;

  /// "Questions", in the list of every board.
  final String? before;

  /// "answers @sam".
  final String? after;
  final double avatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodySmall?.copyWith(color: muted);
    final who = author;
    final line = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (who != null) ...[
          PersonAvatar(profileId: who.id, name: who.name, size: avatar),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                if (before != null) TextSpan(text: '$before · '),
                TextSpan(
                  text: authorLabel(who),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (after != null) TextSpan(text: ' $after'),
                TextSpan(
                  text: ' · ${boardAgoText(at, ref.watch(clockProvider)())}',
                ),
                if (edited) const TextSpan(text: ' · edited'),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
    if (who == null) return line;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => context.push(Paths.person(who.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: line,
      ),
    );
  }
}

/// What someone wrote, with its web links and @names to tap.
/// [people]: profile ids of the usernames already on the page.
class PostText extends ConsumerStatefulWidget {
  const PostText(this.text, {super.key, this.people = const {}});

  final String text;
  final Map<String, String> people;

  @override
  ConsumerState<PostText> createState() => _PostTextState();
}

class _PostTextState extends ConsumerState<PostText> {
  final _taps = <TapGestureRecognizer>[];
  late List<TextPart> _parts;

  @override
  void initState() {
    super.initState();
    _cut();
  }

  @override
  void didUpdateWidget(PostText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _cut();
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _drop() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  void _cut() {
    _drop();
    _parts = textParts(widget.text);
    for (final p in _parts) {
      // One each, plain ones too, so they line up with [_parts].
      _taps.add(TapGestureRecognizer()..onTap = () => _open(p));
    }
  }

  Future<void> _open(TextPart part) async {
    if (part.link case final link?) return openWebLink(context, link);
    if (part.username case final name?) {
      return openUsername(context, ref, name, known: widget.people);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = TextStyle(color: theme.colorScheme.primary);
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, p) in _parts.indexed)
            p.link == null && p.username == null
                ? TextSpan(text: p.text)
                : TextSpan(
                    text: p.text,
                    style: p.link == null
                        ? link
                        : link.copyWith(decoration: TextDecoration.underline),
                    recognizer: _taps[i],
                  ),
        ],
      ),
      style: theme.textTheme.bodyLarge,
    );
  }
}

/// Opens a link from a post in the browser.
Future<void> openWebLink(BuildContext context, Uri link) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(link, mode: LaunchMode.externalApplication);
  } on Object catch (e) {
    debugPrint('Link $link: $e');
  }
  if (!opened) showSnackOn(messenger, "Couldn't open the link");
}

/// Opens the page of whoever has [username].
Future<void> openUsername(
  BuildContext context,
  WidgetRef ref,
  String username, {
  Map<String, String> known = const {},
}) async {
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final social = ref.read(socialRepositoryProvider);
  var id = known[username];
  if (id == null && social != null) {
    final asked = await trySocial(messenger, () async {
      id = (await social.searchPeople(
        '@$username',
      )).where((p) => p.username == username).firstOrNull?.id;
      // The search leaves yourself out.
      if (id == null && (await social.myFriends()).username == username) {
        id = ref.read(meIdProvider);
      }
    });
    if (!asked) return;
  }
  if (id case final id?) {
    router.push(Paths.person(id));
  } else {
    showSnackOn(messenger, 'Nobody is called @$username any more');
  }
}

/// The recipe with a post: a tap opens it, the bookmark saves it, and takes
/// it back (D-400). For one you can't open, only that it's there.
class PostRecipeCard extends ConsumerWidget {
  const PostRecipeCard({super.key, required this.recipe, this.compact = false});

  final PostRecipe recipe;

  /// In a list: its name alone.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final r = recipe.recipe;
    final small = theme.textTheme.bodySmall?.copyWith(color: muted);
    if (compact || r == null) {
      final line = Row(
        children: [
          Icon(
            r == null ? Icons.lock_outline : Icons.menu_book_outlined,
            size: 16,
            color: muted,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              r?.title ?? "A recipe you can't open",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: small,
            ),
          ),
        ],
      );
      return compact
          ? line
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: line,
            );
    }
    final mine = r.ownerId == ref.watch(meIdProvider);
    final saved =
        !mine &&
        (ref
                .watch(myRecipeNamesProvider)
                .value
                ?.contains(recipeNameKey(r.title)) ??
            false);
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
        leading: SizedBox.square(
          dimension: 48,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: RemotePhoto(
              remote: r.cover,
              title: r.title,
              colorKey: r.cuisine,
            ),
          ),
        ),
        title: Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            mine ? 'Your recipe' : firstName(r.ownerName),
            if (r.minutes case final m?) formatMinutes(m),
          ].join(' · '),
        ),
        trailing: mine
            ? null
            : IconButton(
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
        onTap: () {
          unfocus();
          context.push(mine ? Paths.recipe(r.id) : Paths.browse(r.id));
        },
      ),
    );
  }
}

/// A post in the list.
class PostTile extends StatelessWidget {
  const PostTile({super.key, required this.post, this.showBoard = true});

  final BoardPost post;

  /// Off on a board of its own.
  final bool showBoard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final p = post;
    return InkWell(
      onTap: () {
        unfocus();
        context.push(Paths.boardPost(p.id));
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AuthorLine(
              author: p.author,
              at: p.createdAt,
              before: showBoard ? p.boardName : null,
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (p.text.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            p.text.replaceAll(RegExp(r'\s*\n\s*'), ' '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (p.photos.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  _Thumbnail(post: p),
                ],
              ],
            ),
            if (p.recipe case final recipe?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: PostRecipeCard(recipe: recipe, compact: true),
              ),
            Row(
              children: [
                // The thumb lines up with the text above.
                Transform.translate(
                  offset: const Offset(-10, 0),
                  child: VoteButtons(id: p.id, votes: p.votes, mine: p.mine),
                ),
                Icon(Icons.chat_bubble_outline, size: 16, color: muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    plural(p.replies, 'reply', 'replies'),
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
    );
  }
}

/// A post's first photo in the list, and how many there are.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.post});

  final BoardPost post;

  @override
  Widget build(BuildContext context) {
    final count = post.photos.length;
    return Semantics(
      image: true,
      label: plural(count, 'photo', 'photos'),
      child: SizedBox.square(
        dimension: 72,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: RemotePhoto(
                  remote: post.photos.first,
                  title: post.title,
                ),
              ),
              if (count > 1)
                Positioned(right: 4, bottom: 4, child: PhotoCount('$count')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Over what was there before, when it couldn't be asked for again.
class OldNews extends StatelessWidget {
  const OldNews(this.error, {super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = error;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Text(
        '${e is SocialException ? e.message : "Couldn't load this again."} '
        'This is from before.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Whether your account is private: then even an Everyone recipe opens
/// for friends only.
bool accountIsPrivate(WidgetRef ref) =>
    ref.watch(myFriendsProvider).value?.isPrivate ?? false;
