import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/payments/payments_page.dart';

import '../../helpers/pump.dart';

const _owner = 'maya@example.com';
const _key = 'sk_NEVERSHOWN1234567890abcd';
const _writes = [
  'payments.setSecretKey',
  'payments.testSecretKey',
  'payments.removeSecretKey',
  'payments.newWebhookSecret',
  'payments.setAppKey',
];

Future<Console> _open(
  WidgetTester tester, {
  String email = _owner,
  Map<String, Object? Function(Json)> handlers = const {},
  Size size = const Size(1366, 1600),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: '/payments',
  handlers: handlers,
  size: size,
);

int _writeCount(Console c) =>
    c.api.calls.where((x) => _writes.contains(x.action)).length;

bool _shows(WidgetTester tester, String text) =>
    find.textContaining(text, findRichText: true).evaluate().isNotEmpty;

void main() {
  testWidgets('nothing set up: says so and offers the first steps', (t) async {
    final c = await _open(t);
    expect(c.path, '/payments');
    expect(find.text('Not set up'), findsNWidgets(2));
    expect(find.text('Using the key built into the app'), findsNWidgets(2));
    expect(enabled(t, 'Create secret'), isTrue);
    expect(enabled(t, 'Add key'), isTrue);
    expect(button('Test key'), findsNothing);
    expect(
      find.text('https://example.com/functions/v1/revenuecat-webhook'),
      findsOneWidget,
    );
  });

  testWidgets('secret key: saved, then only its last four are shown', (
    t,
  ) async {
    final c = await _open(t);
    await tap(t, button('Add key'));
    await type(t, 'RevenueCat secret key', _key);
    await tap(t, button('Test and save key'));
    expect(c.api.calls.last.params['key'], _key);
    expect(_shows(t, '••••abcd'), isTrue);
    expect(_shows(t, _key), isFalse);
    expect(find.text('Working'), findsOneWidget);
    // The field starts empty the next time.
    await tap(t, button('Replace key'));
    expect(
      t.widget<EditableText>(field('RevenueCat secret key')).controller.text,
      '',
    );
    expect(
      t.widget<EditableText>(field('RevenueCat secret key')).obscureText,
      isTrue,
    );
  });

  testWidgets('secret key: the wrong kind never leaves the browser', (t) async {
    final c = await _open(t);
    await tap(t, button('Add key'));
    for (final bad in [
      '',
      'goog_abcdefghijklmnop',
      'sk_short',
      'sk_a b c d e f g h i',
    ]) {
      await type(t, 'RevenueCat secret key', bad);
      await tap(t, button('Test and save key'));
      expect(_shows(t, "doesn't look like a RevenueCat secret key"), isTrue);
    }
    expect(_writeCount(c), 0);
  });

  testWidgets('secret key: a refusal keeps the dialog, in the server words', (
    t,
  ) async {
    await _open(t);
    await tap(t, button('Add key'));
    await type(t, 'RevenueCat secret key', 'sk_bad_1234567890123');
    await tap(t, button('Test and save key'));
    expect(_shows(t, 'RevenueCat did not accept that key'), isTrue);
    expect(field('RevenueCat secret key'), findsOneWidget);
  });

  testWidgets('a message that repeats the key is not shown', (t) async {
    await _open(
      t,
      handlers: {
        'payments.setSecretKey': (p) =>
            throw const ApiFailure('invalid', 'Bad: $_key'),
      },
    );
    await tap(t, button('Add key'));
    await type(t, 'RevenueCat secret key', _key);
    await tap(t, button('Test and save key'));
    expect(find.text('Bad: $_key'), findsNothing);
  });

  testWidgets('remove asks first', (t) async {
    final c = await _open(t);
    await tap(t, button('Add key'));
    await type(t, 'RevenueCat secret key', _key);
    await tap(t, button('Test and save key'));
    await tap(t, button('Remove key'));
    await tap(t, button('Keep key'));
    expect(c.api.count('payments.removeSecretKey'), 0);
    await tap(t, button('Remove key').first);
    await tap(t, button('Remove key').last);
    expect(c.api.count('payments.removeSecretKey'), 1);
    expect(enabled(t, 'Add key'), isTrue);
  });

  testWidgets('webhook secret: shown once, must be confirmed, then gone', (
    t,
  ) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await _open(t);
    await tap(t, button('Create secret').first);
    await tap(t, button('Create secret').last);
    expect(find.textContaining('Bearer demo-only'), findsOneWidget);
    expect(enabled(t, 'Done'), isFalse);
    // Escape does not lose it.
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(find.textContaining('Bearer demo-only'), findsOneWidget);
    await tap(t, find.text('Copy'));
    expect(copied, startsWith('Bearer demo-only'));
    await tap(t, find.text("I've pasted it into RevenueCat"));
    await tap(t, button('Done'));
    expect(find.textContaining('Bearer demo-only'), findsNothing);
    expect(_shows(t, '••••demo'), isTrue);
    expect(find.text('Receiving'), findsOneWidget);
    expect(_shows(t, 'Test event'), isTrue);
    // Replacing warns first.
    await tap(t, button('Replace secret'));
    expect(_shows(t, 'stops working at once'), isTrue);
  });

  testWidgets('app key: validated, saved with its version, put back', (
    t,
  ) async {
    final c = await _open(t);
    await tap(t, button('Change Android key'));
    for (final bad in [_key, 'appl_abcdefghijklmnop', 'goog_x']) {
      await type(t, 'Android app key', bad);
      await tap(t, button('Check and save key'));
    }
    expect(_writeCount(c), 0);
    await type(t, 'Android app key', 'goog_abcdefghijklmnop');
    await tap(t, button('Check and save key'));
    expect(c.api.calls.last.params, {
      'store': 'google',
      'key': 'goog_abcdefghijklmnop',
      'version': 1,
    });
    expect(find.text('goog_abcdefghijklmnop'), findsOneWidget);
    await tap(t, button('Use built-in Android key'));
    await tap(t, button('Use built-in key'));
    expect(c.api.calls.last.params['key'], '');
    expect(c.api.calls.last.params['version'], 2);
    expect(find.text('Using the key built into the app'), findsNWidgets(2));
  });

  testWidgets('an Admin and a Viewer see it and can change nothing', (t) async {
    for (final (email, note) in [
      ('dana.okafor@example.com', PaymentsPage.ownerOnlyNote),
      ('priya.nair@example.com', AcPage.viewOnlyText),
    ]) {
      final c = await _open(t, email: email);
      expect(find.text(note), findsOneWidget);
      for (final b in t.widgetList<AcButton>(find.byType(AcButton))) {
        expect(b.onPressed, isNull, reason: '$email ${b.label}');
        expect(b.disabledReason, PaymentsPage.ownerOnly);
      }
      expect(_writeCount(c), 0);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a failed load offers a retry', (t) async {
    var fail = true;
    final c = await _open(
      t,
      handlers: {
        'payments.get': (p) =>
            fail ? throw const ApiFailure('server', '') : <String, Object?>{},
      },
    );
    fail = false;
    await tap(t, button('Try again'));
    expect(c.api.count('payments.get'), 2);
    expect(find.text('Webhook'), findsOneWidget);
  });

  testWidgets('a server-set secret and a failed test are described', (t) async {
    await _open(
      t,
      handlers: {
        'payments.get': (p) => <String, Object?>{
          'secret_key': {
            'source': 'console',
            'last4': 'wxyz',
            'test': {
              'ok': false,
              'at': '2026-11-20T00:00:00Z',
              'error_kind': 'rejected',
            },
          },
          'webhook': {
            'source': 'server',
            'url': 'https://x.example.com',
            'last_event': {
              'at': '2026-11-20T00:00:00Z',
              'type': 'RENEWAL',
              'outcome': 'failed',
            },
          },
          'app_keys': <String, Object?>{},
        },
      },
    );
    expect(find.text('Set on the server'), findsOneWidget);
    expect(find.text('Not accepted'), findsOneWidget);
    expect(find.text('Last event failed'), findsOneWidget);
  });

  testWidgets(
    'an event from before the secret was replaced is not "receiving"',
    (t) async {
      await _open(
        t,
        handlers: {
          'payments.get': (p) => <String, Object?>{
            'webhook': {
              'source': 'console',
              'last4': 'abcd',
              'updated_at': '2026-11-21T00:00:00Z',
              'url': 'https://x.example.com',
              'last_event': {
                'at': '2026-11-20T00:00:00Z',
                'type': 'RENEWAL',
                'outcome': 'applied',
              },
            },
          },
        },
      );
      expect(find.text('Waiting for an event'), findsOneWidget);
      expect(find.text('Receiving'), findsNothing);
    },
  );

  for (final size in const [Size(360, 800), Size(768, 1000), Size(1366, 900)]) {
    testWidgets('fits at ${size.width.toInt()} wide', (t) async {
      await _open(t, size: size);
      expect(t.takeException(), isNull);
    });
  }

  test('every event and outcome has words', () {
    expect(eventLabel('SOME_NEW_THING'), 'Some new thing');
    expect(eventLabel(''), 'Event');
    expect(outcomeLabel('brand_new'), 'Ignored: nothing to update.');
  });
}
