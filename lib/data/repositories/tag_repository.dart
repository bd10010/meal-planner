import 'package:drift/drift.dart';

import '../../domain/recipes/recipe_enums.dart';
import '../db/database.dart';

class TagRepository {
  TagRepository(this._db);

  final AppDatabase _db;

  /// All tags, by kind (enum order) then name. Updates live.
  Stream<List<Tag>> watchTags() =>
      (_db.select(_db.tags)..where((t) => t.deletedAt.isNull())).watch().map(
        (tags) => tags
          ..sort(
            (a, b) => a.kind.index != b.kind.index
                ? a.kind.index - b.kind.index
                : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          ),
      );

  /// Adds a tag, or returns the existing one with the same name (any case).
  /// A deleted tag with that name comes back, with its recipes.
  Future<Tag> addTag(TagKind kind, String name) async {
    final clean = _clean(name);
    final same = await _named(kind, clean);
    final live = same.where((t) => t.deletedAt == null);
    if (live.isNotEmpty) return live.first;
    if (same.isNotEmpty) {
      await restoreTag(same.first.id);
      return same.first.copyWith(deletedAt: const Value(null));
    }
    return _db
        .into(_db.tags)
        .insertReturning(TagsCompanion.insert(kind: kind, name: clean));
  }

  /// How many of the owner's recipes (not deleted) have the tag.
  Future<int> recipeCount(String tagId) async {
    final count = _db.recipeTags.recipeId.count();
    final q =
        _db.selectOnly(_db.recipeTags).join([
            innerJoin(
              _db.recipes,
              _db.recipes.id.equalsExp(_db.recipeTags.recipeId),
            ),
          ])
          ..addColumns([count])
          ..where(
            _db.recipeTags.tagId.equals(tagId) & _db.recipes.deletedAt.isNull(),
          );
    return (await q.getSingle()).read(count) ?? 0;
  }

  /// Soft delete (D-031): the tag disappears from every list and recipe,
  /// but its recipe links stay, so [restoreTag] (or adding a tag with the
  /// same name) brings it back as it was.
  Future<void> deleteTag(String id) {
    final now = DateTime.now();
    return (_db.update(_db.tags)..where((t) => t.id.equals(id))).write(
      TagsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> restoreTag(String id) =>
      (_db.update(_db.tags)..where((t) => t.id.equals(id))).write(
        TagsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// False when another tag of the same kind already has the name.
  Future<bool> renameTag(Tag tag, String name) => _db.transaction(() async {
    final clean = _clean(name);
    final now = DateTime.now();
    final taken = await _named(tag.kind, clean);
    if (taken.any((t) => t.id != tag.id && t.deletedAt == null)) return false;
    // The database allows one tag per kind and exact name, deleted ones
    // included: a deleted tag with this name gets a name of its own.
    for (final old in taken) {
      if (old.id == tag.id || old.name != clean) continue;
      await (_db.update(_db.tags)..where((t) => t.id.equals(old.id))).write(
        TagsCompanion(
          name: Value('$clean (deleted ${old.id.substring(0, 8)})'),
          updatedAt: Value(now),
        ),
      );
    }
    await (_db.update(_db.tags)..where((t) => t.id.equals(tag.id))).write(
      TagsCompanion(name: Value(clean), updatedAt: Value(now)),
    );
    return true;
  });

  /// Tags of [kind] named [name] in any case, deleted ones included.
  Future<List<Tag>> _named(TagKind kind, String name) =>
      (_db.select(_db.tags)..where(
            (t) =>
                t.kind.equalsValue(kind) &
                t.name.lower().equals(name.toLowerCase()),
          ))
          .get();

  static String _clean(String name) =>
      name.trim().replaceAll(RegExp(r'\s+'), ' ');
}
