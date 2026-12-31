// The walk that takes the iPhone pictures, tried here first (D-470), on
// iPhones of three sizes: nothing may overflow, and every screen is found.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration_test/walk.dart';
import 'helpers.dart';

void main() {
  // Points, pixels per point, and what the notch and the home bar take.
  const iPhones = {
    'iPhone SE': (Size(375, 667), 2.0, 20.0, 0.0),
    'iPhone 13 mini': (Size(375, 812), 3.0, 50.0, 34.0),
    'iPhone 17': (Size(402, 874), 3.0, 62.0, 34.0),
  };
  for (final MapEntry(key: name, value: (size, dpr, top, bottom))
      in iPhones.entries) {
    testWidgets(
      'the walk for the iPhone pictures finds every screen: $name',
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      (tester) async {
        await pumpApp(tester);
        tester.view
          ..physicalSize = size * dpr
          ..devicePixelRatio = dpr
          ..padding = FakeViewPadding(top: top * dpr, bottom: bottom * dpr)
          ..viewPadding = FakeViewPadding(top: top * dpr, bottom: bottom * dpr);
        await tester.pumpAndSettle();
        final seen = <String>[];
        await walkTheApp(tester, (name) async => seen.add(name));
        expect(seen, hasLength(18));
      },
    );
  }
}
