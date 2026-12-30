import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../leftovers/leftovers_screen.dart';
import '../pantry/pantry_screen.dart';
import 'shopping_providers.dart';
import 'shopping_screen.dart';

/// The Shopping tab (D-321, D-350): List | Pantry | Leftovers under the
/// title, what to buy next to what's at home. Each is a screen of its own.
class ShoppingTabScreen extends ConsumerWidget {
  const ShoppingTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(shoppingTabProvider);
    // A quick fade, as between the Plan tab's views.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: KeyedSubtree(
        key: ValueKey(tab),
        child: switch (tab) {
          ShoppingTab.list => const ShoppingScreen(),
          ShoppingTab.pantry => const PantryScreen(),
          ShoppingTab.leftovers => const LeftoversScreen(),
        },
      ),
    );
  }
}
