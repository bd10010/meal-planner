import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/recipes/versions.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../import/import_screen.dart';
import '../import/photo_recipe_screen.dart';
import '../plan/plan_pickers.dart';

/// Versions of a recipe on its page (D-230): Chili A, B, C, each a whole
/// recipe of its own.

/// "A ★4", "B ★5", "C": a version's letter and its stars.
String versionChipText(RecipeVersion v) =>
    v.rating == null ? v.letter : '${v.letter} ★${v.rating}';

/// "Best tasting: B · Quickest: C, 30 min": what a plan would take with
/// each choice; null when the versions say nothing apart (no stars, no
/// times).
String? versionHint(List<RecipeVersion> versions) {
  VersionFacts facts(RecipeVersion v) =>
      (rating: v.rating, minutes: v.totalMinutes, order: versions.indexOf(v));
  final parts = [
    if (versions.any((v) => v.rating != null))
      'Best tasting: '
          '${pickVersion(versions, VersionChoice.bestTasting, facts).letter}',
    if (versions.any((v) => v.totalMinutes != null))
      switch (pickVersion(versions, VersionChoice.quickest, facts)) {
        final q => 'Quickest: ${q.letter}, ${formatMinutes(q.totalMinutes!)}',
      },
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// The page's switcher: a chip for each version (this one selected) and
/// "+" to add one. Nothing for a recipe without versions (its ⋮ menu has
/// "Add a version").
class VersionsRow extends ConsumerWidget {
  const VersionsRow({
    super.key,
    required this.recipeId,
    required this.onSelected,
  });

  final String recipeId;

  /// Another version tapped: the page shows it in place.
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versions =
        ref.watch(recipeVersionsProvider(recipeId)).value ?? const [];
    if (versions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final hint = versionHint(versions);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Versions', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in versions)
                ChoiceChip(
                  label: Text(versionChipText(v)),
                  tooltip: v.title,
                  selected: v.id == recipeId,
                  // Never null: a chip without one looks greyed out.
                  onSelected: (_) {
                    if (v.id != recipeId) onSelected(v.id);
                  },
                ),
              ActionChip(
                avatar: const Icon(Icons.add),
                label: const Text('Add'),
                tooltip: 'Add a version',
                onPressed: () => showAddVersionSheet(context, ref, recipeId),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Add a version": a copy of this one to change (D-387), from a link,
/// pasted, from a photo, typed in, or a recipe already saved (D-230).
Future<void> showAddVersionSheet(
  BuildContext context,
  WidgetRef ref,
  String recipeId,
) => showAppSheet<void>(
  context,
  // Taller than half the screen, and it scrolls on a small one.
  scrollControlled: true,
  builder: (ctx) => SheetScaffold(
    title: 'Add a version',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.copy),
          title: const Text('Copy this recipe'),
          subtitle: const Text('Then change what you like'),
          onTap: () {
            Navigator.pop(ctx);
            context.push(Paths.copyAsVersion(recipeId));
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.link),
          title: const Text('From a link'),
          onTap: () {
            Navigator.pop(ctx);
            importFromLink(context, versionOf: recipeId);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.content_paste),
          title: const Text('Paste a recipe'),
          subtitle: const Text('Copy its text on any page first'),
          onTap: () {
            Navigator.pop(ctx);
            pasteRecipe(context, versionOf: recipeId);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('From a photo'),
          subtitle: const Text('A cookbook page, a card or a screenshot'),
          onTap: () {
            Navigator.pop(ctx);
            recipeFromPhoto(context, versionOf: recipeId);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.edit_note),
          title: const Text('Type it in'),
          onTap: () {
            Navigator.pop(ctx);
            context.push(Paths.newVersion(recipeId));
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.library_books_outlined),
          title: const Text('One I already have'),
          subtitle: const Text('A recipe in your Library'),
          onTap: () {
            Navigator.pop(ctx);
            _joinHere(context, ref, recipeId);
          },
        ),
      ],
    ),
  ),
);

/// The recipes not to offer for joining [recipeId]'s dish: it and its
/// versions.
Future<Set<String>> _dishIds(WidgetRef ref, String recipeId) async => {
  recipeId,
  for (final v in await ref.read(recipeRepositoryProvider).versionsOf(recipeId))
    v.id,
};

/// "One I already have": a saved recipe joins [recipeId]'s dish.
Future<void> _joinHere(
  BuildContext context,
  WidgetRef ref,
  String recipeId,
) async {
  final repo = ref.read(recipeRepositoryProvider);
  final except = await _dishIds(ref, recipeId);
  if (!context.mounted) return;
  final card = await pickRecipe(
    context,
    title: 'Which recipe is a version?',
    except: except,
  );
  if (card == null || !context.mounted) return;
  await repo.joinDish(card.id, into: recipeId);
  final letter = (await repo.versionsOf(
    recipeId,
  )).where((v) => v.id == card.id).firstOrNull?.letter;
  if (!context.mounted) return;
  showSnack(
    context,
    letter == null
        ? '${card.title} is a version now'
        : '${card.title} is '
              'version $letter',
    // A dish that joined with its own versions has no simple undo.
    actionLabel: card.versions > 1 ? null : 'Undo',
    onAction: card.versions > 1 ? null : () => repo.leaveDish(card.id),
  );
}

/// ⋮ "Make a version of…": this recipe joins another's dish.
Future<void> makeVersionOf(
  BuildContext context,
  WidgetRef ref,
  String recipeId,
) async {
  final repo = ref.read(recipeRepositoryProvider);
  final except = await _dishIds(ref, recipeId);
  if (!context.mounted) return;
  final card = await pickRecipe(
    context,
    title: 'A version of…',
    except: except,
  );
  if (card == null || !context.mounted) return;
  await repo.joinDish(recipeId, into: card.id);
  final letter = (await repo.versionsOf(
    recipeId,
  )).where((v) => v.id == recipeId).firstOrNull?.letter;
  if (!context.mounted) return;
  showSnack(
    context,
    letter == null
        ? 'A version of ${card.title}'
        : 'Version $letter of ${card.title}',
    actionLabel: 'Undo',
    onAction: () => repo.leaveDish(recipeId),
  );
}

/// ⋮ "Make it its own recipe": out of its dish, with Undo.
Future<void> leaveVersions(
  BuildContext context,
  WidgetRef ref,
  String recipeId,
) async {
  final repo = ref.read(recipeRepositoryProvider);
  final was = await repo.leaveDish(recipeId);
  if (was == null || !context.mounted) return;
  showSnack(
    context,
    'Its own recipe now',
    actionLabel: 'Undo',
    onAction: () => repo.undoLeaveDish(recipeId, was),
  );
}
