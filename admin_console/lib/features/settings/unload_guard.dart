import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'unload_guard_stub.dart'
    if (dart.library.js_interop) 'unload_guard_web.dart'
    as impl;

/// Asks the browser to check with the person before the tab is closed or
/// reloaded. This is the one place App settings touches the browser
/// directly; tests replace it through [unloadGuardProvider].
abstract class UnloadGuard {
  /// True while there is something to lose. Safe to call repeatedly.
  set active(bool value);

  void dispose();
}

/// The real browser's guard on the web, a harmless stand-in elsewhere.
final unloadGuardProvider = Provider<UnloadGuard>((ref) {
  final guard = impl.createUnloadGuard();
  ref.onDispose(guard.dispose);
  return guard;
});
