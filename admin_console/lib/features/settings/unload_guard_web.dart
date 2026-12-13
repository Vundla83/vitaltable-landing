import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'unload_guard.dart';

UnloadGuard createUnloadGuard() => _BrowserUnloadGuard();

/// Listens for `beforeunload` only while there are unsaved changes, so the
/// browser shows its own "Leave site?" question on close or reload.
class _BrowserUnloadGuard implements UnloadGuard {
  JSFunction? _listener;

  @override
  set active(bool value) {
    if (value == (_listener != null)) return;
    if (value) {
      final listener = ((web.BeforeUnloadEvent event) {
        event.preventDefault();
        // Older browsers ask only when this is set.
        event.returnValue = '';
      }).toJS;
      web.window.addEventListener('beforeunload', listener);
      _listener = listener;
    } else {
      web.window.removeEventListener('beforeunload', _listener);
      _listener = null;
    }
  }

  @override
  void dispose() => active = false;
}
