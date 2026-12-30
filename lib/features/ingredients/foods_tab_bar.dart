import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The tabs of More → Foods (D-375, named in D-405): what goes into a meal,
/// built in or added, and food bought ready to eat.
enum FoodsTab { mine, bought }

/// The one shown, kept while the app runs; the app starts on
/// Ingredients.
final foodsTabProvider = NotifierProvider<FoodsTabChoice, FoodsTab>(
  FoodsTabChoice.new,
);

class FoodsTabChoice extends Notifier<FoodsTab> {
  @override
  FoodsTab build() => FoodsTab.mine;

  void set(FoodsTab tab) => state = tab;
}

/// Either tab's ⋮: put in the foods the app has ready, or take them out
/// again, each with a line on what they are (D-405).
class ReadyFoodsMenu extends StatelessWidget {
  const ReadyFoodsMenu({
    super.key,
    required this.add,
    required this.examples,
    required this.onAdd,
    required this.remove,
    required this.onRemove,
  });

  final String add;
  final String examples;
  final VoidCallback onAdd;
  final String remove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<VoidCallback> item(
      VoidCallback run,
      IconData icon,
      String title,
      String subtitle,
    ) => PopupMenuItem(
      value: run,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
      ),
    );
    return PopupMenuButton<VoidCallback>(
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        item(onAdd, Icons.playlist_add, add, examples),
        item(
          onRemove,
          Icons.playlist_remove,
          remove,
          'Only the ones the app added',
        ),
      ],
    );
  }
}

/// Ingredients | Takeout & ready-made, 40 dp, text only, as Shopping's
/// List | Pantry: the `bottom` of both screens' app bars. By a tap only: a swipe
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
        Tab(height: 40, text: 'Ingredients'),
        Tab(
          height: 40,
          // The longest one: with a big text size it shrinks to fit.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Takeout & ready-made'),
          ),
        ),
      ],
      onTap: (i) => ref.read(foodsTabProvider.notifier).set(FoodsTab.values[i]),
    ),
  );
}
