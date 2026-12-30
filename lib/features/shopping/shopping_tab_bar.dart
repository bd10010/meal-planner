import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'shopping_providers.dart';

/// List | Pantry | Leftovers, 40 dp, text only, as the Plan tab's Mine | Shared: the
/// `bottom` of the three screens' app bars. By a tap only: a swipe is the
/// pantry's "used up" and "thrown out".
class ShoppingTabBar extends ConsumerStatefulWidget
    implements PreferredSizeWidget {
  const ShoppingTabBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(40);

  @override
  ConsumerState<ShoppingTabBar> createState() => _ShoppingTabBarState();
}

class _ShoppingTabBarState extends ConsumerState<ShoppingTabBar>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: ShoppingTab.values.length,
      vsync: this,
      initialIndex: ref.read(shoppingTabProvider).index,
      animationDuration: const Duration(milliseconds: 150),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: TabBar(
      controller: _tabs,
      tabs: const [
        Tab(height: 40, text: 'List'),
        Tab(height: 40, text: 'Pantry'),
        Tab(height: 40, text: 'Leftovers'),
      ],
      onTap: (i) =>
          ref.read(shoppingTabProvider.notifier).set(ShoppingTab.values[i]),
    ),
  );
}
