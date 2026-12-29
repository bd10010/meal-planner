import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'social_providers.dart';

/// "Who can see it" (D-270, D-301) for the recipes [ids], with a tick
/// at what it is now when they agree. Says what changed, with Undo.
Future<void> showWhoCanSee(
  BuildContext context,
  WidgetRef ref,
  Iterable<String> ids,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(recipeRepositoryProvider);
  final many = ids.length > 1;
  final current = await repo.visibilityOf(ids);
  if (!context.mounted) return;
  final picked = await showAppSheet<RecipeVisibility>(
    context,
    builder: (ctx) => WhoCanSeeSheet(current: current, many: many),
  );
  if (picked == null || picked == current) return;
  final was = await repo.setVisibility(ids, picked);
  showSnackOn(
    messenger,
    '${switch (picked) {
      RecipeVisibility.public => 'Everyone',
      RecipeVisibility.friends => 'Only your friends',
      RecipeVisibility.private => 'Only you',
    }} can see ${many ? 'them' : 'it'}',
    actionLabel: 'Undo',
    onAction: () => repo.restoreVisibility(was),
  );
}

/// The icon for each choice.
IconData visibilityIcon(RecipeVisibility v) => switch (v) {
  RecipeVisibility.public => Icons.public,
  RecipeVisibility.friends => Icons.group_outlined,
  RecipeVisibility.private => Icons.lock_outline,
};

class WhoCanSeeSheet extends ConsumerWidget {
  const WhoCanSeeSheet({super.key, this.current, this.many = false});

  final RecipeVisibility? current;
  final bool many;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final signedIn = ref.watch(socialRepositoryProvider) != null;
    final private =
        signedIn && (ref.watch(myFriendsProvider).value?.isPrivate ?? false);
    return SheetScaffold(
      title: many ? 'Who can see them' : 'Who can see it',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!signedIn)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                "You're not signed in, so nobody else sees your recipes yet.",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final v in RecipeVisibility.values.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(visibilityIcon(v)),
              title: Text(v.label),
              subtitle: Text(switch (v) {
                RecipeVisibility.public when private =>
                  'Only friends for now: your account is private',
                RecipeVisibility.public => 'Anyone who uses the app',
                RecipeVisibility.friends => 'People you added as friends',
                RecipeVisibility.private => 'Stays on this phone',
              }),
              trailing: v == current
                  ? Icon(
                      Icons.check,
                      color: theme.colorScheme.primary,
                      semanticLabel: 'Now',
                    )
                  : null,
              onTap: () => Navigator.pop(context, v),
            ),
        ],
      ),
    );
  }
}
