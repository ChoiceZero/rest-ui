import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../ui/photos.dart';
import 'photo_files.dart';

/// A saved photo's id and how to draw it.
typedef StoredPhoto = ({String id, ImageProvider image});

/// Keeps the bytes of the user's own photos between launches.
abstract class PhotoFiles {
  /// Every saved photo, oldest first.
  Future<List<StoredPhoto>> list();

  Future<StoredPhoto> save(String id, Uint8List bytes);

  Future<void> delete(String id);
}

/// Landscape photos the user added from the device.
class UserPhotos extends ChangeNotifier {
  UserPhotos._(this._files, this._photos);

  final PhotoFiles _files;
  final List<ScenePhoto> _photos;

  /// Oldest first.
  List<ScenePhoto> get photos => List.unmodifiable(_photos);

  static Future<UserPhotos> load([PhotoFiles? files]) async {
    files ??= platformPhotoFiles();
    var stored = const <StoredPhoto>[];
    try {
      stored = await files.list();
    } catch (_) {
      // Storage unavailable (e.g. a private window): start with none.
    }
    return UserPhotos._(files, [for (final s in stored) ScenePhoto.user(s.id, s.image)]);
  }

  /// Saves [bytes] as a new photo and returns its id.
  Future<String> add(Uint8List bytes) async {
    var n = DateTime.now().millisecondsSinceEpoch;
    while (_photos.any((p) => p.id == '$userPhotoPrefix$n')) {
      n++;
    }
    final stored = await _files.save('$userPhotoPrefix$n', bytes);
    _photos.add(ScenePhoto.user(stored.id, stored.image));
    notifyListeners();
    return stored.id;
  }

  /// Asks the user for images and adds them. Returns the id of the last one
  /// added, or `null` if they picked nothing.
  Future<String?> pick() async {
    final files = await FilePicker.pickFiles(type: FileType.image, dialogTitle: 'Choose photos');
    String? last;
    for (final f in files) {
      last = await add(await f.readAsBytes());
    }
    return last;
  }

  Future<void> remove(String id) async {
    _photos.removeWhere((p) => p.id == id);
    notifyListeners();
    await _files.delete(id);
  }
}
