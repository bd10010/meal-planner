import 'dart:io';

import 'package:path/path.dart' as p;

import '../db/tables.dart' show newId;

/// Recipe and step photos, kept as files in the app's documents folder.
/// The database only stores the path relative to that folder
/// (`photos/<uuid>.jpg`), so a backup restored on another phone still works.
class PhotoStore {
  PhotoStore(this.root);

  /// The app's documents folder.
  final Directory root;

  File file(String relativePath) =>
      File(p.joinAll([root.path, ...relativePath.split('/')]));

  /// Copies a picked image into the app and returns its relative path.
  Future<String> import(String sourcePath) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final name = '${newId()}${ext.isEmpty ? '.jpg' : ext}';
    final dir = Directory(p.join(root.path, 'photos'));
    await dir.create(recursive: true);
    await File(sourcePath).copy(p.join(dir.path, name));
    return 'photos/$name';
  }

  /// Saves a downloaded image ([extension] like `.jpg`) and returns its
  /// relative path. Written synchronously: a photo is small, and widget
  /// tests can't wait for real file I/O.
  String saveBytes(List<int> bytes, String extension) {
    final name = '${newId()}$extension';
    final dir = Directory(p.join(root.path, 'photos'))
      ..createSync(recursive: true);
    File(p.join(dir.path, name)).writeAsBytesSync(bytes, flush: true);
    return 'photos/$name';
  }

  /// A second file with the same photo, for a copied recipe (D-387), so
  /// changing one recipe's photo leaves the other's. Null when it's gone.
  /// Synchronous, like [saveBytes].
  String? copy(String relativePath) {
    final f = file(relativePath);
    if (!f.existsSync()) return null;
    return saveBytes(f.readAsBytesSync(), p.extension(relativePath));
  }

  /// Saves [bytes] at [relativePath] (`photos/<uuid>.jpg`): a photo that
  /// keeps its name from another phone (5c-1). Synchronous, like
  /// [saveBytes].
  void writeAt(String relativePath, List<int> bytes) {
    final f = file(relativePath);
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes, flush: true);
  }

  /// Synchronous inside, like [saveBytes], so widget tests can check it.
  Future<void> delete(String relativePath) async {
    final f = file(relativePath);
    if (f.existsSync()) f.deleteSync();
  }
}
