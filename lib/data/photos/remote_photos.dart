import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;

import '../sync/sync_backend.dart';
import 'photo_store.dart';

/// Photos of other people's recipes for the tiles (5d): each is fetched
/// from the bucket once, then kept in `photo_cache/`, apart from the
/// phone's own `photos/`, so it can be thinned out freely.
class RemotePhotos {
  RemotePhotos(this._store, this._backend, {this.keep = 300});

  final PhotoStore _store;
  final SyncBackend _backend;

  /// How many are kept: about 100 MB.
  final int keep;

  final _running = <String, Future<String?>>{};
  bool _thinned = false;

  /// Only a plain file name: nothing in someone else's data may point
  /// outside the folder.
  static final _name = RegExp(r'^[A-Za-z0-9_-]+\.[A-Za-z0-9]+$');

  /// The path on this phone of the bucket's photo [remote]
  /// (`<account>/<uuid>.jpg`), fetched if needed; null when it can't be
  /// had now.
  Future<String?> get(String remote) {
    final name = remote.split('/').last;
    if (!_name.hasMatch(name)) return Future.value();
    // Yours, or one that came with a recipe you opened.
    for (final path in ['photos/$name', 'photo_cache/$name']) {
      if (_store.file(path).existsSync()) return Future.value(path);
    }
    return _running[remote] ??=
        _fetch(
          remote,
          'photo_cache/$name',
          // A block, not `=>`: returning the future here would make it wait for
          // itself, for ever (L-306).
        ).whenComplete(() {
          _running.remove(remote);
        });
  }

  Future<String?> _fetch(String remote, String local) async {
    try {
      final bytes = await _backend.downloadPhoto(remote);
      if (bytes == null) return null;
      _thin();
      _store.writeAt(local, bytes);
      return local;
    } on SyncOffline {
      return null;
    } on SyncRejected catch (e) {
      debugPrint('Photo $remote: $e');
      return null;
    }
  }

  /// Once per run: the oldest go when there are more than [keep].
  void _thin() {
    if (_thinned) return;
    _thinned = true;
    final dir = Directory(p.join(_store.root.path, 'photo_cache'));
    if (!dir.existsSync()) return;
    final files = [
      for (final f in dir.listSync().whereType<File>())
        (file: f, at: f.lastModifiedSync()),
    ]..sort((a, b) => b.at.compareTo(a.at));
    for (final f in files.skip(keep)) {
      f.file.deleteSync();
    }
  }
}
