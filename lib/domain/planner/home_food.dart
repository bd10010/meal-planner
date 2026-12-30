/// Planning around the food that's already at home (D-420): what each
/// recipe would use of the pantry, how much that counts for it, and the
/// cooked leftovers to eat first. Pure Dart.
library;

import 'dart:math';

import '../nutrition/food_match.dart';
import '../pantry/pantry.dart';
import '../pantry/pantry_use.dart';
import '../recipes/recipe_draft.dart';
import '../shopping/shopping_key.dart';
import '../shopping/shopping_list.dart';
import 'day.dart';
import 'plan_enums.dart';

/// A recipe's ingredient lines as written, for [servings].
typedef HomeRecipe = ({int servings, List<IngredientDraft> lines});

/// A cooked dish on the leftovers list (D-350) that a plan may put on
/// meals.
class HomeLeftover {
  const HomeLeftover({
    required this.mealId,
    required this.recipeId,
    required this.servings,
    required this.cookedOn,
    required this.cookedFor,
    this.until,
    this.frozen = false,
  });

  /// The cooked meal it's from, which a meal eating it points at.
  final String mealId;
  final String recipeId;

  /// Servings no other meal is planned to eat.
  final double servings;

  /// The meal it was a dish of: what was cooked together is eaten together.
  final Day cookedOn;
  final MealSlot cookedFor;

  /// The last day it's good on; null: it keeps.
  final Day? until;
  final bool frozen;

  bool goodOn(Day day) => until == null || !until!.isBefore(day);

  /// What goes off first comes first, what keeps last; then the oldest.
  static int byDate(HomeLeftover a, HomeLeftover b) {
    final ua = a.until, ub = b.until;
    if (ua != ub) {
      if (ua == null) return 1;
      if (ub == null) return -1;
      return ua.compareTo(ub);
    }
    final c = a.cookedOn.compareTo(b.cookedOn);
    return c != 0 ? c : a.mealId.compareTo(b.mealId);
  }

  HomeLeftover less(double eaten) => HomeLeftover(
    mealId: mealId,
    recipeId: recipeId,
    servings: servings - eaten,
    cookedOn: cookedOn,
    cookedFor: cookedFor,
    until: until,
    frozen: frozen,
  );

  @override
  String toString() =>
      'HomeLeftover($recipeId ×$servings, until ${until ?? '-'})';
}

/// One ingredient line and the items at home that are the same food, in
/// the order they're used up. The share is how much of the whole item the
/// recipe as written uses; null when that can't be told ("some rice").
typedef _Need = List<(PantryItem, double?)>;

/// The food at home as a plan sees it: worked out once for a library, then
/// asked by a [HomePool] as the plan takes shape.
class HomeFood {
  HomeFood._(this.items, this._needs, this._servings, this.leftovers);

  /// [items]: what's in the pantry the meals use, already without what
  /// other planned meals take ([withoutUses]). [recipes]: the library's
  /// lines by recipe id. [isStaple]: shopping keys the owner always has
  /// (salt, oil), which say nothing for or against a recipe.
  factory HomeFood.of({
    required Iterable<PantryItem> items,
    required Map<String, HomeRecipe> recipes,
    bool Function(String key)? isStaple,
    List<HomeLeftover> leftovers = const [],
  }) {
    final staple = isStaple ?? defaultStaples.contains;
    final there = useOrder(items.where((i) => i.left >= usedUpBelow));
    final itemFood = {
      for (final i in there) i.id: matchFood(i.name, unitKey: i.unit)?.id,
    };
    // The same few names come up in many recipes: each is looked up once.
    final found = <(String, String?), List<PantryItem>>{};
    List<PantryItem> itemsFor(ShoppingSource s) =>
        found.putIfAbsent((s.name, s.unit), () {
          final keys = shoppingKeys(s.name).toSet();
          final food = matchFood(s.name, unitKey: s.unit)?.id;
          return [
            for (final i in there)
              if (keys.contains(i.key) ||
                  (food != null && itemFood[i.id] == food))
                i,
          ];
        });

    final needs = <String, List<_Need>>{};
    final servings = <String, int>{};
    for (final MapEntry(key: id, value: recipe) in recipes.entries) {
      servings[id] = max(1, recipe.servings);
      final lines = [
        for (final l in recipe.lines)
          if (_source(l) case final s
              when !s.optional &&
                  shoppingKeys(s.name).isNotEmpty &&
                  !shoppingKeys(s.name).every(staple))
            [for (final i in itemsFor(s)) (i, _shareOf(i, s))],
      ];
      // Most recipes use nothing that's there: they needn't be looked at.
      if (lines.any((n) => n.isNotEmpty)) needs[id] = lines;
    }
    return HomeFood._(there, needs, servings, leftovers);
  }

