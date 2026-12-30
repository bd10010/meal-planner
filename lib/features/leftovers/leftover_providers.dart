import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/leftovers/leftovers.dart';

/// The cooked dishes that are left over (3a, D-350).
final leftoversProvider = StreamProvider<List<LeftoverDish>>(
  (ref) => ref.watch(leftoverRepositoryProvider).watch(),
);

/// The servings left of a cooked meal; null when it leaves none of yours.
final leftOfMealProvider = StreamProvider.autoDispose.family<double?, String>(
  (ref, mealId) => ref.watch(leftoverRepositoryProvider).watchLeftOf(mealId),
);
