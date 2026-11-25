// The MPRIS backend needs dart:io (D-Bus), which doesn't exist on the web.
export 'media_platform_stub.dart' if (dart.library.io) 'media_platform_io.dart';
