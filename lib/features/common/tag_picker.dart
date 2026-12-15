import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/recipes/recipe_enums.dart';
import 'sheets.dart';

/// A sheet with every tag of one [kind] as chips. Each tap toggles a tag
/// at once through [onToggle]; [isSelected] is asked again after each tap.
/// With [canAdd], an "Add…" chip creates a new tag and selects it. A long
/// press renames or deletes a tag ([editTagInteractive]).
Future<void> showTagPicker(
  BuildContext context, {
  required TagKind kind,
  required bool Function(Tag tag) isSelected,
  required void Function(Tag tag) onToggle,
  bool canAdd = false,
  String? title,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (ctx) => StatefulBuilder(
    builder: (ctx, setSheet) => Consumer(
      builder: (ctx, ref, _) {
        final tags = [
          for (final t in ref.watch(tagsProvider).value ?? const <Tag>[])
            if (t.kind == kind) t,
        ];
        return SheetScaffold(
          title: title ?? kind.label,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in tags)
                    TagChip(
                      tag: t,
                      selected: isSelected(t),
                      onToggle: () {
                        onToggle(t);
                        setSheet(() {});
                      },
                      onDeleted: () {
                        if (isSelected(t)) onToggle(t);
                        setSheet(() {});
                      },
                    ),
                  if (canAdd)
                    ActionChip(
                      avatar: const Icon(Icons.add),
                      label: const Text('Add…'),
                      onPressed: () async {
                        final tag = await addTagInteractive(ctx, ref, kind);
                        if (tag != null && !isSelected(tag)) onToggle(tag);
                        setSheet(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const TagHint(),
            ],
          ),
        );
      },
    ),
  ),
);

/// Asks for a tag name and creates the tag (or finds the existing one).
Future<Tag?> addTagInteractive(
  BuildContext context,
  WidgetRef ref,
  TagKind kind,
) async {
  final repo = ref.read(tagRepositoryProvider);
  final name = await askText(
    context,
    title: kind == TagKind.custom ? 'New tag' : 'New ${kind.label} tag',
    hint: 'Name',
  );
  if (name == null) return null;
  return repo.addTag(kind, name);
}

/// A tag as a [FilterChip]: a tap toggles it, a long press renames or
/// deletes it (D-031). [onDeleted] runs after a delete, for the caller to
/// drop the tag from what's selected.
class TagChip extends ConsumerWidget {
  const TagChip({
    super.key,
    required this.tag,
    required this.selected,
    required this.onToggle,
    required this.onDeleted,
  });

  final Tag tag;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GestureDetector(
    onLongPress: () async {
      if (await editTagInteractive(context, ref, tag)) onDeleted();
    },
    child: FilterChip(
      label: Text(tag.name),
      selected: selected,
      onSelected: (_) => onToggle(),
    ),
  );
}

/// Says where renaming and deleting tags is (a long press isn't obvious).
class TagHint extends StatelessWidget {
  const TagHint({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      'Press and hold a tag to rename or delete it.',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// A tag's long-press dialog: how many recipes have it, then Rename or
/// Delete (D-031). True when the tag was deleted.
Future<bool> editTagInteractive(
  BuildContext context,
  WidgetRef ref,
  Tag tag,
) async {
  final repo = ref.read(tagRepositoryProvider);
  final count = await repo.recipeCount(tag.id);
  if (!context.mounted) return false;
  unfocus();
  final choice = await showDialog<_TagChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tag.name),
      content: Text(switch (count) {
        0 => 'No recipes have this tag.',
        1 =>
          '1 recipe has this tag. Deleting the tag takes it off that '
              'recipe.',
        _ =>
          '$count recipes have this tag. Deleting the tag takes it off '
              'them.',
      }),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, _TagChoice.rename),
          child: const Text('Rename'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(ctx, _TagChoice.delete),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (!context.mounted) return false;
  switch (choice) {
    case _TagChoice.delete:
      await repo.deleteTag(tag.id);
      return true;
    case _TagChoice.rename:
      final name = await askText(
        context,
        title: 'Rename tag',
        hint: 'Name',
        initial: tag.name,
        action: 'Rename',
      );
      if (name == null || name == tag.name || !context.mounted) return false;
      if (!await repo.renameTag(tag, name) && context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: Text('There\'s already a tag called "$name".'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
      return false;
    case null:
      return false;
  }
}

enum _TagChoice { rename, delete }
