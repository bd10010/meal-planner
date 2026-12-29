import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/receipts/receipt_match.dart';
import '../../domain/receipts/receipt_parser.dart';
import '../../domain/receipts/receipt_review.dart';
import '../db/database.dart';
import 'pantry_repository.dart';

/// What [ReceiptRepository.save] did, so Undo can take it back.
class SavedReceipt {
  const SavedReceipt(this.receiptId, this.pantryItemIds, this._aliases);

  final String receiptId;

  /// The pantry items it added, one per food line.
  final List<String> pantryItemIds;

  /// Each answer it remembered: its id, and the name it had before (null
  /// with `created` for one that's new).
  final List<({String id, bool created, String? before})> _aliases;
}

/// Scanned receipts (2b, D-067): saving a reviewed one adds its food to
/// the pantry, keeps its lines as the price history, and remembers each
/// answer for that store's next receipt (D-004).
class ReceiptRepository {
  ReceiptRepository(this._db, this._pantry, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final PantryRepository _pantry;
  final DateTime Function() _now;

  /// The answers remembered, by printed text (`receiptTextKey`): this
  /// store's, then any other store's for texts this one hasn't had.
  Future<Map<String, ReceiptAnswer>> answers(String? store) async {
    final rows =
        await (_db.select(_db.receiptAliases)
              ..where((a) => a.deletedAt.isNull())
              ..orderBy([(a) => OrderingTerm.asc(a.updatedAt)]))
            .get();
    final here = store ?? '';
    final out = <String, ReceiptAnswer>{};
    // Later rows win; this store's are put last so they win over others'.
    for (final r in [
      ...rows.where((r) => r.store != here),
      ...rows.where((r) => r.store == here),
    ]) {
      out[r.printedKey] = ReceiptAnswer(r.name);
    }
    return out;
  }

  /// Saves [receipt]: food lines go into My pantry, or the shared one
  /// [pantryId] (dated the day
  /// shopped), every line is kept, and food and not-food answers are
  /// remembered. Unknown lines are kept but neither added nor remembered.
  Future<SavedReceipt> save(ReviewedReceipt receipt, {String? pantryId}) =>
      _db.transaction(() async {
        final receiptId = newId();
        await _db
            .into(_db.receipts)
            .insert(
              ReceiptsCompanion.insert(
                id: Value(receiptId),
                store: Value(receipt.store),
                shoppedOn: receipt.day,
                totalCents: Value(receipt.totalCents),
                ocr: Value(
                  receipt.pages.isEmpty
                      ? null
                      : jsonEncode([for (final p in receipt.pages) p.toJson()]),
                ),
              ),
            );

        final added = <String>[];
        final aliases = <({String id, bool created, String? before})>[];
        for (final (i, line) in receipt.lines.indexed) {
          final food = line.kind == ReceiptKind.food && line.name.isNotEmpty;
          String? itemId;
          if (food) {
            itemId = await _pantry.addItem(
              line.name,
              quantity: line.quantity,
              unit: line.unit,
              addedOn: receipt.day,
              pantryId: pantryId,
            );
            added.add(itemId);
          }
          await _db
              .into(_db.receiptLines)
              .insert(
                ReceiptLinesCompanion.insert(
                  receiptId: receiptId,
                  position: i,
                  printed: line.item.text,
                  cents: line.item.cents,
                  savedCents: Value(line.item.saved),
                  kind: food ? ReceiptKind.food : _kindOf(line),
                  name: Value(food ? line.name : null),
                  itemKey: Value(
                    food ? PantryRepository.keyOf(line.name) : null,
                  ),
                  quantity: Value(food ? line.quantity : null),
                  unit: Value(food ? line.unit : null),
                  pantryItemId: Value(itemId),
                ),
              );
          if (food || line.kind == ReceiptKind.notFood) {
            final change = await _remember(
              receipt.store ?? '',
              line.printedKey,
              food ? line.name : null,
            );
            if (change != null) aliases.add(change);
          }
        }
        return SavedReceipt(receiptId, added, aliases);
      });

  /// Food with no name is skipped like an unknown line.
  static ReceiptKind _kindOf(ReviewedLine l) =>
      l.kind == ReceiptKind.food ? ReceiptKind.unknown : l.kind;

  /// Remembers that [printedKey] at [store] is [name] (null: not food).
  /// Returns what changed, or null when it was already so.
  Future<({String id, bool created, String? before})?> _remember(
    String store,
    String printedKey,
    String? name,
  ) async {
    if (printedKey.isEmpty) return null;
    final existing =
        await (_db.select(_db.receiptAliases)
              ..where(
                (a) =>
                    a.deletedAt.isNull() &
                    a.store.equals(store) &
                    a.printedKey.equals(printedKey),
              )
              ..limit(1))
            .getSingleOrNull();
    if (existing == null) {
      final id = newId();
      await _db
          .into(_db.receiptAliases)
          .insert(
            ReceiptAliasesCompanion.insert(
              id: Value(id),
              store: store,
              printedKey: printedKey,
              name: Value(name),
            ),
          );
      return (id: id, created: true, before: null);
    }
    if (existing.name == name) return null;
    await _writeAlias(existing.id, name);
    return (id: existing.id, created: false, before: existing.name);
  }

  Future<void> _writeAlias(String id, String? name) =>
      (_db.update(_db.receiptAliases)..where((a) => a.id.equals(id))).write(
        ReceiptAliasesCompanion(name: Value(name), updatedAt: Value(_now())),
      );

  /// Names read from earlier receipts, read again with the rules of
  /// [receiptReadingVersion], once per version (D-088). A food line whose
  /// name still has shorthand in it ("rf milk") gets the new reading
  /// ("2% milk"), and so do its pantry item and the name remembered for
  /// that store. A name the owner typed has no shorthand and is kept, and
  /// so is one the new rules read no better (not as food, and still with
  /// shorthand). Returns how many lines.
  Future<int> rereadNames() => _db.transaction(() async {
    final done = await (_db.select(
      _db.appSettings,
    )..where((s) => s.name.equals(_readingVersion))).getSingleOrNull();
    if ((int.tryParse(done?.value ?? '') ?? 1) >= receiptReadingVersion) {
      return 0;
    }
    final rows =
        await (_db.select(_db.receiptLines).join([
              innerJoin(
                _db.receipts,
                _db.receipts.id.equalsExp(_db.receiptLines.receiptId),
              ),
            ])..where(
              _db.receiptLines.deletedAt.isNull() &
                  _db.receipts.deletedAt.isNull() &
                  _db.receiptLines.kind.equalsValue(ReceiptKind.food),
            ))
            .get();
    final now = _now();
    var changed = 0;
    for (final row in rows) {
      final line = row.readTable(_db.receiptLines);
      final store = row.readTable(_db.receipts).store;
      final old = line.name;
      if (old == null || !hasReceiptShorthand(old)) continue;
      final guess = guessItem(
        ReceiptItem(line.printed, line.cents),
        store: store,
      );
      final name = guess.name;
      // Food, or at least a reading with no shorthand left in it ("prsl
      // creamy horser" the owner said was food: creamy horseradish).
      final better =
          guess.kind == ReceiptKind.food ||
          (guess.kind == ReceiptKind.unknown && !hasReceiptShorthand(name));
      if (!better || name.isEmpty || name == old) continue;
      final key = PantryRepository.keyOf(name);
      await (_db.update(
        _db.receiptLines,
      )..where((l) => l.id.equals(line.id))).write(
        ReceiptLinesCompanion(
          name: Value(name),
          itemKey: Value(key),
          updatedAt: Value(now),
        ),
      );
      if (line.pantryItemId case final id?) {
        await (_db.update(
          _db.pantryItems,
        )..where((p) => p.id.equals(id) & p.name.equals(old))).write(
          PantryItemsCompanion(
            name: Value(name),
            itemKey: Value(key),
            updatedAt: Value(now),
          ),
        );
      }
      await (_db.update(_db.receiptAliases)..where(
            (a) =>
                a.deletedAt.isNull() &
                a.store.equals(store ?? '') &
                a.printedKey.equals(receiptTextKey(line.printed)) &
                a.name.equals(old),
          ))
          .write(
            ReceiptAliasesCompanion(name: Value(name), updatedAt: Value(now)),
          );
      changed++;
    }
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            name: _readingVersion,
            value: '$receiptReadingVersion',
            updatedAt: Value(now),
          ),
        );
    return changed;
  });

  /// The setting that says which rules last read the saved names.
  static const _readingVersion = 'receipt_reading_version';

  /// Takes back what [save] did: the receipt, its lines, the pantry items
  /// it added and the answers it remembered.
  Future<void> undo(SavedReceipt saved) => _db.transaction(() async {
    final now = _now();
    await (_db.update(_db.receipts)..where((r) => r.id.equals(saved.receiptId)))
        .write(ReceiptsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    await (_db.update(
      _db.receiptLines,
    )..where((l) => l.receiptId.equals(saved.receiptId))).write(
      ReceiptLinesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    for (final id in saved.pantryItemIds) {
      await _pantry.delete(id);
    }
    for (final a in saved._aliases.reversed) {
      if (a.created) {
        await (_db.update(
          _db.receiptAliases,
        )..where((r) => r.id.equals(a.id))).write(
          ReceiptAliasesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
      } else {
        await _writeAlias(a.id, a.before);
      }
    }
  });
}
