import 'dart:async';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/config.dart';
import '../platform/browser.dart' as browser;
import 'models.dart';

/// Everything the console does on the server goes through here: one call
/// per `admin-api` action.
///
/// ```dart
/// final data = await ref.read(adminApiProvider).call<Json>(
///   'users.get', {'id': id});
/// final user = UserDetail.fromJson(data);
/// ```
///
/// [call] returns the response's `data` (a JSON object or list) and throws
/// [ApiFailure] for every failure. Besides the contract's codes there are
/// two the console adds: `offline` (see [ApiFailure.notSent] for whether
/// the request left the browser) and `timeout` (no answer in time; for a
/// write, the outcome is unknown). Turn a failure into words with
/// `failureText`. Tests and the `FAKE_API` build replace this class with
/// `FakeAdminApi`.
abstract class AdminApi {
  Future<T> call<T>(String action, [Map<String, Object?> params = const {}]);
}

/// Sends one action and returns the decoded reply body.
typedef AdminSender =
    Future<Object?> Function(String action, Map<String, Object?> params);

/// Calls the deployed `admin-api` function with the signed-in person's
/// session.
class HttpAdminApi implements AdminApi {
  HttpAdminApi(SupabaseClient client)
    : _send = ((action, params) async {
        final res = await client.functions.invoke(
          ConsoleConfig.adminFunction,
          body: {'action': action, 'params': params},
        );
        return res.data;
      }),
      _online = browser.isOnline;

  /// For tests: [send] stands in for the network, [online] for the
  /// browser's "am I connected" answer.
  HttpAdminApi.withSender(AdminSender send, {bool Function()? online})
    : _send = send,
      _online = online ?? (() => true);

  final AdminSender _send;
  final bool Function() _online;

  /// How long to wait for an answer. Saving or testing a key waits on the
  /// AI provider as well, so those get longer.
  static Duration timeoutFor(String action) =>
      action == 'providers.setKey' || action == 'providers.test'
      ? const Duration(seconds: 60)
      : const Duration(seconds: 30);

  @override
  Future<T> call<T>(
    String action, [
    Map<String, Object?> params = const {},
  ]) async {
    // Known before anything is sent, so "nothing was changed" is true.
    if (!_online()) throw const ApiFailure.notSent();
    try {
      final body = await _send(action, params).timeout(timeoutFor(action));
      if (body is Map && body.containsKey('data')) return body['data'] as T;
      throw const ApiFailure('server', '');
    } on ApiFailure {
      rethrow;
    } on TimeoutException {
      throw const ApiFailure.timeout();
    } on FunctionsFetchException {
      throw const ApiFailure.offline();
    } on FunctionException catch (e) {
      throw _failureFrom(e.status, e.details);
    } on ClientException {
      throw const ApiFailure.offline();
    } catch (_) {
      throw const ApiFailure('server', '');
    }
  }

  static ApiFailure _failureFrom(int status, Object? details) {
    if (details is Map && details['error'] is Map) {
      return ApiFailure.fromJson(
        (details['error'] as Map).cast<String, Object?>(),
      );
    }
    if (status == 0) return const ApiFailure.offline();
    return ApiFailure(switch (status) {
      401 => 'unauthenticated',
      403 => 'forbidden',
      404 => 'not_found',
      409 => 'conflict',
      429 => 'rate_limited',
      _ => 'server',
    }, status >= 500 || status < 400 ? '' : 'Something went wrong.');
  }
}
