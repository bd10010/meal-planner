import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The tabs of More → Foods (D-375): the owner's own foods with the
/// app's, and food bought ready to eat.
enum FoodsTab { mine, bought }

/// The one shown, kept while the app runs; the app starts on My foods.
final foodsTabProvider = NotifierProvider<FoodsTabChoice, FoodsTab>(
  FoodsTabChoice.new,
);

class FoodsTabChoice extends Notifier<FoodsTab> {
  @override
  FoodsTab build() => FoodsTab.mine;

  void set(FoodsTab tab) => state = tab;
}

/// My foods | Restaurant & store, 40 dp, text only, as Shopping's List |
/// Pantry: the `bottom` of both screens' app bars. By a tap only: a swipe
/// deletes a food.
class FoodsTabBar extends ConsumerStatefulWidget
    implements PreferredSizeWidget {
  const FoodsTabBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(40);

  @override
  ConsumerState<FoodsTabBar> createState() => _FoodsTabBarState();
}

class _FoodsTabBarState extends ConsumerState<FoodsTabBar>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: FoodsTab.values.length,
      vsync: this,
      initialIndex: ref.read(foodsTabProvider).index,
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
        Tab(height: 40, text: 'My foods'),
        Tab(height: 40, text: 'Restaurant & store'),
      ],
      onTap: (i) => ref.read(foodsTabProvider.notifier).set(FoodsTab.values[i]),
    ),
  );
}
