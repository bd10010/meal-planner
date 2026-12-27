/// Signing in and the server's copy of a profile (5b, D-271, D-272).
/// The app talks to this interface only; [SupabaseAccountBackend] is the
/// real one, and tests use a fake. Screens never call it: they go through
/// `AccountRepository`.
library;

/// Who is signed in, as the account knows them.
class AccountUser {
  const AccountUser({required this.id, this.email, this.name, this.photoUrl});

  /// Supabase's user id.
  final String id;
  final String? email;

  /// From Google.
  final String? name;
  final String? photoUrl;
}

/// The server's row in `profiles`.
class RemoteProfile {
  const RemoteProfile({
    required this.id,
    required this.userId,
    required this.displayName,
    this.photoUrl,
  });

  final String id;
  final String userId;
  final String displayName;
  final String? photoUrl;
}

/// Why signing in didn't work, in words for the person.
class AccountException implements Exception {
  const AccountException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class AccountBackend {
  /// False when the online part couldn't start (then the Account page
  /// says so, and everything else works as before).
  bool get available;

  /// Signed in now, or null.
  AccountUser? get currentUser;

  /// Each sign-in and sign-out.
  Stream<AccountUser?> get userChanges;

  /// Google's account picker, then the server's session. Null when the
  /// person backed out; [AccountException] when it failed.
  Future<AccountUser?> signInWithGoogle();

  Future<void> signOut();

  /// The account's profile on the server, or null if it has none yet.
  Future<RemoteProfile?> fetchProfile(String userId);

  /// Adds or updates the account's profile on the server.
  Future<void> saveProfile(RemoteProfile profile);
}

/// No online part (tests, or the backend failed to start).
class NoAccountBackend implements AccountBackend {
  const NoAccountBackend();

  @override
  bool get available => false;

  @override
  AccountUser? get currentUser => null;

  @override
  Stream<AccountUser?> get userChanges => const Stream.empty();

  @override
  Future<AccountUser?> signInWithGoogle() async => throw const AccountException(
    "Accounts aren't available on this phone right now.",
  );

  @override
  Future<void> signOut() async {}

  @override
  Future<RemoteProfile?> fetchProfile(String userId) async => null;

  @override
  Future<void> saveProfile(RemoteProfile profile) async {}
}
