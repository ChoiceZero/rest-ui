// The browser's Media Session API exists only on the web.
export 'media_session_stub.dart' if (dart.library.js_interop) 'media_session_web.dart';
