import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/features/common/money.dart';

/// The shopping list's total (D-086): whole dollars from $10.
void main() {
  test('approxTotal: whole dollars from \$10, 10¢ below', () {
    expect(approxTotal(3427), '≈ \$34');
    expect(approxTotal(994), '≈ \$9.90');
    // 10¢ rounding reaches $10, so whole dollars.
    expect(approxTotal(999.6), '≈ \$10');
    expect(approxTotal(4), '<\$0.10');
  });

  test('approxMoney rounds to 10¢', () {
    expect(approxMoney(214), '≈ \$2.10');
    expect(approxMoney(0), '≈ \$0.00');
  });
}
