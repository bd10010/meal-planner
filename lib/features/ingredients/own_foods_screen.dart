import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/seed/starter_items.dart';
import '../../domain/nutrition/own_food.dart';
import '../common/snack.dart';
import 'own_food_sheet.dart';

/// More → My ingredients (D-104): the owner's own ingredients with their
/// label's numbers; tap to change, swipe to delete (with Undo), + to add.
class OwnFoodsScreen extends ConsumerWidget {
  const OwnFoodsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Restaurant and store food has its own page (D-180).
    final foods = ref
        .watch(ownFoodsProvider)
        .value
        ?.where((f) => f.bought == null)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('My foods'),
        actions: const [_OwnFoodsMenu()],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add an ingredient',
        onPressed: () => showOwnFoodSheet(context),
        child: const Icon(Icons.add),
      ),
      body: foods == null
          ? const Center(child: CircularProgressIndicator())
          : foods.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Foods you add with their nutrition show here. '
                  'Add one with +, or from a recipe’s “Add ingredient”. '
                  'The ⋮ menu adds common single items: fruit, nuts, '
                  'canned goods, chips and breads.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          : ListView(
              // Clear of the + button and the phone's buttons.
              padding: EdgeInsets.only(
                bottom: 88 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [for (final f in foods) _OwnFoodTile(food: f)],
            ),
    );
  }
}

class _OwnFoodTile extends ConsumerWidget {
  const _OwnFoodTile({required this.food});

  final OwnFood food;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Dismissible(
      key: ValueKey(food.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) async {
        final repo = ref.read(ownFoodRepositoryProvider);
        final messenger = ScaffoldMessenger.of(context);
        await repo.delete(food.id);
        showSnackOn(
          messenger,
          'Deleted ${food.name}',
          actionLabel: 'Undo',
          onAction: () => repo.restore(food.id),
        );
      },
      child: ListTile(
        title: Text(food.name),
        subtitle: Text(
          [ownFoodSummary(food), ?ownFoodMealsText(food)].join('\n'),
        ),
        onTap: () => showOwnFoodSheet(context, food: food),
      ),
    );
  }
}

enum _MenuAction { addStarters, removeStarters }

String _items(int n) => n == 1 ? 'item' : 'items';

/// The app bar's ⋮ menu: add or remove the common single items (D-130).
class _OwnFoodsMenu extends ConsumerWidget {
  const _OwnFoodsMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<_MenuAction>(
      onSelected: (action) async {
        final repo = ref.read(ownFoodRepositoryProvider);
        final messenger = ScaffoldMessenger.of(context);
        switch (action) {
          case _MenuAction.addStarters:
            final added = await addStarterItems(repo);
            showSnackOn(
              messenger,
              added == 0
                  ? 'The common single items are all here already'
                  : 'Added $added common single ${_items(added)}',
            );
          case _MenuAction.removeStarters:
            final ids = await removeStarterItems(repo);
            showSnackOn(
              messenger,
              ids.isEmpty
                  ? 'There are no common single items to remove'
                  : 'Removed ${ids.length} common single ${_items(ids.length)}',
              actionLabel: ids.isEmpty ? null : 'Undo',
              onAction: () => repo.restoreAll(ids),
            );
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _MenuAction.addStarters,
          child: Text('Add common single items'),
        ),
        PopupMenuItem(
          value: _MenuAction.removeStarters,
          child: Text('Remove common single items'),
        ),
      ],
    );
  }
}
