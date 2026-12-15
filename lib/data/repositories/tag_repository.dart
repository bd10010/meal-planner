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
  Future<Tag> addTag(TagKind kind, String name) async {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final existing =
        await (_db.select(_db.tags)..where(
              (t) =>
                  t.kind.equalsValue(kind) &
                  t.name.lower().equals(clean.toLowerCase()),
            ))
            .getSingleOrNull();
    if (existing != null) {
      if (existing.deletedAt == null) return existing;
      await (_db.update(_db.tags)..where((t) => t.id.equals(existing.id)))
          .write(const TagsCompanion(deletedAt: Value(null)));
      return existing.copyWith(deletedAt: const Value(null));
    }
    return _db
        .into(_db.tags)
        .insertReturning(TagsCompanion.insert(kind: kind, name: clean));
  }
}
