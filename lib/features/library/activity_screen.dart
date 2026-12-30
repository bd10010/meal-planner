import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/sharing/social.dart';
import '../plan/plan_providers.dart';
import '../plan/shared/shared_parts.dart' show PersonAvatar;
import '../plan/shared/shared_providers.dart';
import 'comments_sheet.dart';
import 'social_format.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// A number on an icon, up to "99+"; nothing at 0.
class NewsBadge extends StatelessWidget {
  const NewsBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    label: Text(count > 99 ? '99+' : '$count'),
    child: child,
  );
}

/// The Library's bell, with how much is new (5e, D-310).
class ActivityBell extends ConsumerWidget {
  const ActivityBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(activityCountProvider).value ?? 0;
    return IconButton(
      tooltip: count == 0 ? 'What\'s new' : 'What\'s new, $count',
      icon: NewsBadge(
        count: count,
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () => context.push(Paths.activity),
    );
  }
}

/// What happened (5e, D-310): comments, likes on your recipes, and people
/// who want to be friends or are now. The new ones are marked until you
/// leave.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  /// Told the server it's been looked at, up to the newest line it sent.
  Future<void> _seen(BellPage page) async {
    final social = ref.read(socialRepositoryProvider);
    final until = page.newest;
    if (social == null || until == null || !page.anyNew) return;
    try {
      await social.markActivitySeen(until);
    } on SocialException {
      return; // The number stays, and the next look tries again.
    }
    if (mounted) ref.invalidate(activityCountProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activityProvider, (_, next) {
      if (next case AsyncData(:final value)) _seen(value);
    });
    final async = ref.watch(activityProvider);
    return Scaffold(
      appBar: AppBar(title: const Text("What's new")),
      body: RefreshIndicator(
        onRefresh: () => pullAgain(ref, activityProvider.future),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            switch (async) {
              AsyncValue(value: (:final lines, newest: _, anyNew: _)?)
                  when lines.isEmpty =>
                const SocialMessage(
                  icon: Icons.notifications_none,
                  title: 'Nothing new',
                  text:
                      'Comments and likes on what you share, friend '
                      'requests and plan invites show up here.',
                ),
              AsyncValue(value: (:final lines, newest: _, anyNew: _)?) =>
                SliverPadding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 16,
                  ),
                  sliver: SliverList.builder(
                    itemCount: lines.length,
                    itemBuilder: (context, i) => _ActivityTile(line: lines[i]),
                  ),
                ),
              AsyncValue(:final error?) => SocialMessage.failed(
                error,
                onRetry: () => ref.invalidate(activityProvider),
              ),
              _ => socialLoading,
            },
          ],
        ),
      ),
    );
  }
}

/// A line's words, without who: [who] is shown in bold before it.
({String who, String what}) activityText(Activity a) {
  final name = a.personName.isEmpty ? 'Someone' : a.personName;
  final about = a.postId == null
      ? a.recipeTitle
      : a.recipeMine
      ? 'post about ${a.recipeTitle}'
      : 'a post about ${a.recipeTitle}';
  return switch (a.kind) {
    ActivityKind.comment => (
      who: name,
      what: a.recipeMine ? 'commented on your $about' : 'commented on $about',
    ),
    ActivityKind.likes => (
      who: likesText(a.likes),
      what: '${a.likes.count == 1 ? 'likes' : 'like'} your $about',
    ),
    ActivityKind.request => (who: name, what: 'wants to be friends'),
    ActivityKind.friends => (who: name, what: 'and you are friends now'),
    ActivityKind.made => (who: name, what: 'made your ${a.recipeTitle}'),
    ActivityKind.invite => (
      who: name,
      what: 'invited you to the plan ${a.planName}',
    ),
  };
}

class _ActivityTile extends ConsumerWidget {
  const _ActivityTile({required this.line});

  final Activity line;

  void _open(BuildContext context, WidgetRef ref) {
    final a = line;
    void open() {
      if (a.postId case final id?) {
        context.push(Paths.post(id));
      } else if (a.recipeId case final id?) {
        context.push(a.recipeMine ? Paths.recipe(id) : Paths.browse(id));
      }
    }

    switch (a.kind) {
      case ActivityKind.comment when a.recipeId != null:
        showComments(
          context,
          place: (id: a.recipeId!, isPost: false),
          onOpen: open,
        );
      // A post's page has its comments on it.
      case ActivityKind.comment || ActivityKind.likes || ActivityKind.made:
        open();
      case ActivityKind.request || ActivityKind.friends:
        if (a.personId case final id?) context.push(Paths.person(id));
      // Plan → Shared, where it's answered.
      case ActivityKind.invite:
        ref.read(planSelectionProvider.notifier).clear();
        ref.read(planViewProvider.notifier).set(PlanView.period);
        ref.read(planTabProvider.notifier).set(PlanTab.shared);
        askPlanInvitesAgain(ref);
        context.go(Paths.plan);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final a = line;
    final (:who, :what) = activityText(a);
    final ago = agoText(
      a.at,
      ref.watch(clockProvider)(),
      DateFormat.MMMd().format,
    );
    return ListTile(
      tileColor: a.isNew
          ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.5)
          : null,
      leading: a.kind == ActivityKind.likes
          ? CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(
                Icons.favorite,
                size: 20,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            )
          : PersonAvatar(
              profileId: a.personId ?? '',
              name: a.personName,
              size: 40,
            ),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: who,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: ' $what'),
          ],
        ),
      ),
      subtitle: Text(
        a.text.isEmpty ? ago : '"${a.text}" · $ago',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: switch (a.kind) {
        ActivityKind.comment ||
        ActivityKind.likes ||
        ActivityKind.made => SizedBox.square(
          dimension: 48,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: RemotePhoto(remote: a.recipeCover, title: a.recipeTitle),
          ),
        ),
        ActivityKind.request || ActivityKind.invite => Text(
          'Answer',
          style: TextStyle(color: theme.colorScheme.primary),
        ),
        ActivityKind.friends => null,
      },
      onTap: () => _open(context, ref),
    );
  }
}
