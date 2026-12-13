import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vt_admin/data/admin_api.dart';
import 'package:vt_admin/data/failure_copy.dart';
import 'package:vt_admin/data/models.dart';

Matcher _fails(String code) =>
    throwsA(isA<ApiFailure>().having((e) => e.code, 'code', code));

void main() {
  group('HttpAdminApi', () {
    test('returns the data of a good reply', () async {
      final api = HttpAdminApi.withSender(
        (action, params) async => {
          'data': {'action': action, 'id': params['id']},
        },
      );
      expect(await api.call<Json>('users.get', {'id': 'u1'}), {
        'action': 'users.get',
        'id': 'u1',
      });
    });

    test('gives up after 30 seconds with its own code', () {
      fakeAsync((async) {
        final api = HttpAdminApi.withSender(
          (action, params) => Completer<Object?>().future,
        );
        Object? error;
        api.call<Json>('settings.save').catchError((Object e) {
          error = e;
          return <String, Object?>{};
        });
        async.elapse(const Duration(seconds: 29));
        expect(error, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(error, isA<ApiFailure>());
        expect((error! as ApiFailure).code, 'timeout');
      });
    });

    test('key tests get 60 seconds', () {
      expect(
        HttpAdminApi.timeoutFor('providers.setKey'),
        const Duration(seconds: 60),
      );
      expect(
        HttpAdminApi.timeoutFor('providers.test'),
        const Duration(seconds: 60),
      );
      expect(
        HttpAdminApi.timeoutFor('users.list'),
        const Duration(seconds: 30),
      );
      fakeAsync((async) {
        final api = HttpAdminApi.withSender(
          (action, params) => Completer<Object?>().future,
        );
        Object? error;
        api.call<Json>('providers.setKey').catchError((Object e) {
          error = e;
          return <String, Object?>{};
        });
        async.elapse(const Duration(seconds: 59));
        expect(error, isNull);
        async.elapse(const Duration(seconds: 2));
        expect((error! as ApiFailure).code, 'timeout');
      });
    });

    test('offline before sending: nothing is sent, and it says so', () async {
      var sent = 0;
      final api = HttpAdminApi.withSender((action, params) async {
        sent++;
        return {'data': null};
      }, online: () => false);
      try {
        await api.call<Object?>('users.delete', {'id': 'u1'});
        fail('expected a failure');
      } on ApiFailure catch (e) {
        expect(e.isOffline, isTrue);
        expect(e.notSent, isTrue);
      }
      expect(sent, 0);
    });

    test('a connection that drops mid-request is offline, outcome unknown', () {
      final api = HttpAdminApi.withSender(
        (action, params) async => throw const FunctionsFetchException(),
      );
      expect(
        api.call<Object?>('users.delete'),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.isOffline, 'offline', isTrue)
              .having((e) => e.notSent, 'notSent', isFalse),
        ),
      );
    });

    test('the server error body becomes the failure, details included', () {
      final api = HttpAdminApi.withSender(
        (action, params) async => throw const FunctionException(
          status: 500,
          details: {
            'error': {
              'code': 'server',
              'message': 'The login was removed but some data is left.',
              'details': {'partial': true},
            },
          },
        ),
      );
      expect(
        api.call<Object?>('users.delete'),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.code, 'code', 'server')
              .having(
                (e) => e.message,
                'message',
                'The login was removed but some data is left.',
              )
              .having((e) => e.partial, 'partial', isTrue),
        ),
      );
    });

    test('a status with no error body maps to a contract code', () {
      for (final (status, code) in [
        (401, 'unauthenticated'),
        (403, 'forbidden'),
        (404, 'not_found'),
        (409, 'conflict'),
        (429, 'rate_limited'),
        (500, 'server'),
      ]) {
        final api = HttpAdminApi.withSender(
          (action, params) async => throw FunctionException(status: status),
        );
        expect(api.call<Object?>('me.get'), _fails(code), reason: '$status');
      }
    });

    test('a reply with no data is a server failure', () {
      final api = HttpAdminApi.withSender((action, params) async => 'oops');
      expect(api.call<Object?>('me.get'), _fails('server'));
    });
  });

  group('failureText', () {
    const what = "We couldn't delete the account.";

    test('known not to have been sent: nothing was changed', () {
      expect(
        failureText(const ApiFailure.notSent(), what),
        "$what Nothing was changed. You're offline. Reconnect and try again.",
      );
    });

    test('unreachable: no claim about what was changed', () {
      final text = failureText(const ApiFailure.offline(), what);
      expect(text, startsWith(what));
      expect(text, isNot(contains('Nothing was changed')));
      expect(text, contains("can't tell whether it went through"));
    });

    test('timed out: the outcome is unknown', () {
      final text = failureText(const ApiFailure.timeout(), what);
      expect(text, isNot(contains('Nothing was changed')));
      expect(text, contains("can't tell whether it went through"));
    });

    test("code server: the server's own message is shown", () {
      expect(
        failureText(
          const ApiFailure('server', 'The login was removed but data is left.'),
          what,
        ),
        'The login was removed but data is left.',
      );
    });

    test('code server with no message: a plain fallback, no false claim', () {
      final text = failureText(const ApiFailure('server', ''), what);
      expect(text, startsWith(what));
      expect(text, isNot(contains('Nothing was changed')));
    });

    test('too many tries', () {
      expect(
        failureText(const ApiFailure('rate_limited', ''), what),
        contains('Too many tries'),
      );
    });

    test('for a read, unreachable is just unreachable', () {
      final text = failureText(
        const ApiFailure.offline(),
        "We couldn't load the list.",
        write: false,
      );
      expect(text, isNot(contains('went through')));
      expect(text, contains('Check your connection'));
    });

    test('which failures call for a reload instead of a retry', () {
      expect(failureNeedsReload(const ApiFailure.timeout()), isTrue);
      expect(
        failureNeedsReload(
          const ApiFailure('server', 'Half done.', {'partial': true}),
        ),
        isTrue,
      );
      expect(failureNeedsReload(const ApiFailure.offline()), isTrue);
      expect(failureNeedsReload(const ApiFailure.notSent()), isFalse);
      expect(failureNeedsReload(const ApiFailure('server', 'x')), isFalse);
    });
  });
}
