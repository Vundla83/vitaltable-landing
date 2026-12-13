import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/app/router.dart';
import 'package:vt_admin/data/session.dart';

const _appPaths = [
  '/overview',
  '/analytics',
  '/health',
  '/users',
  '/users/usr_1',
  '/provider',
  '/payments',
  '/settings',
  '/admins',
  '/activity',
  '/account',
  '/no-such-page',
];

void main() {
  group('no session', () {
    const g = Gate();

    test('every console page goes to sign-in', () {
      for (final p in _appPaths) {
        expect(redirectFor(g, p), '/sign-in', reason: p);
      }
      expect(redirectFor(g, '/'), '/sign-in');
    });

    test('the signed-out screens stay put', () {
      for (final p in [
        '/sign-in',
        '/forgot',
        '/forgot/sent',
        '/link-expired',
      ]) {
        expect(redirectFor(g, p), isNull, reason: p);
      }
    });

    test('screens that need a session go back to sign-in', () {
      for (final p in [
        '/code',
        '/recovery',
        '/setup',
        '/setup/codes',
        '/no-access',
      ]) {
        expect(redirectFor(g, p), '/sign-in', reason: p);
      }
    });

    test('a password screen with no session means the link is dead', () {
      expect(redirectFor(g, '/set-password'), '/link-expired');
      expect(redirectFor(g, '/welcome'), '/link-expired');
    });
  });

  test('a dead email link wins over everything, signed in or not', () {
    for (final g in const [
      Gate(link: LinkKind.expired),
      Gate(
        signedIn: true,
        meStatus: MeStatus.ready,
        hasFactor: true,
        aal2: true,
        link: LinkKind.expired,
      ),
    ]) {
      expect(redirectFor(g, '/overview'), '/link-expired');
      expect(redirectFor(g, '/set-password'), '/link-expired');
      expect(redirectFor(g, '/link-expired'), isNull);
    }
  });

  test('while the admin record is loading or failed, nothing moves', () {
    for (final status in [MeStatus.none, MeStatus.loading, MeStatus.failed]) {
      final g = Gate(signedIn: true, meStatus: status);
      for (final p in [..._appPaths, '/sign-in', '/code']) {
        expect(redirectFor(g, p), isNull, reason: '$status $p');
      }
    }
  });

  test('signed in but not an admin: no access, whatever else is true', () {
    for (final g in const [
      Gate(signedIn: true, meStatus: MeStatus.notAdmin),
      Gate(
        signedIn: true,
        meStatus: MeStatus.notAdmin,
        hasFactor: true,
        aal2: true,
      ),
      Gate(
        signedIn: true,
        meStatus: MeStatus.notAdmin,
        link: LinkKind.recovery,
      ),
    ]) {
      for (final p in [..._appPaths, '/sign-in', '/code', '/setup']) {
        expect(redirectFor(g, p), '/no-access', reason: p);
      }
      expect(redirectFor(g, '/no-access'), isNull);
    }
  });

  test('a reset link holds the person on Set a new password', () {
    const g = Gate(
      signedIn: true,
      meStatus: MeStatus.ready,
      hasFactor: true,
      link: LinkKind.recovery,
    );
    expect(redirectFor(g, '/set-password'), isNull);
    for (final p in [..._appPaths, '/code', '/sign-in']) {
      expect(redirectFor(g, p), '/set-password', reason: p);
    }
  });

  test('an invite link holds the person on Welcome', () {
    const g = Gate(
      signedIn: true,
      meStatus: MeStatus.ready,
      invited: true,
      link: LinkKind.invite,
    );
    expect(redirectFor(g, '/welcome'), isNull);
    for (final p in [..._appPaths, '/setup', '/sign-in']) {
      expect(redirectFor(g, p), '/welcome', reason: p);
    }
  });

  group('admin without an authenticator', () {
    const invited = Gate(
      signedIn: true,
      meStatus: MeStatus.ready,
      invited: true,
    );
    const afterRecovery = Gate(signedIn: true, meStatus: MeStatus.ready);

    test('is sent to set-up from everywhere: it cannot be skipped', () {
      for (final g in [invited, afterRecovery]) {
        for (final p in [
          ..._appPaths,
          '/sign-in',
          '/code',
          '/recovery',
          '/setup/codes',
          '/no-access',
          '/',
        ]) {
          expect(redirectFor(g, p), '/setup', reason: p);
        }
        expect(redirectFor(g, '/setup'), isNull);
      }
    });
  });

  group('authenticator set, session not yet through two-step', () {
    const g = Gate(signedIn: true, meStatus: MeStatus.ready, hasFactor: true);

    test('console pages and other screens go to the code screen', () {
      for (final p in [..._appPaths, '/sign-in', '/setup', '/setup/codes']) {
        expect(redirectFor(g, p), '/code', reason: p);
      }
    });

    test('the code and recovery screens stay put', () {
      expect(redirectFor(g, '/code'), isNull);
      expect(redirectFor(g, '/recovery'), isNull);
    });
  });

  group('recovery codes still to be saved', () {
    test('codes in hand: held on the codes screen', () {
      const g = Gate(
        signedIn: true,
        meStatus: MeStatus.ready,
        hasFactor: true,
        aal2: true,
        codesPending: true,
      );
      for (final p in [..._appPaths, '/setup', '/sign-in']) {
        expect(redirectFor(g, p), '/setup/codes', reason: p);
      }
      expect(redirectFor(g, '/setup/codes'), isNull);
    });

    test('through two-step but set-up never finished: codes screen', () {
      const g = Gate(
        signedIn: true,
        meStatus: MeStatus.ready,
        invited: true,
        hasFactor: true,
        aal2: true,
      );
      expect(redirectFor(g, '/overview'), '/setup/codes');
    });
  });

  group('the server says two-step is off (reset, or a recovery code used)', () {
    test('a session that passed two-step earlier is sent to set-up', () {
      const g = Gate(
        signedIn: true,
        meStatus: MeStatus.ready,
        aal2: true,
        twoStepOff: true,
      );
      for (final p in [..._appPaths, '/code', '/sign-in']) {
        expect(redirectFor(g, p), '/setup', reason: p);
      }
    });

    test('once a new authenticator is confirmed, set-up is finished', () {
      const g = Gate(
        signedIn: true,
        meStatus: MeStatus.ready,
        hasFactor: true,
        aal2: true,
        twoStepOff: true,
      );
      expect(redirectFor(g, '/setup'), '/setup/codes');
      expect(redirectFor(g, '/overview'), '/setup/codes');
    });
  });

  group('fully signed in', () {
    const g = Gate(
      signedIn: true,
      meStatus: MeStatus.ready,
      hasFactor: true,
      aal2: true,
    );

    test('every console page, known or not, stays put', () {
      for (final p in _appPaths) {
        expect(redirectFor(g, p), isNull, reason: p);
      }
    });

    test('signed-out screens go to Overview', () {
      for (final p in [...Routes.gates, '/']) {
        expect(redirectFor(g, p), '/overview', reason: p);
      }
    });

    test('or to the remembered page', () {
      expect(redirectFor(g, '/code', home: '/users/usr_1'), '/users/usr_1');
    });
  });
}
