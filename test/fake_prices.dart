import 'dart:math' as math;

import 'package:meal_planner/data/sync/sync_backend.dart';
import 'package:meal_planner/domain/nutrition/receipt_prices.dart'
    show middleOf;

/// `20261231000000_food_prices.sql` in memory, for the fake server: the
/// same rules and answers, without the limits on months.
class FakePrices {
  /// `price_reports` by profile id, as sent.
  final reports = <String, List<Map<String, Object?>>>{};

  /// How many times each RPC was called.
  final calls = <String, int>{};

  static const rpcs = {'share_prices', 'food_prices'};

  Object? call(String me, String name, Map<String, Object?> p) {
    calls.update(name, (n) => n + 1, ifAbsent: () => 1);
    if (name == 'share_prices') {
      if (p['p_prices'] is! List) throw const SyncRejected('bad_prices');
      reports[me] = [
        for (final r in p['p_prices']! as List<Object?>)
          {...r! as Map<String, Object?>},
      ];
      return null;
    }
    final prices = <String, List<double>>{};
    for (final MapEntry(key: who, value: rows) in reports.entries) {
      if (who == me) continue;
      for (final food in {for (final r in rows) r['food']! as String}) {
        final of = [
          for (final r in rows)
            if (r['food'] == food) r,
        ];
        final newest = of
            .map((r) => r['month']! as String)
            .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
        final logs = [
          for (final r in of)
            if (r['month'] == newest) math.log(r['cents']! as num),
        ];
        (prices[food] ??= []).add(logs.reduce((a, b) => a + b) / logs.length);
      }
    }
    return <String, Object?>{
      for (final e in prices.entries)
        if (e.value.length >= 2)
          e.key: [
            math.exp(middleOf(e.value)).round(),
            math.min(e.value.length, 10),
          ],
    };
  }
}
