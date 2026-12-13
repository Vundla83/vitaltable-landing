import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Kept for parity with the stand-in; unused in a browser.
final List<({String name, String text})> savedFiles = [];

String? storageRead(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void storageWrite(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {
    // Storage can be blocked; the choice then lasts for this visit only.
  }
}

void storageClear() {}

void saveTextFile(String name, String text) {
  final blob = web.Blob(
    [text.toJS].toJS,
    web.BlobPropertyBag(type: 'text/plain'),
  );
  final url = web.URL.createObjectURL(blob);
  final link = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name;
  web.document.body?.appendChild(link);
  link.click();
  link.remove();
  web.URL.revokeObjectURL(url);
}

Uri pageUri() => Uri.parse(web.window.location.href);

String pageOrigin() => web.window.location.origin;

bool isOnline() {
  try {
    return web.window.navigator.onLine;
  } catch (_) {
    return true;
  }
}

void replaceAddress(String path) {
  try {
    web.window.history.replaceState(null, '', path);
  } catch (_) {}
}

bool typingTargetHasFocus() {
  try {
    final tag = web.document.activeElement?.tagName.toUpperCase();
    return tag == 'INPUT' || tag == 'TEXTAREA';
  } catch (_) {
    return true;
  }
}
