import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/recipes/recipe_enums.dart';
import 'sheets.dart';

/// A sheet with every tag of one [kind] as chips. Each tap toggles a tag
/// at once through [onToggle]; [isSelected] is asked again after each tap.
/// With [canAdd], an "Add…" chip creates a new tag and selects it.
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
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in tags)
                FilterChip(
                  label: Text(t.name),
                  selected: isSelected(t),
                  onSelected: (_) {
                    onToggle(t);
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
