import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/app/idle.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/data/session.dart';
import 'package:vt_admin/features/auth/sign_in_screen.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../helpers/pump.dart';

const _idle = Duration(minutes: 30);

/// A browser whose storage is blocked: every read and write throws.
class _BrokenStore implements ActivityStore {
  @override
  DateTime? read() => throw StateError('storage is blocked');

  @override
  void write(DateTime at) => throw StateError('storage is blocked');
}

void main() {
  group('at start-up, before the stored session is used', () {
    final now = DateTime.utc(2026, 11, 23, 12);

    test('recent activity: the session is kept', () {
      final store = MemoryActivityStore()
        ..write(now.subtract(const Duration(minutes: 29)));
      expect(storedSessionIsStale(store, now, _idle), isFalse);
    });

    test('the tab was closed for longer than the limit: not kept', () {
      final store = MemoryActivityStore()
        ..write(now.subtract(const Duration(minutes: 31)));
      expect(storedSessionIsStale(store, now, _idle), isTrue);
    });

    test('no record at all: not kept (sign in again)', () {
      expect(storedSessionIsStale(MemoryActivityStore(), now, _idle), isTrue);
    });

    test('a clock that went backwards does not keep a session alive', () {
      final store = MemoryActivityStore()
        ..write(now.add(const Duration(hours: 5)));
      expect(storedSessionIsStale(store, now, _idle), isTrue);
    });

    test('blocked storage: no crash, and the answer is the safe one', () {
      expect(storedSessionIsStale(_BrokenStore(), now, _idle), isTrue);
    });
  });

  test('the browser store keeps the time in localStorage and survives '
      'rubbish', () {
    browser.storageClear();
    final store = BrowserActivityStore();
    expect(store.read(), isNull);
    final at = DateTime.utc(2026, 11, 23, 9, 30);
    store.write(at);
    expect(store.read(), at);
    expect(BrowserActivityStore().read(), at);
    browser.storageWrite(BrowserActivityStore.key, 'not a number');
    expect(store.read(), isNull);
    browser.storageClear();
  });

  group('while the console is open', () {
    testWidgets('activity is recorded for other tabs, at most every 15 s', (
      tester,
    ) async {
      final store = MemoryActivityStore();
      await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        idle: _idle,
        overrides: [activityStoreProvider.overrideWithValue(store)],
      );
      final started = store.read();
      expect(started, isNotNull);
      final writes = store.writes;

      await tester.pump(const Duration(seconds: 5));
      await tester.tapAt(const Offset(1360, 890));
      await tester.pump(const Duration(seconds: 5));
      await tester.tapAt(const Offset(1360, 890));
      expect(store.writes, writes, reason: 'throttled');

      await tester.pump(const Duration(seconds: 10));
      await tester.tapAt(const Offset(1360, 890));
      expect(store.writes, writes + 1);
      expect(store.read()!.isAfter(started!), isTrue);
    });

    testWidgets('activity in another tab keeps this idle tab signed in', (
      tester,
    ) async {
      final store = MemoryActivityStore();
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        idle: _idle,
        overrides: [activityStoreProvider.overrideWithValue(store)],
      );
      // Nothing happens here for 25 minutes; the person is busy in a
      // second tab, which records its activity in the shared store.
      await tester.pump(const Duration(minutes: 25));
      store.write(clock.now());
      await tester.pump(const Duration(minutes: 10));
      expect(c.auth.signedIn, isTrue, reason: '35 min here, 10 min there');

      // Both tabs idle now: signed out 30 minutes after the last activity
      // anywhere.
      await tester.pump(const Duration(minutes: 21));
      await settle(tester);
      expect(c.auth.signedIn, isFalse);
      expect(c.path, '/sign-in');
      expect(
        find.text(SignInScreen.notices[SignInNotice.idle]!),
        findsOneWidget,
      );
    });

    testWidgets('blocked storage: still signs out on this tab\'s own clock, '
        'and nobody is locked out', (tester) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        idle: _idle,
        overrides: [activityStoreProvider.overrideWithValue(_BrokenStore())],
      );
      expect(c.path, '/overview');
      await tester.pump(const Duration(minutes: 20));
      await tester.tapAt(const Offset(1360, 890));
      await tester.pump(const Duration(minutes: 20));
      expect(c.auth.signedIn, isTrue);
      await tester.pump(const Duration(minutes: 11));
      await settle(tester);
      expect(c.auth.signedIn, isFalse);
      expect(tester.takeException(), isNull);

      // Signing back in works as usual.
      await type(tester, 'Email address', 'maya@example.com');
      await type(tester, 'Password', 'four unrelated words here');
      await tap(tester, button('Sign in'));
      await type(tester, 'Code from your authenticator app', '123456');
      expect(c.path, '/overview');
    });
  });

  testWidgets('a session found stale at start-up is announced on sign-in, and '
      'the page asked for is remembered', (tester) async {
    final c = await pumpConsole(
      tester,
      at: '/activity',
      overrides: [startedStaleProvider.overrideWithValue(true)],
    );
    expect(c.path, '/sign-in');
    expect(find.text(SignInScreen.notices[SignInNotice.idle]!), findsOneWidget);
    await type(tester, 'Email address', 'maya@example.com');
    await type(tester, 'Password', 'four unrelated words here');
    await tap(tester, button('Sign in'));
    await type(tester, 'Code from your authenticator app', '123456');
    expect(c.path, '/activity');
  });
}
