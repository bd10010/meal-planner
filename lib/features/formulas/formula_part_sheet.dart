import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/planner.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../ingredients/own_food_sheet.dart';
import '../plan/plan_providers.dart';
import '../recipe/recipe_parts.dart' show MutedText;
import '../recipe/sides_parts.dart' show anyTagLabel, sideMatches;
import 'formula_format.dart';

/// The sheet for one part of a meal formula (D-415): how many dishes, and
/// what a plan can pick them from: "Any side", tags, simple foods, and
/// recipes found by name. Laid out like "Suggested sides" (D-220). Returns
/// the part as the sheet left it, however it's closed.
Future<FormulaPart> editFormulaPart(
  BuildContext context, {
  required FormulaPart part,
  required bool isMain,
}) async {
  var edited = part;
  await showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (_) =>
        _PartSheet(part: part, isMain: isMain, onChanged: (p) => edited = p),
  );
  return edited;
}

class _PartSheet extends ConsumerStatefulWidget {
  const _PartSheet({
    required this.part,
    required this.isMain,
    required this.onChanged,
  });

  final FormulaPart part;
  final bool isMain;
  final ValueChanged<FormulaPart> onChanged;

  @override
  ConsumerState<_PartSheet> createState() => _PartSheetState();
}

class _PartSheetState extends ConsumerState<_PartSheet> {
  final _search = TextEditingController();
  final _searchKey = GlobalKey();
  late FormulaPart _part = widget.part;

  /// Simple foods made here, newest first: shown first, not somewhere down
  /// the A-to-Z list.
  final List<String> _madeHere = [];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set(FormulaPart p) {
    widget.onChanged(p);
    setState(() => _part = p);
  }

  static List<String> _toggled(List<String> ids, String id) => ids.contains(id)
      ? [
          for (final i in ids)
            if (i != id) i,
        ]
      : [...ids, id];

  void _toggleRecipe(String id) =>
      _set(_part.copyWith(recipeIds: _toggled(_part.recipeIds, id)));

  void _toggleTag(String id) =>
      _set(_part.copyWith(tagIds: _toggled(_part.tagIds, id)));

  void _toggleSides() => _set(_part.copyWith(anySide: !_part.anySide));

