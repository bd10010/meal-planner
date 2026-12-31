// The real app on a simulated iPhone, for `.github/workflows/ios.yml`. The
// workflow watches the log for "SHOT:name" and takes the picture from
// outside, so it has the notch and the home bar too.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:meal_planner/main.dart' as app;

import 'walk.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('a walk through the app', (tester) async {
    await app.main();
    await tester.pump(const Duration(seconds: 5));
    await walkTheApp(tester, (name) async {
      debugPrint('SHOT:$name');
      await Future<void>.delayed(const Duration(seconds: 2));
    });
  }, timeout: const Timeout(Duration(minutes: 8)));
}
