import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/receipts/receipt_match.dart';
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

  /// Saves [receipt]: food lines go into the pantry (dated the day
  /// shopped), every line is kept, and food and not-food answers are
  /// remembered. Unknown lines are kept but neither added nor remembered.
  Future<SavedReceipt> save(ReviewedReceipt receipt) => _db.transaction(
    () async {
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
                itemKey: Value(food ? PantryRepository.keyOf(line.name) : null),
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
    },
  );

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
