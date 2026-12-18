import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../common/sheets.dart';
import '../shopping/shopping_providers.dart';
import 'pantry_format.dart';
import 'pantry_providers.dart';

/// The Pantry tab's "+", in `HomeShell`'s Scaffold (L-018): the sheet to
/// add what's at home (D-065).
class PantryFab extends StatelessWidget {
  const PantryFab({super.key});

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    tooltip: 'Add to the pantry',
    onPressed: () => showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (_) => const PantryAddSheet(),
    ),
    child: const Icon(Icons.add),
  );
}

/// What the shopping list offers as chips in the "+" sheet: the planned
/// items still to buy on the list the Shopping tab shows (what was just
/// shopped from), ticked ones first. Null while loading.
final pantryChipsProvider = Provider.autoDispose<List<ShoppingRow>?>((ref) {
  final choices = ref.watch(tripChoicesProvider);
  if (choices == null) return null;
  if (choices.isEmpty) return const [];
  final trip = ref.watch(shownTripProvider);
  if (trip == null) return null;
  final rows = ref.watch(shoppingRowsProvider(trip));
  if (rows == null) return null;
  final planned = [
    for (final r in rows.toBuy)
      if (r.planned) r,
  ];
  return [
    for (final r in planned)
      if (r.ticked) r,
    for (final r in planned)
      if (!r.ticked) r,
  ];
});

/// Adds to the pantry: one typed line at a time (Enter adds it and clears
/// the box, so several go in quickly), or a shopping list item in one tap.
/// Lists what was just added, each with ✕.
class PantryAddSheet extends ConsumerStatefulWidget {
  const PantryAddSheet({super.key});

  @override
  ConsumerState<PantryAddSheet> createState() => _PantryAddSheetState();
}

class _PantryAddSheetState extends ConsumerState<PantryAddSheet> {
  // The sheet's own, so they live as long as it does (L-023).
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// What this sheet added, in order.
  final _added = <String>[];

  /// The shopping keys of chips tapped, so a chip goes at once.
  final _chipKeys = <String>{};

  /// Whether the keyboard has been brought up, or not, once the chips
  /// were known: straight to typing unless there are chips to tap.
  var _focusChosen = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _addTyped(String text) async {
    final id = await ref.read(pantryRepositoryProvider).add(text);
    if (!mounted) return;
    // The keyboard stays up: `onEditingComplete` keeps the focus.
    _text.clear();
    if (id != null) setState(() => _added.add(id));
  }

  Future<void> _addRow(ShoppingRow row) async {
    final line = row.line!;
    setState(() => _chipKeys.add(row.key));
    final amount = boughtAmount(line.amounts);
    final id = await ref
        .read(pantryRepositoryProvider)
        .addItem(
          line.name,
          quantity: amount?.quantity,
          unit: amount?.unitKey,
          // The list said to freeze it for its meals (D-048).
          place: row.freezeAll ? PantryPlace.freezer : null,
        );
    if (mounted) setState(() => _added.add(id));
  }

  Future<void> _remove(String id) async {
    await ref.read(pantryRepositoryProvider).delete(id);
    if (mounted) setState(() => _added.remove(id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final today = Day.of(ref.watch(clockProvider)());
    final items = {
      for (final i in ref.watch(pantryItemsProvider).value ?? <PantryItem>[])
        i.id: i,
    };
    final added = [for (final id in _added) ?items[id]];
    final offered = ref.watch(pantryChipsProvider);
    if (!_focusChosen && offered != null) {
      _focusChosen = true;
      if (offered.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focus.requestFocus();
        });
      }
    }
    final chips = [
      for (final r in offered ?? <ShoppingRow>[])
        if (!_chipKeys.contains(r.key)) r,
    ];
    final media = MediaQuery.of(context);

    return Padding(
      // Above the keyboard while typing.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add to the pantry',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      unfocus(); // L-010
                      Navigator.pop(context);
                    },
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _text,
                focusNode: _focus,
                textCapitalization: TextCapitalization.none,
                textInputAction: TextInputAction.done,
                // Keeps the keyboard up for the next one (L-022).
                onEditingComplete: () {},
                onSubmitted: _addTyped,
                decoration: const InputDecoration(
                  hintText: '2 lb chicken thighs',
                  helperText: 'One thing at a time: the ✓ key adds it',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                children: [
                  if (added.isNotEmpty) ...[
                    Text('Just added', style: theme.textTheme.titleSmall),
                    for (final i in added.reversed)
                      ListTile(
                        key: ValueKey(i.id),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          [
                            capitalized(i.name),
                            if (leftText(i) case final t when t.isNotEmpty) t,
                          ].join(' · '),
                        ),
                        subtitle: Text(
                          '${capitalized(i.place.inThe)} · '
                          '${keepsText(i, today)}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove ${capitalized(i.name)}',
                          icon: const Icon(Icons.close),
                          onPressed: () => _remove(i.id),
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
                  if (chips.isNotEmpty) ...[
                    Text(
                      'From the shopping list',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text('Tap what you bought', style: muted),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final r in chips)
                          ActionChip(
                            avatar: r.ticked
                                ? const Icon(Icons.check, size: 18)
                                : null,
                            label: Text(_chipLabel(r)),
                            onPressed: () => _addRow(r),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Ground beef · 1 lb", "Eggs · 8"; the name alone when the amount
  /// isn't what's bought ("⅔ tbsp" of ginger, [boughtAmount]).
  String _chipLabel(ShoppingRow r) => switch (boughtAmount(r.line!.amounts)) {
    final a? => '${r.name} · $a',
    null => r.name,
  };
}
