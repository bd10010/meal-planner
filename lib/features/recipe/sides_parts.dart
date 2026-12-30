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
import '../common/snack.dart';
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

/// The recipe page's "Suggested sides" (D-115, named in D-405): how many sides a plan adds with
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
              child: Text(
                'Suggested sides',
                style: theme.textTheme.titleMedium,
              ),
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
                InputChip(
                  avatar: Icon(
                    item.recipeId != null
                        ? Icons.restaurant_outlined
                        : Icons.sell_outlined,
                  ),
                  label: Text(
                    item.recipeId != null ? item.name : anyTagLabel(item.name),
                  ),
                  tooltip: item.recipeId != null ? 'Open ${item.name}' : null,
                  visualDensity: VisualDensity.compact,
                  onPressed: switch (item.recipeId) {
                    final id? => () => context.push(Paths.recipe(id)),
                    null => null,
                  },
                  deleteButtonTooltipMessage: 'Take off the list',
                  onDeleted: () => takeOffSide(context, detail, item),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The × on a side on the recipe page (D-220): off the list at once,
/// with Undo. The number of sides stays; with the list empty, "Only these
/// sides" goes, as in the sheet.
Future<void> takeOffSide(
  BuildContext context,
  RecipeDetail d,
  GoesWithItem item,
) async {
  final repo = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(recipeRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final before = d.toDraft().goesWith;
  final after = [
    for (final s in before)
      if (s != item.draft) s,
  ];
  Future<void> save(List<SideDraft> list) => repo.setSides(
    d.recipe.id,
    sideCount: d.recipe.sideCount,
    onlyListedSides: d.recipe.onlyListedSides && list.isNotEmpty,
    goesWith: list,
  );
  await save(after);
  final name = item.recipeId != null ? item.name : anyTagLabel(item.name);
  showSnackOn(
    messenger,
    'Took $name off the list',
    actionLabel: 'Undo',
    onAction: () => save(before),
  );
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

/// Whether a side named [name] shows for the "Goes with" sheet's search
/// [query]: any part of the name, upper or lower case; an empty search
/// shows everything (D-220).
bool sideMatches(String name, String query) {
  final q = query.trim().toLowerCase();
  return q.isEmpty || name.toLowerCase().contains(q);
}

class _SidesSheetState extends ConsumerState<_SidesSheet> {
  final _search = TextEditingController();
  final _searchKey = GlobalKey();

  /// Typing in the search: it goes to the top of the sheet, so the
  /// matches under it have the room above the keyboard (D-220).
  void _scrollSearchUp() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _searchKey.currentContext;
      if (box == null || !box.mounted) return;
      // A jump, not an animation: the text box's own scroll to its caret
      // after each letter cancelled a 150 ms one (L-230).
      Scrollable.ensureVisible(box);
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

  /// A side's name on its chip, a tag's with "Any"; null for a side the
  /// caller has no name for (one deleted, kept for Undo, D-115).
  String? _label(SideDraft s, Map<String, Tag> tagsById) {
    if (s.tagId case final id?) {
      final name = tagsById[id]?.name ?? edit.names[s];
      return name == null ? null : anyTagLabel(name);
    }
    final name = edit.names[s];
    return name == null || name.isEmpty ? null : name;
  }

  Widget _chips(Iterable<Widget> chips) =>
      Wrap(spacing: 8, runSpacing: 8, children: chips.toList());

  FilterChip _pick(SideDraft s, String label, String name) => FilterChip(
    label: Text(label),
    selected: edit.has(s),
    onSelected: (_) => setState(() => edit.toggle(s, name)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final choices = ref.watch(sideChoicesProvider).value ?? const SideChoices();
    final allTags = ref.watch(tagsProvider).value ?? const <Tag>[];
    final tagsById = {for (final t in allTags) t.id: t};
    final sideIds = {
      for (final r in choices.recipes) r.id,
      for (final r in choices.items) r.id,
    };
    final query = _search.text.trim();
    bool matches(String name) => sideMatches(name, query);
    // Listed recipes that aren't sides (found by name) come first.
    final recipes = [
      for (final s in edit.list)
        if (s.recipeId case final id? when !sideIds.contains(id))
          (id: id, title: edit.names[SideDraft.recipe(id)] ?? ''),
      for (final r in choices.recipes)
        if (r.id != selfId) r,
    ].where((r) => matches(r.title)).toList();
    final items = [
      for (final id in _madeHere) ...choices.items.where((r) => r.id == id),
      for (final r in choices.items)
        if (!_madeHere.contains(r.id)) r,
    ].where((r) => matches(r.title)).toList();
    final tagIds = {for (final t in choices.tags) t.id};
    final tags = [
      for (final t in allTags)
        if (edit.has(SideDraft.tag(t.id)) && !tagIds.contains(t.id)) t,
      ...choices.tags,
    ].where((t) => matches(t.name) || matches(anyTagLabel(t.name))).toList();
    final shown = {...sideIds, for (final s in edit.list) ?s.recipeId};
    final found = query.isEmpty
        ? const <RecipeCard>[]
        : [
            for (final c
                in ref.watch(recipeSearchProvider(query)).value ??
                    const <RecipeCard>[])
              if (c.id != selfId && !shown.contains(c.id)) c,
          ].take(5).toList();
    final searching = query.isNotEmpty;
    final picked = [
      for (final s in edit.list)
        if (_label(s, tagsById) case final label?) (s: s, label: label),
    ];
    final nothingFound =
        searching &&
        recipes.isEmpty &&
        items.isEmpty &&
        tags.isEmpty &&
        found.isEmpty;

    return SheetScaffold(
      title: 'Suggested sides',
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
          // What's on the list, each with an × to take it off (D-220):
          // the ticks below are far apart and scrolled out of sight.
          const SectionHeading(
            'Picked',
            info: 'The sides on this recipe\'s list. Tap × to take one off.',
          ),
          const SizedBox(height: 8),
          if (picked.isEmpty)
            const MutedText('Nothing yet. Tick sides below.')
          else
            _chips([
              for (final (:s, :label) in picked)
                InputChip(
                  avatar: Icon(
                    s.tagId != null
                        ? Icons.sell_outlined
                        : Icons.restaurant_outlined,
                  ),
                  label: Text(label),
                  deleteButtonTooltipMessage: 'Take off the list',
                  onDeleted: () => setState(() => edit.list.remove(s)),
                ),
            ]),
          const Divider(height: 32),
          // One search for every kind of side (D-220), at the top so the
          // keyboard never hides it.
          TextField(
            key: _searchKey,
            controller: _search,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Search sides',
              hintText: 'Recipes, simple foods, kinds',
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
          if (!searching || recipes.isNotEmpty) ...[
            const SectionHeading(
              'Side recipes',
              info: 'Recipes tagged Side. Tick the ones that go with this one.',
            ),
            const SizedBox(height: 8),
            if (recipes.isEmpty)
              const MutedText(
                'No recipes tagged Side yet. Search for any recipe above.',
              )
            else
              _chips([
                for (final r in recipes)
                  _pick(SideDraft.recipe(r.id), r.title, r.title),
              ]),
          ],
          if (!searching || items.isNotEmpty) ...[
            // Chips, a banana: own ingredients as single items (D-108).
            const SectionHeading(
              'Simple foods',
              info:
                  'Foods that need no recipe, like chips or a banana. They '
                  'are kept in More → Foods.',
            ),
            const SizedBox(height: 8),
            // "New" first: with the starter list there are some 50 items.
            _chips([
              ActionChip(
                avatar: const Icon(Icons.add),
                label: const Text('New simple food'),
                onPressed: _newItem,
              ),
              for (final r in items)
                _pick(SideDraft.recipe(r.id), r.title, r.title),
            ]),
          ],
          if (!searching || tags.isNotEmpty) ...[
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
              _chips([
                for (final t in tags)
                  _pick(SideDraft.tag(t.id), anyTagLabel(t.name), t.name),
              ]),
          ],
          if (found.isNotEmpty) ...[
            const SectionHeading(
              'Other recipes',
              info: 'Recipes not tagged Side. Tap one to add it.',
            ),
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
          const Divider(height: 32),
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
