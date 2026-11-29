import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:web/web.dart' as web;

import 'user_photos.dart';

PhotoFiles platformPhotoFiles() => _IndexedDbPhotoFiles();

/// Photos as blobs in an IndexedDB object store, keyed by id, and drawn
/// from blob: URLs so their bytes never pass through Dart.
class _IndexedDbPhotoFiles implements PhotoFiles {
  static const _storeName = 'photos';

  Future<web.IDBDatabase>? _db;
  final _urls = <String, String>{};

  Future<web.IDBDatabase> get _database => _db ??= () {
    final request = web.window.indexedDB.open('rest-ui-photos', 1);
    request.onupgradeneeded = ((web.Event _) {
      (request.result! as web.IDBDatabase).createObjectStore(_storeName);
    }).toJS;
    return _done(request).then((db) => db! as web.IDBDatabase);
  }();

  Future<web.IDBObjectStore> _store(String mode) async =>
      (await _database).transaction(_storeName.toJS, mode).objectStore(_storeName);

  static Future<JSAny?> _done(web.IDBRequest request) {
    final done = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
    request.onerror = ((web.Event _) => done.completeError(
      StateError(request.error?.message ?? 'IndexedDB failed'),
    )).toJS;
    return done.future;
  }

  StoredPhoto _stored(String id, web.Blob blob) {
    final url = _urls[id] ??= web.URL.createObjectURL(blob);
    return (id: id, image: NetworkImage(url));
  }

  @override
  Future<List<StoredPhoto>> list() async {
    final store = await _store('readonly');
    // Ask for both before awaiting either, so the transaction stays open.
    final keys = _done(store.getAllKeys());
    final blobs = _done(store.getAll());
    final ids = ((await keys)! as JSArray<JSString>).toDart;
    final values = ((await blobs)! as JSArray<web.Blob>).toDart;
    return [for (var i = 0; i < ids.length; i++) _stored(ids[i].toDart, values[i])];
  }

  @override
  Future<StoredPhoto> save(String id, Uint8List bytes) async {
    final blob = web.Blob(<JSAny>[bytes.toJS].toJS);
    await _done((await _store('readwrite')).put(blob, id.toJS));
    return _stored(id, blob);
  }

  @override
  Future<void> delete(String id) async {
    await _done((await _store('readwrite')).delete(id.toJS));
    final url = _urls.remove(id);
    if (url != null) web.URL.revokeObjectURL(url);
  }
}
