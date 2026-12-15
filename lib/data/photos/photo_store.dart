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

  Future<void> delete(String relativePath) async {
    final f = file(relativePath);
    if (await f.exists()) await f.delete();
  }
}