  static final none = HomeFood._(const [], const {}, const {}, const []);

  /// In the order they're used up ([useOrder]).
  final List<PantryItem> items;
  final Map<String, List<_Need>> _needs;
  final Map<String, int> _servings;

  /// What's left over from meals already cooked.
  final List<HomeLeftover> leftovers;

  bool get isEmpty => items.isEmpty && leftovers.isEmpty;

  /// What's left once [cooked] (recipe, servings, day) took their food and
  /// [eaten] (the cooked meal it's from, servings) was eaten: for planning
  /// the rest of a plan.
  HomeFood without({
    Iterable<(String, int, Day)> cooked = const [],
    Iterable<(String, double)> eaten = const [],
  }) {
    final pool = HomePool(this);
    for (final (id, servings, day) in cooked) {
      pool.take(id, servings, day);
    }
    final gone = <String, double>{};
    for (final (mealId, servings) in eaten) {
      gone[mealId] = (gone[mealId] ?? 0) + servings;
    }
    return HomeFood._(
      [for (final i in items) i.copyWith(left: pool._left[i.id])],
      _needs,
      _servings,
      [for (final l in leftovers) l.less(gone[l.mealId] ?? 0)],
    );
  }

  /// The line as the shopping list reads it ("2 cloves garlic"). The meal
  /// it's for doesn't matter here.
  static ShoppingSource _source(IngredientDraft l) => unitFromName(
    ShoppingSource(
      mealId: '',
      day: Day(2000, 1, 1),
      slot: MealSlot.dinner,
      recipeTitle: '',
      name: l.name,
      quantity: l.quantity,
      quantityMax: l.quantityMax,
      unit: l.unit,
      optional: l.optional,
    ),
  );

  /// How much of the whole [item] the line [s] uses; null when either has
  /// no amount or they can't be compared.
  static double? _shareOf(PantryItem item, ShoppingSource s) {
    final q = item.quantity, need = s.scaled;
    if (q == null || need == null || need <= 0) return null;
    final common = inCommon(
      Portion(q, item.unit, item.name),
      Portion(need, s.unit, s.name),
    );
    if (common == null) return null;
    final (whole, needed) = common;
    return whole <= 0 || needed <= 0 ? null : needed / whole;
  }
}

/// [items] without what the planned meals' [lines] will take of them, so a
/// new plan doesn't count on the same food twice. Made meals took theirs
/// already.
List<PantryItem> withoutUses(
  List<PantryItem> items,
  Iterable<ShoppingSource> lines,
) {
  var left = items;
  for (final s in lines) {
    if (s.made) continue;
    final takes = {
      for (final t in takesFor(
        [s],
        [
          for (final i in left)
            if (i.goodOn(s.day)) i,
        ],
      ))
        t.itemId: t,
    };
    if (takes.isEmpty) continue;
    left = [
      for (final i in left)
        if (takes[i.id] case final t?)
          i.copyWith(left: t.finished ? 0 : max(0, i.left - t.taken))
        else
          i,
    ];
  }
  return left;
}

/// What cooking a dish takes from home.
class HomeUse {
  const HomeUse(
    this.items, {
    this.enough = const [],
    required this.have,
    required this.urgency,
  });

  static const nothing = HomeUse([], have: 0, urgency: 0);

  /// The items it uses, in the order of the recipe's lines, each once.
  final List<PantryItem> items;

  /// Those of [items] whose line needs nothing bought.
  final List<PantryItem> enough;

  /// The share of its ingredients that's at home, 0 to 1. Staples don't
  /// count.
  final double have;

  /// How much it saves from going off: for each item with a date, by the
  /// share of what's left that it uses, more the closer the date.
  final double urgency;
}

/// What a proposed plan does with the food at home
/// (`PlanEditor.homeUse`).
class HomeFoodUse {
  const HomeFoodUse({
    this.uses = const {},
    this.enough = const {},
    this.unused = const [],
    this.uneaten = const [],
  });

  /// The items each cooked dish uses; a dish that uses none isn't here.
  final Map<(Day, MealSlot, int), List<PantryItem>> uses;

