import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/planner.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../ingredients/own_food_sheet.dart';
import '../plan/plan_providers.dart';
import 'recipe_parts.dart';

/// Whether a recipe's page shows "Goes with": not for a side, sauce,
/// dessert or drink of its own ([isSideOnly], D-035), which never leads a
/// meal (D-115).
bool showsGoesWith(RecipeDetail d) =>
    !isSideOnly([for (final t in d.tagsOf(TagKind.course)) t.name]);

/// What a recipe's sides come to, in a line: how many the planner adds
/// and where they come from (D-115).
String sidesSummary({
  required int count,
  required bool onlyListed,
  required bool hasList,
}) {
  if (count == 0) {
    return hasList ? 'Plans add no sides with it.' : 'No sides yet.';
  }
  final n = count == 1 ? '1 side' : '$count sides';
  if (!hasList) return 'Plans add $n with it: any side.';
  return onlyListed
      ? 'Plans add $n with it, only from these.'
      : 'Plans add $n with it, mostly from these.';
}

/// The recipe page's "Goes with" (D-115): how many sides a plan adds with
/// this recipe, and the side recipes and kinds of side that go with it.
/// "Pick sides" opens [showSidesSheet].
class GoesWithSection extends StatelessWidget {
  const GoesWithSection({super.key, required this.detail});

  final RecipeDetail detail;

