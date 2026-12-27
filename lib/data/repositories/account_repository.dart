import 'package:drift/drift.dart';

import '../account/account_backend.dart';
import '../db/database.dart';

/// Signing in, and tying the phone's own profile (`isMe`) to the account
/// (5b, D-272, D-277). Nothing else goes online here: recipes, plans, the
/// food log and weight stay on the phone (D-270).
class AccountRepository {
  AccountRepository(this._db, this._backend);

  final AppDatabase _db;
  final AccountBackend _backend;

  bool get available => _backend.available;

  /// Who's signed in, now and on every change.
  Stream<AccountUser?> watchUser() async* {
    yield _backend.currentUser;
    yield* _backend.userChanges;
  }

  /// The phone's own profile.
  Stream<Profile> watchMe() => (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).watchSingle();

  /// Every profile's name by id: yours and the people you share plans
  /// with (5c-1). An empty name: the server hasn't shown it yet.
  Stream<Map<String, String>> watchNames() => _db
      .select(_db.profiles)
      .watch()
      .map((rows) => {for (final p in rows) p.id: p.displayName});

  /// Google's picker, then [link]. Null when the person backed out. If
  /// the profile can't be set up, they're signed out again, so the app
  /// never shows "signed in" with no profile behind it.
  Future<AccountUser?> signIn() async {
    final user = await _backend.signInWithGoogle();
    if (user == null) return null;
    try {
      await link(user);
    } catch (e) {
      await _backend.signOut();
      if (e is AccountException) rethrow;
      throw AccountException(
        "Signed in, but your profile couldn't be set up ($e). Try again.",
      );
    }
    return user;
  }

  Future<void> signOut() => _backend.signOut();

  /// Ties the phone's profile to [user]'s profile on the server:
  /// - none there yet: the phone's profile goes up, with this phone's id;
  /// - one there (made on another phone): this phone takes its id and
  ///   name, and its recipes (and comments, likes) move with it;
  /// - the phone was signed in to a different account before, and this
  ///   one has none: a new id, so the two accounts never share one.
  /// The name: the phone's if it was changed from "Me", else Google's.
  Future<void> link(AccountUser user) async {
    final me = await (_db.select(
      _db.profiles,
    )..where((p) => p.isMe.equals(true))).getSingle();
    final remote = await _backend.fetchProfile(user.id);

    final String id;
    final String name;
    if (remote != null) {
      id = remote.id;
      name = remote.displayName;
    } else {
      id = me.userId == null || me.userId == user.id ? me.id : newId();
      final google = user.name?.trim() ?? '';
      name = me.displayName != defaultMeName || google.isEmpty
          ? me.displayName
          : google;
      await _backend.saveProfile(
        RemoteProfile(
          id: id,
          userId: user.id,
          displayName: name,
          photoUrl: user.photoUrl,
        ),
      );
    }

    await _db.transaction(() async {
      if (id != me.id) await _moveMe(me, id);
      await (_db.update(_db.profiles)..where((p) => p.id.equals(id))).write(
        ProfilesCompanion(
          userId: Value(user.id),
          displayName: Value(name),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Gives the phone's profile the id [to]: a new row, everything that
  /// pointed at the old one moved over, then the old row removed (foreign
  /// keys are on, so in that order).
  Future<void> _moveMe(Profile me, String to) async {
    await _db
        .into(_db.profiles)
        .insert(
          ProfilesCompanion.insert(
            id: Value(to),
            displayName: me.displayName,
            isMe: const Value(true),
            createdAt: Value(me.createdAt),
          ),
          mode: InsertMode.insertOrReplace,
        );
    for (final (table, column) in const [
      ('recipes', 'owner_id'),
      ('comments', 'author_id'),
      ('likes', 'author_id'),
    ]) {
      await _db.customUpdate(
        'UPDATE $table SET $column = ? WHERE $column = ?',
        variables: [Variable.withString(to), Variable.withString(me.id)],
        updates: {
          if (table == 'recipes') _db.recipes,
          if (table == 'comments') _db.comments,
          if (table == 'likes') _db.likes,
        },
      );
    }
    await (_db.delete(_db.profiles)..where((p) => p.id.equals(me.id))).go();
  }
}

/// The phone's own profile's name until it's changed (the database's
/// seed).
const defaultMeName = 'Me';
