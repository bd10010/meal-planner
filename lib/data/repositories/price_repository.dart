import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;

import '../../domain/nutrition/food_match.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/nutrition/receipt_prices.dart';
import '../../domain/planner/day.dart';
import '../../domain/receipts/receipt_match.dart';
import '../db/database.dart';
import '../seed/starter_items.dart';
import '../sync/sync_backend.dart';
import 'own_food_repository.dart';

/// What food costs now (D-410): receipts set it by themselves, with
/// nothing to type. [watch] says what the prices are; [apply] makes every
/// estimate use them; [exchange] sends the owner's to the server (without
/// a name) and brings the middle of other people's.
class PriceRepository {
  PriceRepository(this._db, this._ownFoods, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final OwnFoodRepository _ownFoods;
  final DateTime Function() _now;

  /// `off` when the owner's prices aren't shared; absent: they are.
  static const sharingSetting = 'share_prices';

  /// What was last sent, and as whom.
  static const sentSetting = 'prices_sent';

  /// Other people's prices as last fetched: `{"at": …, "prices": {"almonds":
  /// [1210, 3]}}`.
  static const othersSetting = 'others_prices';

  /// The prices put on the owner's single items (cents by own food id), to
  /// tell them from ones the owner typed.
  static const itemsSetting = 'item_prices';

  /// Other people's prices are asked for once in this long, and dropped
  /// when they haven't come for so long that they're out of date.
  static const fetchEvery = Duration(hours: 20);
  static const othersKeep = Duration(days: 183);

  // ---------------------------------------------------------------------
  // What food costs

  /// The prices that aren't the built-in ones, now and whenever a receipt
  /// is saved, changed or taken back, or other people's come in.
  Stream<Map<String, PriceNow>> watch() => _db
      // Its own text: Drift gives two watched queries with the same text one
      // stream, with the first one's tables (L-410).
      .customSelect(
        "SELECT 'food prices'",
        readsFrom: {_db.receipts, _db.receiptLines, _db.appSettings},
      )
      .watch()
      .asyncMap((_) => prices())
      .distinct(mapEquals);

  Future<Map<String, PriceNow>> prices() async =>
      pricesNow(await _paid(), others: await _others(), today: Day.of(_now()));

  /// Every food line of every receipt kept.
  Future<List<PaidLine>> _paid() async {
    final l = _db.receiptLines, r = _db.receipts;
    final q = _db.select(l).join([innerJoin(r, r.id.equalsExp(l.receiptId))])
      ..where(
        l.deletedAt.isNull() &
            r.deletedAt.isNull() &
            l.kind.equalsValue(ReceiptKind.food) &
            l.name.isNotNull(),
      );
    return [
      for (final row in await q.get())
        if ((row.readTable(l), row.readTable(r)) case (
          final line,
          final receipt,
        ))
          PaidLine(
            name: line.name!,
            cents: line.cents,
            day: receipt.shoppedOn,
            quantity: line.quantity,
            unit: line.unit,
            store: receipt.store,
          ),
    ];
  }

  Map<String, PriceNow>? _applied;

  /// Makes every estimate count [prices]: recipes, plans and the shopping
  /// list. The owner's single items (D-130) that still have the price the
  /// app gave them follow; a price the owner typed stays.
  Future<void> apply(Map<String, PriceNow> prices) async {
    if (mapEquals(_applied, prices)) return;
    _applied = prices;
    usePrices({for (final e in prices.entries) e.key: e.value.centsPerKg});
    await _priceItems();
    await _ownFoods.publish();
  }

  /// The single items' prices, in step with their food's.
  Future<void> _priceItems() => _db.transaction(() async {
    final starters = {
      for (final s in starterItems) s.name.toLowerCase(): s.toOwnFood(),
    };
    final before = _itemPrices(await _get(itemsSetting));
    final after = <String, int>{};
    for (final food in await _ownFoods.all()) {
      final starter = starters[food.name.trim().toLowerCase()];
      final cents = starter?.priceCents;
      if (cents == null || !_priceIsOurs(food, starter!, before[food.id])) {
        continue;
      }
      final table = tableFoodNamed(food.name);
      final now = table == null
          ? cents
          : (cents * atPriceNow(table).centsPerKg / table.centsPerKg).round();
      if (now != cents) after[food.id] = now;
      if (now == food.priceCents) continue;
      await (_db.update(
        _db.ownFoods,
      )..where((f) => f.id.equals(food.id))).write(
        OwnFoodsCompanion(priceCents: Value(now), updatedAt: Value(_now())),
      );
    }
    if (!mapEquals(before, after)) {
      await _set(itemsSetting, jsonEncode(after));
    }
  });

  static bool _priceIsOurs(OwnFood food, OwnFood starter, int? ours) =>
      food.bought == null &&
      food.priceFor == starter.priceFor &&
      (food.priceFor != null || food.per == starter.per) &&
      (food.priceCents == starter.priceCents ||
          (ours != null && food.priceCents == ours));

  static Map<String, int> _itemPrices(String? saved) {
    try {
      return (jsonDecode(saved ?? '{}') as Map<String, Object?>)
          .cast<String, int>()
          .map(MapEntry.new);
    } on Object {
      return {};
    }
  }

  // ---------------------------------------------------------------------
  // Everyone's

  /// Whether the owner's prices go to the server.
  Stream<bool> watchSharing() =>
      _watch(sharingSetting).map((v) => v != 'off').distinct();

  /// [exchange] after it, so what was sent goes away.
  Future<void> setSharing(bool on) => _set(sharingSetting, on ? 'on' : 'off');

  Future<void>? _running;
  bool _again = false;

  /// Sends the owner's prices as [userId] when they've changed, and asks
  /// for other people's once in [fetchEvery]. Offline, or with a server
  /// that says no, nothing changes, and the next call tries again.
  Future<void> exchange(SyncBackend backend, String userId) {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = () async {
      try {
        do {
          _again = false;
          await _send(backend, userId);
          await _fetch(backend);
        } while (_again);
      } on SyncOffline {
        // Next time.
      } on SyncRejected catch (e) {
        debugPrint('Food prices: $e');
      } finally {
        _running = null;
        _again = false;
      }
    }();
  }

  Future<void> _send(SyncBackend backend, String userId) async {
    final on = await _get(sharingSetting) != 'off';
    final rows = on
        ? pricesToShare(await _paid(), today: Day.of(_now()))
        : const <SharedPrice>[];
    final json = [for (final r in rows) r.toJson()];
    final sent = await _get(sentSetting);
    final now = jsonEncode({'as': userId, 'prices': json});
    if (sent == now) return;
    // Nothing to send, and nothing of ours there: a second phone with no
    // receipts mustn't wipe what the first one sent.
    if (rows.isEmpty && (sent == null || !sent.contains('"as":"$userId"'))) {
      return;
    }
    // The whole set each time: a receipt taken back goes away with it.
    await backend.rpc('share_prices', {'p_prices': json});
    await _set(sentSetting, now);
  }

  Future<void> _fetch(SyncBackend backend) async {
    final at = _othersAt(await _get(othersSetting));
    final now = _now();
    if (at != null && !at.isAfter(now) && now.difference(at) < fetchEvery) {
      return;
    }
    final answer = await backend.rpc('food_prices', const {});
    if (answer is! Map) return;
    await _set(
      othersSetting,
      jsonEncode({'at': now.toUtc().toIso8601String(), 'prices': answer}),
    );
  }

  static DateTime? _othersAt(String? saved) {
    try {
      final json = jsonDecode(saved ?? '') as Map<String, Object?>;
      return DateTime.parse(json['at']! as String);
    } on Object {
      return null;
    }
  }

  Future<Map<String, OthersPrice>> _others() async {
    final saved = await _get(othersSetting);
    final at = _othersAt(saved);
    if (at == null || _now().difference(at) > othersKeep) return const {};
    final out = <String, OthersPrice>{};
    final prices = (jsonDecode(saved!) as Map<String, Object?>)['prices'];
    if (prices is! Map) return out;
    for (final e in prices.entries) {
      if ((e.key, e.value) case (
        final String food,
        [final num cents, final num people],
      )) {
        out[food] = (centsPerKg: cents.toDouble(), people: people.toInt());
      }
    }
    return out;
  }

  // ---------------------------------------------------------------------

  Stream<String?> _watch(String name) =>
      (_db.select(_db.appSettings)..where((s) => s.name.equals(name)))
          .watchSingleOrNull()
          .map((r) => r?.value);

  Future<String?> _get(String name) async => (await (_db.select(
    _db.appSettings,
  )..where((s) => s.name.equals(name))).getSingleOrNull())?.value;

  Future<void> _set(String name, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(
          name: name,
          value: value,
          updatedAt: Value(_now()),
        ),
      );
}
