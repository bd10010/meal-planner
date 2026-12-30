import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;

import '../../domain/format/durations.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/sharing/browse_filter.dart';
import '../../domain/sharing/explore.dart';
import '../../domain/sharing/social.dart';
import '../common/money.dart';
import '../common/sheets.dart';

/// The filter controls that My recipes, Explore and people's pages share (D-306,
/// D-311).

/// My recipes' chips for other people's recipes: Liked in place of your
/// favorites, and only the tags [recipes] have. Explore has sorting and
/// cost too.
class BrowseFilterChips extends StatelessWidget {
  const BrowseFilterChips({
    super.key,
    required this.filter,
    required this.recipes,
    required this.onChanged,
    this.showLiked = true,
    this.showCost = false,
    this.leading,
  });

  final BrowseFilter filter;

  /// What's being filtered, for the tags to pick from.
  final Iterable<OtherRecipe> recipes;
  final ValueChanged<BrowseFilter> onChanged;
  final bool showLiked;
  final bool showCost;

  /// Explore's sorting, before the filters.
  final Widget? leading;

  static const _tagKinds = [TagKind.cuisine, TagKind.method, TagKind.mealType];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      children: [
        if (leading case final first?) ...[first, const SizedBox(width: 8)],
        if (showLiked) ...[
          FilterChip(
            avatar: Icon(
              filter.likedOnly ? Icons.favorite : Icons.favorite_border,
            ),
            showCheckmark: false,
            label: const Text('Liked'),
            selected: filter.likedOnly,
            onSelected: (on) => onChanged(filter.copyWith(likedOnly: on)),
          ),
          const SizedBox(width: 8),
        ],
        FilterMenuChip(
          label: switch (filter.maxMinutes) {
            null => 'Time',
            final m => 'Less than ${formatMinutes(m)}',
          },
          selected: filter.maxMinutes != null,
          onTap: () => showAppSheet<void>(
            context,
            builder: (ctx) => ReadyInSheet(
              current: filter.maxMinutes,
              onPick: (m) => onChanged(filter.copyWith(maxMinutes: () => m)),
            ),
          ),
        ),
        if (showCost) ...[
          const SizedBox(width: 8),
          FilterMenuChip(
            label: switch (filter.maxCents) {
              null => 'Cost',
              final c => 'Up to ${_dollars(c)}',
            },
            selected: filter.maxCents != null,
            onTap: () => showAppSheet<void>(
              context,
              builder: (ctx) => _CostSheet(
                current: filter.maxCents,
                onPick: (c) => onChanged(filter.copyWith(maxCents: () => c)),
              ),
            ),
          ),
        ],
        for (final kind in _tagKinds)
          if (tagChoices(recipes, kind) case final choices
              when choices.isNotEmpty) ...[
            const SizedBox(width: 8),
            FilterMenuChip(
              label: switch (filter.tags[kind]?.length ?? 0) {
                0 => kind.label,
                final n => '${kind.label} · $n',
              },
              selected: filter.tags[kind]?.isNotEmpty ?? false,
              onTap: () => _pickTags(context, kind, choices),
            ),
          ],
      ],
    ),
  );

  Future<void> _pickTags(
    BuildContext context,
    TagKind kind,
    List<({String key, String name})> choices,
  ) {
    // The sheet stays open for several, so it keeps its own copy: this
    // widget may be a new one after each pick.
    var picked = filter;
    return showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SheetScaffold(
          title: kind.label,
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
              for (final c in choices)
                FilterChip(
                  label: Text(c.name),
                  selected: picked.hasTag(kind, c.key),
                  onSelected: (_) {
                    setSheet(() => picked = picked.toggleTag(kind, c.key));
                    onChanged(picked);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "$3", "$2.50".
String _dollars(int cents) =>
    cents % 100 == 0 ? wholeDollars(cents.toDouble()) : formatCents(cents);

/// Cost per serving: at most this much, as it's shown on the tile.
class _CostSheet extends StatelessWidget {
  const _CostSheet({required this.current, required this.onPick});

  final int? current;
  final ValueChanged<int?> onPick;

  static const _presets = [100, 200, 300, 500];

  void _pick(BuildContext context, int? cents) {
    onPick(cents);
    Navigator.pop(context);
  }

  Future<void> _askCustom(BuildContext context, int? custom) async {
    final text = await askText(
      context,
      title: 'Cost per serving, up to',
      hint: 'Dollars',
      initial: custom == null ? '' : (custom / 100).toStringAsFixed(2),
      action: 'Set',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    final typed = text?.replaceAll(RegExp(r'[^0-9.,]'), '');
    final dollars = double.tryParse((typed ?? '').replaceAll(',', '.'));
    if (dollars == null || dollars <= 0 || !context.mounted) return;
    _pick(context, (dollars * 100).round());
  }

  @override
  Widget build(BuildContext context) {
    final custom = _presets.contains(current) ? null : current;
    ChoiceChip limit(int c) => ChoiceChip(
      label: Text('Up to ${_dollars(c)}'),
      selected: current == c,
      onSelected: (_) => _pick(context, c),
    );
    return SheetScaffold(
      title: 'Cost per serving',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Any cost'),
            selected: current == null,
            onSelected: (_) => _pick(context, null),
          ),
          for (final c in _presets) limit(c),
          if (custom != null) limit(custom),
          ActionChip(
            avatar: const Icon(Icons.edit),
            label: const Text('Custom…'),
            onPressed: () => _askCustom(context, custom),
          ),
        ],
      ),
    );
  }
}

/// How Explore is sorted, as a chip that opens the choices.
class SortChip extends StatelessWidget {
  const SortChip({super.key, required this.sort, required this.onPick});

  final ExploreSort sort;
  final ValueChanged<ExploreSort> onPick;

  @override
  Widget build(BuildContext context) => FilterMenuChip(
    label: sort == ExploreSort.forYou ? 'Sort' : sort.label,
    selected: sort != ExploreSort.forYou,
    onTap: () => showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (ctx) => SheetScaffold(
        title: 'Sort by',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in ExploreSort.values)
              ChoiceChip(
                label: Text(s.label),
                selected: s == sort,
                onSelected: (_) {
                  onPick(s);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    ),
  );
}

/// For a pinned header with a text box: a tap in the box asks to scroll it
/// into view, and the list would jump to where the header started (L-313).
/// Pinned, it's in view already.
class AlwaysOnScreen extends SingleChildRenderObjectWidget {
  const AlwaysOnScreen({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAlwaysOnScreen();
}

class _RenderAlwaysOnScreen extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {}
}

/// "Ready in": a few common limits, any number of minutes ("Custom…"), or
/// any time. A limit includes recipes that take exactly that long (D-024).
class ReadyInSheet extends StatelessWidget {
  const ReadyInSheet({super.key, required this.current, required this.onPick});

  final int? current;
  final ValueChanged<int?> onPick;

  static const _presets = [15, 30, 45, 60, 90];

  void _pick(BuildContext context, int? minutes) {
    onPick(minutes);
    Navigator.pop(context);
  }

  Future<void> _askCustom(BuildContext context, int? custom) async {
    final text = await askText(
      context,
      title: 'Ready in less than',
      hint: 'Minutes',
      initial: custom?.toString() ?? '',
      action: 'Set',
      keyboardType: TextInputType.number,
      suffix: 'min',
    );
    final minutes = int.tryParse(text ?? '');
    if (minutes == null || minutes <= 0 || !context.mounted) return;
    _pick(context, minutes);
  }

  @override
  Widget build(BuildContext context) {
    final custom = _presets.contains(current) ? null : current;
    ChoiceChip limit(int m) => ChoiceChip(
      label: Text('Less than ${formatMinutes(m)}'),
      selected: current == m,
      onSelected: (_) => _pick(context, m),
    );
    return SheetScaffold(
      title: 'Ready in',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Any time'),
            selected: current == null,
            onSelected: (_) => _pick(context, null),
          ),
          for (final m in _presets) limit(m),
          if (custom != null) limit(custom),
          ActionChip(
            avatar: const Icon(Icons.edit),
            label: const Text('Custom…'),
            onPressed: () => _askCustom(context, custom),
          ),
        ],
      ),
    );
  }
}

/// A filter chip that opens a sheet ("Cuisine ▾").
class FilterMenuChip extends StatelessWidget {
  const FilterMenuChip({
    super.key,

    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label), const Icon(Icons.arrow_drop_down, size: 18)],
      ),
      showCheckmark: false,
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

/// "3 recipes · Clear filters", shown while any filter is on. It sits under
/// the chips rather than among them, so the chips never move under a finger.
class ResultsLine extends StatelessWidget {
  const ResultsLine({super.key, required this.count, required this.onClear});

  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              count == 1 ? '1 recipe' : '$count recipes',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onClear, child: const Text('Clear filters')),
        ],
      ),
    );
  }
}

/// Nothing left with these filters.
class NoMatches extends StatelessWidget {
  const NoMatches({super.key, required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('No recipes match', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onClear,
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }
}
