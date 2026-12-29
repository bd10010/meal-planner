import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../common/sheets.dart';
import '../receipts/receipt_providers.dart';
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
/// Lists what was just typed, each with ✕; a tapped chip stays where it is,
/// selected, and a second tap takes it back out.
class PantryAddSheet extends ConsumerStatefulWidget {
  const PantryAddSheet({super.key});

  @override
  ConsumerState<PantryAddSheet> createState() => _PantryAddSheetState();
}

class _PantryAddSheetState extends ConsumerState<PantryAddSheet> {
  // The sheet's own, so they live as long as it does (L-023).
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// What was typed in this sheet, in order.
  final _added = <String>[];

  /// The chips as the sheet first had them. They don't move while it's
  /// open: what's added leaves the list's "to buy", and chips that jump
  /// under a finger tapping one after another add the wrong thing.
  List<ShoppingRow>? _chips;

  /// The pantry items tapped chips added, by shopping key.
  final _fromChips = <String, String>{};

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _addTyped(String text) async {
    final id = await ref
        .read(pantryRepositoryProvider)
        .add(text, pantryId: ref.read(shownPantryProvider)?.id);
    if (!mounted) return;
    // The keyboard stays up: `onEditingComplete` keeps the focus.
    _text.clear();
    if (id != null) setState(() => _added.add(id));
  }

  /// A chip: adds its item, or takes back out the one it added.
  Future<void> _toggle(ShoppingRow row) async {
    final repo = ref.read(pantryRepositoryProvider);
    final had = _fromChips[row.key];
    if (had != null) {
      await repo.delete(had);
      _fromChips.remove(row.key);
    } else {
      final line = row.line!;
      final amount = boughtAmount(line.amounts);
      _fromChips[row.key] = await repo.addItem(
        line.name,
        quantity: amount?.quantity,
        unit: amount?.unitKey,
        // The list said to freeze it for its meals (D-048).
        place: row.freezeAll ? PantryPlace.freezer : null,
        pantryId: ref.read(shownPantryProvider)?.id,
      );
    }
    if (mounted) setState(() {});
  }

  /// Closes the sheet and opens the receipt scanner (2b, D-067).
  void _scan() {
    // Taken now: the sheet and its `ref` are gone once it closes.
    final scanner = ref.read(receiptScannerProvider);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    unfocus(); // L-010
    Navigator.pop(context);
    scanReceiptInteractive(scanner, router, messenger);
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
    if (_chips == null && offered != null) {
      _chips = offered;
      if (offered.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focus.requestFocus();
        });
      }
    }
    final chips = _chips ?? const <ShoppingRow>[];
    final ticked = chips.any((r) => r.ticked);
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
                      // The shared one shown on the tab (5c-3).
                      'Add to ${ref.watch(shownPantryProvider)?.name ?? 'the pantry'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Scan a receipt'),
                onPressed: _scan,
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
                    Text(
                      ticked
                          ? 'Tap what you bought: what you ticked comes first'
                          : 'Tap what you bought',
                      style: muted,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final r in chips)
                          if (_fromChips.containsKey(r.key) case final added)
                            FilterChip(
                              selected: added,
                              // The same width either way: a checkmark that
                              // comes and goes would move the chips after it.
                              showCheckmark: false,
                              avatar: Icon(
                                added ? Icons.check : Icons.add,
                                size: 18,
                              ),
                              label: Text(_chipLabel(r)),
                              onSelected: (_) => _toggle(r),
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
