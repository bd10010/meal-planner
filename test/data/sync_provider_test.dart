import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';

import '../fake_account_backend.dart';
import '../fake_sync_server.dart';
import '../helpers.dart' show testDatabase;

/// The sync service runs only while signed in, once the phone's profile
/// is linked to that account (5c-1).
void main() {
  test('no sync signed out; it starts after sign-in and linking, and stops '
      'at sign-out', () async {
    final db = testDatabase();
    final docs = Directory.systemTemp.createTempSync('meal_planner_sp_');
    final account = FakeAccountBackend(next: sam);
    final server = FakeSyncServer();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        documentsDirProvider.overrideWithValue(docs),
        accountBackendProvider.overrideWithValue(account),
        syncBackendProvider.overrideWithValue(server.as(sam.id)),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
      docs.deleteSync(recursive: true);
    });
    final seen = <SyncService?>[];
    container.listen(
      syncServiceProvider,
      (_, s) => seen.add(s),
      fireImmediately: true,
    );
    Future<void> settle() => Future.delayed(const Duration(milliseconds: 50));

    await settle();
    expect(container.read(syncServiceProvider), isNull);
    expect(container.read(sharedPlanRepositoryProvider), isNull);

    await container.read(accountRepositoryProvider).signIn();
    await settle();
    final sync = container.read(syncServiceProvider);
    expect(sync, isNotNull);
    expect(container.read(sharedPlanRepositoryProvider), isNotNull);
    await sync!.syncNow();
    expect(sync.status, SyncStatus.upToDate);

    await container.read(accountRepositoryProvider).signOut();
    await settle();
    expect(container.read(syncServiceProvider), isNull);
    expect(seen.whereType<SyncService>(), hasLength(1));
  });
}
