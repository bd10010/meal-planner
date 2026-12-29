import 'package:flutter/material.dart';

import '../../domain/format/durations.dart';
import '../common/sheets.dart';

/// The filter controls that Mine and people's pages share (D-306).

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
