@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/services/photo_files_web.dart';
import 'package:web/web.dart' as web;

import 'photos_test.dart' show onePixelPng;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('IndexedDB keeps photos between instances and serves them as blob URLs', () async {
    final files = platformPhotoFiles();
    for (final p in await files.list()) {
      await files.delete(p.id);
    }

    final saved = await files.save('user-1', onePixelPng);
    await files.save('user-2', onePixelPng);
    expect(saved.id, 'user-1');

    // A new instance, as after a reload, sees both, oldest first.
    final listed = await platformPhotoFiles().list();
    expect([for (final p in listed) p.id], ['user-1', 'user-2']);

    final url = (listed.first.image as NetworkImage).url;
    expect(url, startsWith('blob:'));
    final response = await web.window.fetch(url.toJS).toDart;
    final bytes = (await response.arrayBuffer().toDart).toDart.asUint8List();
    expect(bytes, onePixelPng);

    // Flutter web decodes it the way the scenery page asks for it.
    final decoded = Completer<ImageInfo>();
    ResizeImage(listed.first.image, width: 400)
        .resolve(ImageConfiguration.empty)
        .addListener(ImageStreamListener((info, _) => decoded.complete(info), onError: decoded.completeError));
    expect((await decoded.future).image.width, 1);

    await files.delete('user-1');
    expect([for (final p in await platformPhotoFiles().list()) p.id], ['user-2']);
    await files.delete('user-2');
  });
}
