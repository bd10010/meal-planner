/// Which pantry something uses (5c-3, D-279, D-290): your own, a shared
/// one, or none. Pure Dart.
library;

import 'pantry.dart';

/// My pantry, a shared pantry, or none. [value] is how it's stored in the
/// phone's settings (D-020): never change `mine` or `none`.
class PantryChoice {
  const PantryChoice._(this.value);

  /// The shared pantry [id].
  const PantryChoice.shared(String id) : value = id;

  static const mine = PantryChoice._('mine');

  /// No pantry: a list checks nothing, and a meal takes nothing.
  static const none = PantryChoice._('none');

  /// The choice stored as [value]; null when nothing is.
  static PantryChoice? parse(String? value) =>
      value == null || value.isEmpty ? null : PantryChoice._(value);

  final String value;

  bool get isMine => value == mine.value;
  bool get isNone => value == none.value;

  /// The shared pantry's id; null for [mine] and [none].
  String? get sharedId => isMine || isNone ? null : value;

  /// Whether [item] is in it.
  bool has(PantryItem item) => !isNone && item.pantryId == sharedId;

  @override
  bool operator ==(Object other) =>
      other is PantryChoice && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'PantryChoice($value)';
}

/// The pantries this phone picked: for your own meals, and for each
/// shared plan by its id (D-290: each person picks their own).
class PantryChoices {
  const PantryChoices({
    PantryChoice? own,
    Map<String, PantryChoice> plans = const {},
    this.live = const {},
  }) : _own = own,
       _plans = plans;

  final PantryChoice? _own;
  final Map<String, PantryChoice> _plans;

  /// The shared pantries you're in. A pick of one you've left counts as
  /// no pick.
  final Set<String> live;

  PantryChoice? _usable(PantryChoice? c) =>
      c?.sharedId == null || live.contains(c!.sharedId) ? c : null;

  /// The pantry your own meals use: My pantry until another is picked.
  PantryChoice get own => _usable(_own) ?? PantryChoice.mine;

  /// The pantry of the shared plan [sharedPlanId] (null: your own meals).
  /// One with no pick uses the same as your own meals.
  PantryChoice forPlan(String? sharedPlanId) =>
      _usable(_plans[sharedPlanId]) ?? own;

  /// Whether the shared plan has a pick of its own.
  bool picked(String sharedPlanId) => _usable(_plans[sharedPlanId]) != null;
}
