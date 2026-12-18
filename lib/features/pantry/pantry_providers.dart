import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';

/// What's at home now (2a, D-065).
final pantryItemsProvider = StreamProvider<List<PantryItem>>(
  (ref) => ref.watch(pantryRepositoryProvider).watchItems(),
);

/// The day "Count meals as made" was turned on; null while it's off.
final autoMadeSinceProvider = StreamProvider<Day?>(
  (ref) => ref.watch(settingsRepositoryProvider).watchAutoMadeSince(),
);
