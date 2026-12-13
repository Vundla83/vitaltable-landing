import 'unload_guard.dart';

UnloadGuard createUnloadGuard() => _NoUnloadGuard();

/// Outside a browser there is no tab to close.
class _NoUnloadGuard implements UnloadGuard {
  @override
  set active(bool value) {}

  @override
  void dispose() {}
}
