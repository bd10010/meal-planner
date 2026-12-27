import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';

import '../fake_account_backend.dart';
import '../helpers.dart';

/// More → Account (5b, D-272, D-277), through the real app.
void main() {
  Future<void> openAccount(WidgetTester tester) async {
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
  }

  testWidgets('Continue with Google signs in; More shows who; Sign out', (
    tester,
  ) async {
    final server = FakeAccountBackend(next: sam);
    final db = await pumpApp(
      tester,
      overrides: [accountBackendProvider.overrideWithValue(server)],
    );
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    expect(find.text('Not signed in'), findsOneWidget);

    await openAccount(tester);
    expect(find.textContaining('stay on this phone'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(find.text('Sam Lee'), findsOneWidget);
    expect(find.text('sam@example.com'), findsOneWidget);
    expect(find.text('S'), findsOneWidget);
    final me = await (db.select(
      db.profiles,
    )..where((p) => p.isMe.equals(true))).getSingle();
    expect(me.userId, 'user-sam');

    await pressBack(tester);
    expect(find.text('Sam Lee · sam@example.com'), findsOneWidget);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(server.signOuts, 1);
  });

  testWidgets('backing out of the picker leaves it as it was, no error', (
    tester,
  ) async {
    final server = FakeAccountBackend();
    await pumpApp(
      tester,
      overrides: [accountBackendProvider.overrideWithValue(server)],
    );
    await openAccount(tester);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a failed sign-in says why', (tester) async {
    final server = FakeAccountBackend(next: sam)
      ..failSignIn = "Couldn't reach the server.";
    await pumpApp(
      tester,
      overrides: [accountBackendProvider.overrideWithValue(server)],
    );
    await openAccount(tester);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't reach the server."), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('without the online part, the button is off and says so', (
    tester,
  ) async {
    await pumpApp(tester);
    await openAccount(tester);
    final button = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Continue with Google'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    expect(button.onPressed, isNull);
    expect(find.textContaining("Accounts aren't available"), findsOneWidget);
  });
}
