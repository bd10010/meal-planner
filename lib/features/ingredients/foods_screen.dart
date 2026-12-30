import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bought_foods_screen.dart';
import 'foods_tab_bar.dart';
import 'own_foods_screen.dart';

/// More → Foods (D-375): My foods | Restaurant & store under the title.
/// Each is a screen of its own, with its own search, + and ⋮.
class FoodsScreen extends ConsumerWidget {
  const FoodsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(foodsTabProvider);
    // A quick fade, as between Shopping's tabs.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: KeyedSubtree(
        key: ValueKey(tab),
        child: switch (tab) {
          FoodsTab.mine => const OwnFoodsScreen(),
          FoodsTab.bought => const BoughtFoodsScreen(),
        },
      ),
    );
  }
}