  /// Typing in the search moves it to the top of the sheet, for room above
  /// the keyboard (D-220); a jump, as an animation gets cancelled (L-230).
  void _scrollSearchUp() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _searchKey.currentContext;
      if (box == null || !box.mounted) return;
      Scrollable.ensureVisible(box);
    });
  }

  Future<void> _newItem() async {
    final foods = ref.read(ownFoodRepositoryProvider);
    final foodId = await showOwnFoodSheet(context);
    if (foodId == null) return;
    final item = await foods.sideItemOf(foodId);
    if (item == null || !mounted) return;
    _madeHere.insert(0, item.id);
    if (!_part.recipeIds.contains(item.id)) _toggleRecipe(item.id);
  }

  Widget _chips(List<Widget> chips) =>
      Wrap(spacing: 8, runSpacing: 8, children: chips);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = ref.watch(formulaChoicesProvider).value ?? const FormulaChoices();
    final query = _search.text.trim();
    final searching = query.isNotEmpty;
    bool matches(String name) => sideMatches(name, query);

    final sideShown = matches(anySideLabel);
    final tags = [
      // A picked tag that isn't offered (its last recipe is gone) stays.
      for (final id in _part.tagIds)
        if (c.tagNames[id] case final name? when !c.tags.any((t) => t.id == id))
          (id: id, name: name),
      for (final t in c.tags) (id: t.id, name: t.name),
    ].where((t) => matches(anyTagLabel(t.name))).toList();
    final itemIds = {for (final i in c.items) i.id};
    final items = [
      for (final id in _madeHere) ...c.items.where((i) => i.id == id),
      for (final i in c.items)
        if (!_madeHere.contains(i.id)) i,
    ].where((i) => matches(i.title)).toList();
    final found = !searching
        ? const <RecipeCard>[]
        : [
            for (final r
                in ref.watch(recipeSearchProvider(query)).value ??
                    const <RecipeCard>[])
              if (c.titles.containsKey(r.id) && !itemIds.contains(r.id)) r,
          ].take(8).toList();
    final nothingFound =
        searching &&
        !sideShown &&
        tags.isEmpty &&
        items.isEmpty &&
        found.isEmpty;

    InputChip picked(IconData icon, String label, VoidCallback remove) =>
        InputChip(
          avatar: Icon(icon),
          label: Text(label),
          deleteButtonTooltipMessage: 'Take off',
          onDeleted: remove,
        );
    final pickedChips = [
      if (_part.anySide)
        picked(Icons.sell_outlined, anySideLabel, _toggleSides),
      for (final id in _part.tagIds)
        if (c.tagNames[id] case final name?)
          picked(Icons.sell_outlined, anyTagLabel(name), () => _toggleTag(id)),
      for (final id in _part.recipeIds)
        if (c.titles[id] case final title?)
          picked(Icons.restaurant_outlined, title, () => _toggleRecipe(id)),
    ];

    return SheetScaffold(
      title: widget.isMain ? 'Main dish' : 'Another dish',
      avoidKeyboard: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(
            'How many',
            first: true,
            info:
                'How many dishes a plan picks from what you tick below, all '
                'different.',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Fewer',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: _part.count > 1
                      ? () => _set(_part.copyWith(count: _part.count - 1))
                      : null,
                ),
                SizedBox(
                  width: 32,
                  child: Text(
                    '${_part.count}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'More',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _part.count < FormulaPart.most
                      ? () => _set(_part.copyWith(count: _part.count + 1))
                      : null,
                ),
              ],
            ),
          ),
          const SectionHeading(
            'Pick from',
            info: 'What a plan can pick for this line. Tap × to take one off.',
          ),
          const SizedBox(height: 8),
          if (pickedChips.isEmpty)
            const MutedText('Nothing yet. Tick some below.')
          else
            _chips(pickedChips),
          if (!_part.isEmpty && c.tooFew(_part))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                tooFewText(_part, c),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const Divider(height: 32),
          TextField(
            key: _searchKey,
            controller: _search,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Search',
              hintText: 'Recipes, simple foods, tags',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: searching
                  ? IconButton(
                      tooltip: 'Clear the search',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_search.clear),
                    )
                  : null,
            ),
            onChanged: (text) {
              if (text.trim().isNotEmpty) _scrollSearchUp();
              setState(() {});
            },
          ),
          if (nothingFound) ...[
            const SizedBox(height: 12),
            MutedText('Nothing called "$query".'),
            const SizedBox(height: 8),
            ActionChip(
              avatar: const Icon(Icons.add),
              label: const Text('New simple food'),
              onPressed: _newItem,
            ),
          ],
          if (found.isNotEmpty) ...[
            const SectionHeading('Recipes'),
            const SizedBox(height: 8),
            _chips([
              for (final r in found)
                FilterChip(
                  label: Text(r.title),
                  selected: _part.recipeIds.contains(r.id),
                  onSelected: (_) => _toggleRecipe(r.id),
                ),
            ]),
          ],
          if (!searching || sideShown || tags.isNotEmpty) ...[
            const SectionHeading(
              'Kinds of dish',
              info:
                  'Tick a tag, and a plan can pick any recipe with it. To '
                  'get one for sandwiches, add the tag Sandwich to your '
                  'sandwich recipes.\n'
                  'Any side is every recipe tagged Side, and the simple '
                  'foods marked as good for that meal in More → Foods.',
            ),
            const SizedBox(height: 8),
            _chips([
              if (sideShown)
                FilterChip(
                  label: const Text(anySideLabel),
                  selected: _part.anySide,
                  onSelected: (_) => _toggleSides(),
                ),
              for (final t in tags)
                FilterChip(
                  label: Text(anyTagLabel(t.name)),
                  selected: _part.tagIds.contains(t.id),
                  onSelected: (_) => _toggleTag(t.id),
                ),
            ]),
          ],
          if (!searching || items.isNotEmpty) ...[
            const SectionHeading(
              'Simple foods',
              info:
                  'Foods that need no recipe, like chips or a banana. They '
                  'are kept in More → Foods.',
            ),
            const SizedBox(height: 8),
            _chips([
              ActionChip(
                avatar: const Icon(Icons.add),
                label: const Text('New simple food'),
                onPressed: _newItem,
              ),
              for (final i in items)
                FilterChip(
                  label: Text(i.title),
                  selected: _part.recipeIds.contains(i.id),
                  onSelected: (_) => _toggleRecipe(i.id),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}