  /// Those with enough for the dish: nothing to buy ([HomeUse.enough]).
  final Map<(Day, MealSlot, int), List<PantryItem>> enough;

  /// The items that go off by the plan's last day with no dish using them.
  final List<PantryItem> unused;

  /// The leftovers that do, with the servings no meal eats.
  final List<HomeLeftover> uneaten;
}

/// An item with no amount, or one that can't be compared with what the
/// recipe needs, counts as this much of it used.
const _someUsed = 0.25;

/// What one dish takes of an item: what there was before it, and what's
/// left after.
class _Touched {
  _Touched(this.item, this.before) : left = before;

  final PantryItem item;
  final double before;
  double left;

  /// How much of it went can't be told.
  bool some = false;

  /// The share of what there was that this dish uses.
  double get used => max(some ? _someUsed : 0, (before - left) / before);
}

/// The food at home while a plan takes shape: every dish planned takes its
/// ingredients, so two dinners don't both count on the same chicken.
class HomePool {
  HomePool(this.home) : _left = {for (final i in home.items) i.id: i.left};

  final HomeFood home;
  final Map<String, double> _left;

  /// What cooking [servings] of the recipe on [day] would use of what's
  /// left. An item counts only while it's good.
  HomeUse use(String recipeId, int servings, Day day) =>
      _use(recipeId, servings, day, take: false);

  /// The same, and takes it.
  HomeUse take(String recipeId, int servings, Day day) =>
      _use(recipeId, servings, day, take: true);

  HomeUse _use(String recipeId, int servings, Day day, {required bool take}) {
    final needs = home._needs[recipeId];
    if (needs == null) return HomeUse.nothing;
    final factor = servings / home._servings[recipeId]!;
    final touched = <String, _Touched>{};
    final enough = <String>{};
    var have = 0.0;
    for (final need in needs) {
      var met = 0.0;
      final from = <String>[];
      for (final (item, whole) in need) {
        if (met >= 1 - 1e-9) break;
        if (!item.goodOn(day)) continue;
        final now = touched[item.id]?.left ?? _left[item.id]!;
        if (now < usedUpBelow) continue;
        final t = touched.putIfAbsent(item.id, () => _Touched(item, now));
        from.add(item.id);
        if (whole == null) {
          // As on the shopping list: "you probably have it".
          t.some = true;
          met = 1;
        } else {
          final share = whole * factor;
          final taken = min(now, share * (1 - met));
          t.left = now - taken;
          met += taken / share;
        }
      }
      have += min(1, met);
      if (met >= 1 - 1e-9) enough.addAll(from);
    }
    if (touched.isEmpty) return HomeUse.nothing;
    if (take) {
      for (final MapEntry(key: id, value: t) in touched.entries) {
        _left[id] = t.left;
      }
    }
    var urgency = 0.0;
    for (final t in touched.values) {
      if (t.item.daysLeft(day) case final days?) {
        // Using half of it is as good as all: a dinner for one rarely
        // finishes a pack. Off today: 1; in 3 days: ½; in a week: 0.3.
        urgency += min(1, 2 * t.used) * 3 / (3 + days);
      }
    }
    return HomeUse(
      [for (final t in touched.values) t.item],
      enough: [
        for (final t in touched.values)
          if (enough.contains(t.item.id)) t.item,
      ],
      have: have / needs.length,
      urgency: urgency,
    );
  }

  /// The items good on [first] that go off by [last] and that no dish took
  /// anything of.
  List<PantryItem> unused(Day first, Day last) => [
    for (final i in home.items)
      if (i.expiresOn case final until?
          when !until.isBefore(first) &&
              !until.isAfter(last) &&
              _left[i.id] == i.left)
        i,
  ];
}

/// How much likelier a dish is for what it uses from home, against one
/// that uses nothing (1). With [UseHome.prefer] a dish that's all at home
/// is 5 times as likely and one that saves what goes off today 13 times:
/// with some 40 recipes that fit, food about to go off is then usually used
/// in time, and the rest of the plan still varies. With [UseHome.most],
/// those are 125 and over 2,000 times: the best use of what's there wins
/// unless several are about as good.
double homeWeight(HomeUse use, UseHome strength) {
  if (strength == UseHome.off) return 1;
  final w = (1 + 4 * use.have) * (1 + 12 * min(1.5, use.urgency));
  return strength == UseHome.most ? pow(w, 3).toDouble() : w;
}