  @override
  Widget build(BuildContext context) {
    final r = detail.recipe;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Row(
          children: [
            Expanded(
              child: Text('Goes with', style: theme.textTheme.titleMedium),
            ),
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Pick sides'),
              onPressed: () => showSidesSheet(context, detail),
            ),
          ],
        ),
        MutedText(
          sidesSummary(
            count: r.sideCount,
            onlyListed: r.onlyListedSides,
            hasList: detail.goesWith.isNotEmpty,
          ),
        ),
        if (detail.goesWith.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in detail.goesWith)
                if (item.recipeId case final id?)
                  ActionChip(
                    avatar: const Icon(Icons.restaurant_outlined),
                    label: Text(item.name),
                    tooltip: 'Open ${item.name}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => context.push(Paths.recipe(id)),
                  )
                else
                  Chip(
                    avatar: const Icon(Icons.sell_outlined),
                    label: Text(anyTagLabel(item.name)),
                    visualDensity: VisualDensity.compact,
                  ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A tag on the "Goes with" list stands for every recipe with it.
String anyTagLabel(String tagName) => 'Any $tagName';

/// The recipe page's "Pick sides": the "Goes with" sheet for [d], saved
/// when it closes, however it closes (D-115).
Future<void> showSidesSheet(BuildContext context, RecipeDetail d) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final edit = SidesEdit(
    count: d.recipe.sideCount,
    onlyListed: d.recipe.onlyListedSides,
    list: [for (final item in d.goesWith) item.draft],
    names: {for (final item in d.goesWith) item.draft: item.name},
  );
  final before = edit.key;
  await editSides(context, edit: edit, selfId: d.recipe.id);
  if (edit.key == before) return;
  // Deleted sides the page didn't show stay on the list (Undo, D-115).
  final hidden = [
    for (final s in d.toDraft().goesWith)
      if (!d.goesWith.any((item) => item.draft == s)) s,
  ];
  await container
      .read(recipeRepositoryProvider)
      .setSides(
        d.recipe.id,
        sideCount: edit.count,
        onlyListedSides: edit.onlyListed && edit.list.isNotEmpty,
        goesWith: [...edit.list, ...hidden],
      );
}

/// The "Goes with" sheet: how many sides, the sides (recipes with the
/// course tag Side and their tags as chips, single items with a "New"
/// chip, any other recipe found by name), and "Only these sides". Changes
/// [edit] as it goes; the caller saves it (the page at once, the editor
/// with Save, D-190). [selfId]: the recipe itself, never its own side.
Future<void> editSides(
  BuildContext context, {
  required SidesEdit edit,
  String? selfId,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _SidesSheet(selfId: selfId, edit: edit),
);

/// A recipe's sides as the "Goes with" sheet changes them.
class SidesEdit {
  SidesEdit({
    required this.count,
    required this.onlyListed,
    required this.list,
    Map<SideDraft, String>? names,
  }) : names = names ?? {};

  int count;
  bool onlyListed;
  final List<SideDraft> list;

  /// The name of each side picked, as the chips show it (a tag's without
  /// "Any").
  final Map<SideDraft, String> names;

  String get key =>
      '$count $onlyListed ${[for (final s in list) s.recipeId ?? 't:${s.tagId}'].join(',')}';

  bool has(SideDraft s) => list.contains(s);

  /// Adds or removes [s], named [name]. The first side picked makes a
  /// recipe with no sides get one, as picking a side means wanting it.
  void toggle(SideDraft s, String name) {
    if (!list.remove(s)) {
      list.add(s);
      names[s] = name;
      if (count == 0) count = 1;
    }
  }
}

class _SidesSheet extends ConsumerStatefulWidget {
  const _SidesSheet({required this.selfId, required this.edit});

  final String? selfId;
  final SidesEdit edit;

  @override
  ConsumerState<_SidesSheet> createState() => _SidesSheetState();
}

class _SidesSheetState extends ConsumerState<_SidesSheet> {
  final _search = TextEditingController();

  /// The search results, to scroll them above the keyboard once they
  /// come (they arrive after the typing, from the database).
  final _results = GlobalKey();
  String? _scrolledFor;

  void _showResults(String query) {
    if (query == _scrolledFor) return;
    _scrolledFor = query;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final results = _results.currentContext;
      if (results == null || !results.mounted) return;
      Scrollable.ensureVisible(
        results,
        duration: const Duration(milliseconds: 150),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  SidesEdit get edit => widget.edit;
  String? get selfId => widget.selfId;

  /// Single items made here, newest first: shown right after "New single
  /// item", not somewhere down the A-to-Z list (seen on the emulator).
  final List<String> _madeHere = [];

  /// "New single item": the food form (D-104); the food saved is ticked
  /// here at once (D-190). Restaurant food never is (D-180).
  Future<void> _newItem() async {
    final foods = ref.read(ownFoodRepositoryProvider);
    final foodId = await showOwnFoodSheet(context);
    if (foodId == null) return;
    final item = await foods.sideItemOf(foodId);
    if (item == null || !mounted) return;
    final s = SideDraft.recipe(item.id);
    setState(() {
      _madeHere.insert(0, item.id);
      if (!edit.has(s)) edit.toggle(s, item.title);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final choices = ref.watch(sideChoicesProvider).value ?? const SideChoices();
    final sideIds = {
      for (final r in choices.recipes) r.id,
      for (final r in choices.items) r.id,
    };
    // Listed recipes that aren't sides (found by name) come first.
    final recipes = [
      for (final s in edit.list)
        if (s.recipeId case final id? when !sideIds.contains(id))
          (id: id, title: edit.names[SideDraft.recipe(id)] ?? ''),
      for (final r in choices.recipes)
        if (r.id != selfId) r,
    ];
    final items = [
      for (final id in _madeHere) ...choices.items.where((r) => r.id == id),
      for (final r in choices.items)
        if (!_madeHere.contains(r.id)) r,
    ];
    final tagIds = {for (final t in choices.tags) t.id};
    final listedTags = [
      for (final t in ref.watch(tagsProvider).value ?? const <Tag>[])
        if (edit.has(SideDraft.tag(t.id)) && !tagIds.contains(t.id)) t,
    ];
    final tags = [...listedTags, ...choices.tags];
    final query = _search.text.trim();
    final shown = {for (final r in recipes) r.id};
    final found = query.isEmpty
        ? const <RecipeCard>[]
        : [
            for (final c
                in ref.watch(recipeSearchProvider(query)).value ??
                    const <RecipeCard>[])
              if (c.id != selfId && !shown.contains(c.id)) c,
          ].take(5).toList();
    if (found.isNotEmpty) _showResults(query);

    return SheetScaffold(
      title: 'Goes with',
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
            'Number of sides',
            first: true,
            info:
                'How many sides Generate adds when it plans this recipe. '
                'It picks them from what you tick below.',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Fewer sides',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: edit.count > 0
                      ? () => setState(() => edit.count--)
                      : null,
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    edit.count == 0 ? 'None' : '${edit.count}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'More sides',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: edit.count < maxSides
                      ? () => setState(() => edit.count++)
                      : null,
                ),
              ],
            ),
          ),
          const SectionHeading(
            'Side recipes',
            info: 'Recipes tagged Side. Tick the ones that go with this one.',
          ),
          const SizedBox(height: 8),
          if (recipes.isEmpty)
            const MutedText(
              'No recipes tagged Side yet. Find one by name below.',
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in recipes)
                  FilterChip(
                    label: Text(r.title),
                    selected: edit.has(SideDraft.recipe(r.id)),
                    onSelected: (_) => setState(
                      () => edit.toggle(SideDraft.recipe(r.id), r.title),
                    ),
                  ),
              ],
            ),
          // Chips, a banana: own ingredients as single items (D-108).
          const SectionHeading(
            'Single items',
            info: 'Foods from More → My foods, like chips or a banana.',
          ),
          const SizedBox(height: 8),
          // "New" first: with the starter list there are some 50 items.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.add),
                label: const Text('New single item'),
                onPressed: _newItem,
              ),
              for (final r in items)
                FilterChip(
                  label: Text(r.title),
                  selected: edit.has(SideDraft.recipe(r.id)),
                  onSelected: (_) => setState(
                    () => edit.toggle(SideDraft.recipe(r.id), r.title),
                  ),
                ),
            ],
          ),
          const SectionHeading(
            'Kinds of side',
            info:
                'Tick a tag (like Veggie) and any side with it can be '
                'picked.',
          ),
          const SizedBox(height: 8),
          if (tags.isEmpty)
            const MutedText(
              'Tag your sides (like Veggie or Salad) to pick a whole kind '
              'here.',
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in tags)
                  FilterChip(
                    label: Text(anyTagLabel(t.name)),
                    selected: edit.has(SideDraft.tag(t.id)),
                    onSelected: (_) => setState(
                      () => edit.toggle(SideDraft.tag(t.id), t.name),
                    ),
                  ),
              ],
            ),
          const Divider(height: 32),
          TextField(
            controller: _search,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Another recipe',
              hintText: 'Find it by name',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (found.isNotEmpty)
            Column(
              key: _results,
              children: [
                for (final c in found)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.title),
                    trailing: const Icon(Icons.add),
                    onTap: () => setState(() {
                      edit.toggle(SideDraft.recipe(c.id), c.title);
                      _search.clear();
                      unfocus();
                    }),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Only these sides'),
            subtitle: Text(
              edit.list.isEmpty
                  ? 'Pick some sides first.'
                  : edit.onlyListed
                  ? 'Never another side, even when a plan picks sides at '
                        'random.'
                  : 'Mostly these, now and then another side for variety.',
            ),
            value: edit.onlyListed && edit.list.isNotEmpty,
            onChanged: edit.list.isEmpty
                ? null
                : (v) => setState(() => edit.onlyListed = v ?? false),
          ),
        ],
      ),
    );
  }
}
