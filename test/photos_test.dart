import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/services/user_photos.dart';
import 'package:rest_ui/ui/photos.dart';

/// Keeps photos in a map, standing in for the device's storage.
class MemoryPhotoFiles implements PhotoFiles {
  final saved = <String, Uint8List>{};

  @override
  Future<List<StoredPhoto>> list() async => [
    for (final id in saved.keys.toList()..sort()) (id: id, image: MemoryImage(saved[id]!)),
  ];

  @override
  Future<StoredPhoto> save(String id, Uint8List bytes) async {
    saved[id] = bytes;
    return (id: id, image: MemoryImage(bytes));
  }

  @override
  Future<void> delete(String id) async => saved.remove(id);
}

final onePixelPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
  0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  test('added photos are kept between launches and can be removed', () async {
    final files = MemoryPhotoFiles();
    final photos = await UserPhotos.load(files);
    final first = await photos.add(onePixelPng);
    final second = await photos.add(onePixelPng);
    expect(first, startsWith(userPhotoPrefix));
    expect(second, isNot(first));

    final reloaded = await UserPhotos.load(files);
    expect([for (final p in reloaded.photos) p.id], [first, second]);

    await reloaded.remove(first);
    expect([for (final p in reloaded.photos) p.id], [second]);
    expect((await UserPhotos.load(files)).photos.single.id, second);
  });

  test('a chosen user photo is shown; a missing one falls back to Auto', () async {
    final photos = await UserPhotos.load(MemoryPhotoFiles());
    final id = await photos.add(onePixelPng);
    final now = DateTime(2026, 11, 29, 12);

    final chosen = resolvePhoto(id, now, photos.photos);
    expect(chosen.id, id);
    expect(chosen.photographer, isNull);
    expect(findPhoto(id, photos.photos)?.title, 'Your photo');

    final auto = resolvePhoto(id, now);
    expect(scenePhotos, contains(auto));
    expect(auto.mood, PhotoMood.day);
  });

  test('a store that fails to load starts empty', () async {
    final photos = await UserPhotos.load(_BrokenPhotoFiles());
    expect(photos.photos, isEmpty);
  });
}

class _BrokenPhotoFiles extends MemoryPhotoFiles {
  @override
  Future<List<StoredPhoto>> list() => Future.error(StateError('no storage'));
}
