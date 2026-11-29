// Native builds keep photos as files; browsers have no file system, so the
// web build keeps them in IndexedDB.
export 'photo_files_io.dart' if (dart.library.js_interop) 'photo_files_web.dart';
