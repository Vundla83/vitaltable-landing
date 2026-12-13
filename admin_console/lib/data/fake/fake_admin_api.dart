import 'dart:async';
import 'dart:convert';

import '../admin_api.dart';
import '../models.dart';

/// Answers one action. Returns the response's `data` (anything JSON can
/// hold) or throws [ApiFailure]. May be async.
typedef FakeHandler = FutureOr<Object?> Function(Map<String, Object?> params);

/// An [AdminApi] answered by plain functions, for tests and the `FAKE_API`
/// build.
///
/// ```dart
/// final api = FakeAdminApi({
///   'users.get': (p) => {'id': p['id'], 'email': 'jo@example.com'},
///   'users.grant': (p) => throw const ApiFailure('forbidden', 'No.'),
/// });
/// // ProviderScope(overrides: [adminApiProvider.overrideWithValue(api)])
/// expect(api.calls.single.action, 'users.get');
/// ```
///
/// Whatever a handler returns is passed through JSON, as a real response
/// would be, so a test cannot rely on a value the server could not send.
/// An action with no handler fails with code `server`.
class FakeAdminApi implements AdminApi {
  FakeAdminApi([Map<String, FakeHandler> handlers = const {}])
    : handlers = {...handlers};

  /// Replace or add handlers at any time.
  final Map<String, FakeHandler> handlers;

  /// Every call made, oldest first.
  final List<({String action, Map<String, Object?> params})> calls = [];

  /// When set, every call waits for this before answering (loading states).
  Future<void>? hold;

  /// How many times [action] has been called.
  int count(String action) => calls.where((c) => c.action == action).length;

  @override
  Future<T> call<T>(
    String action, [
    Map<String, Object?> params = const {},
  ]) async {
    calls.add((action: action, params: params));
    final wait = hold;
    if (wait != null) await wait;
    final handler = handlers[action];
    if (handler == null) {
      throw ApiFailure('server', 'No fake handler for "$action".');
    }
    final data = await handler(params);
    return jsonDecode(jsonEncode(data)) as T;
  }
}
