import 'dart:async';

import 'package:meal_planner/data/providers.dart';

/// Google's picker and the server, for tests (5b). [next] is who the
/// picker returns (null: the person backs out); [failSignIn] makes it
/// fail; [profiles] is the server's `profiles` table, by user id.
class FakeAccountBackend implements AccountBackend {
  FakeAccountBackend({this.next, this.available = true});

  AccountUser? next;
  String? failSignIn;
  Object? failFetch;
  final profiles = <String, RemoteProfile>{};
  final saved = <RemoteProfile>[];
  int signOuts = 0;

  AccountUser? _user;
  final _changes = StreamController<AccountUser?>.broadcast();

  @override
  final bool available;

  @override
  AccountUser? get currentUser => _user;

  @override
  Stream<AccountUser?> get userChanges => _changes.stream;

  @override
  Future<AccountUser?> signInWithGoogle() async {
    if (failSignIn case final message?) throw AccountException(message);
    if (next == null) return null;
    _user = next;
    _changes.add(_user);
    return _user;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    _user = null;
    _changes.add(null);
  }

  @override
  Future<RemoteProfile?> fetchProfile(String userId) async {
    if (failFetch case final e?) throw e;
    return profiles[userId];
  }

  @override
  Future<void> saveProfile(RemoteProfile profile) async {
    saved.add(profile);
    profiles[profile.userId] = profile;
  }
}

const sam = AccountUser(
  id: 'user-sam',
  email: 'sam@example.com',
  name: 'Sam Lee',
);
