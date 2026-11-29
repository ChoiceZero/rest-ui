import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'user_photos.dart';

PhotoFiles platformPhotoFiles() => _DirectoryPhotoFiles();

/// One file per photo in the app's support directory, named by id.
class _DirectoryPhotoFiles implements PhotoFiles {
  Future<Directory>? _dir;

  Future<Directory> get _directory => _dir ??= getApplicationSupportDirectory().then(
    (base) => Directory('${base.path}${Platform.pathSeparator}photos').create(recursive: true),
  );

  Future<File> _file(String id) async => File('${(await _directory).path}${Platform.pathSeparator}$id');

  @override
  Future<List<StoredPhoto>> list() async {
    final files = await (await _directory).list().where((e) => e is File).cast<File>().toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    return [for (final f in files) (id: f.uri.pathSegments.last, image: FileImage(f))];
  }

  @override
  Future<StoredPhoto> save(String id, Uint8List bytes) async {
    final file = await (await _file(id)).writeAsBytes(bytes, flush: true);
    return (id: id, image: FileImage(file));
  }

  @override
  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }
}
