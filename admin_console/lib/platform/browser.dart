/// The few browser features the console needs directly: a key-value store
/// that survives a reload, saving a text file, and the page address.
///
/// On the web this is the real browser; everywhere else (tests) it is a
/// harmless in-memory stand-in.
library;

export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
