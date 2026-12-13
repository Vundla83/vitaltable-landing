import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/provider/provider_page.dart';

import '../../helpers/pump.dart';
import 'support.dart';

void main() {
  group('page states', () {
    testWidgets('normal: spend, who writes plans, list and detail', (
      tester,
    ) async {
      final c = await pumpProvider(tester);
      expect(find.text('AI provider'), findsWidgets);
      expect(c.api.count('providers.get'), 1);

      // Month-to-date spend.
      expect(textHas(r'$7.96'), findsOneWidget);
      expect(textHas(r'against your $15.00 warning level'), findsOneWidget);
      expect(find.text('Under your warning level'), findsOneWidget);
      expect(textHas(r'At this pace, about $10.38 by the end'), findsOneWidget);
      expect(find.text(r'$1.84'), findsOneWidget);
      expect(find.text(r'$6.12'), findsOneWidget);
      expect(find.text('Change it in App settings'), findsOneWidget);

      // Who writes plans.
      expect(find.text('Plans are written by'), findsOneWidget);
      expect(textHas('Model: Gemini 2.5 Flash-Lite.'), findsOneWidget);
      expect(find.text('If Gemini fails, use'), findsOneWidget);

      // The list, and the active provider in the detail panel.
      for (final id in ['claude', 'gemini', 'openai', 'cloudflare']) {
        expect(providerItem(id), findsOneWidget);
      }
      expect(find.text('By Google'), findsOneWidget);
      expect(textHas('Key saved, ends in ••••7Q2m'), findsOneWidget);
      expect(find.text('Updated 9 days ago by Dana Okafor'), findsOneWidget);
      expect(
        find.text('Passed. Gemini replied in 1.9 seconds.'),
        findsOneWidget,
      );
      expect(find.text(r'About $0.0014 a plan'), findsOneWidget);
      expectLast(c, 'providers.usage', {'id': 'gemini', 'period': 'today'});
      expect(writes(c), 0);
    });

    testWidgets('status pills say each provider\'s state', (tester) async {
      await pumpProvider(
        tester,
        state: providersState(
          providers: [
            provider('claude', fallback: true),
            provider('gemini', active: true),
            provider('openai', last4: null),
            provider('cloudflare', testOk: false),
          ],
        ),
      );
      Finder pill(String id, String text) =>
          find.descendant(of: providerItem(id), matching: find.text(text));
      expect(pill('gemini', 'Active'), findsOneWidget);
      expect(pill('claude', 'Fallback'), findsOneWidget);
      expect(pill('openai', 'No key saved'), findsOneWidget);
      expect(pill('cloudflare', 'Key failed its test'), findsOneWidget);
    });

    testWidgets('Ready, not tested, and an active provider that is failing', (
      tester,
    ) async {
      await pumpProvider(
        tester,
        state: providersState(
          providers: [
            provider('claude'),
            provider('gemini', active: true, testOk: false),
            provider('openai', testOk: null),
            provider('cloudflare', fallback: true, testOk: false),
          ],
        ),
      );
      Finder pill(String id, String text) =>
          find.descendant(of: providerItem(id), matching: find.text(text));
      expect(pill('claude', 'Ready'), findsOneWidget);
      expect(pill('gemini', 'Active, but failing'), findsOneWidget);
      expect(pill('openai', 'Not tested yet'), findsOneWidget);
      expect(pill('cloudflare', 'Fallback, key failing'), findsOneWidget);
    });

    testWidgets('loading shows the skeleton', (tester) async {
      final gate = Completer<void>();
      final c = await pumpConsole(tester, auth: signedInAs(owner));
      c.api.hold = gate.future;
      c.router.go('/provider');
      await settle(tester);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.text('Plans are written by'), findsNothing);
      c.api.hold = null;
      gate.complete();
      await settle(tester);
      expect(find.text('Plans are written by'), findsOneWidget);
    });

    testWidgets('a failed load offers Try again', (tester) async {
      final c = await pumpProvider(
        tester,
        handlers: {'providers.get': (p) => throw const ApiFailure.notSent()},
      );
      expect(find.text(AcPageState.errorTitle), findsOneWidget);
      c.api.handlers['providers.get'] = (p) => providersState();
      await tap(tester, button('Try again'));
      expect(find.text('Plans are written by'), findsOneWidget);
      expect(c.api.count('providers.get'), 2);
    });

    testWidgets('no providers at all is an empty state', (tester) async {
      await pumpProvider(tester, state: providersState(providers: []));
      expect(find.text('No AI providers are set up'), findsOneWidget);
    });

    testWidgets('mfa_required re-checks the session', (tester) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.get': (p) =>
              throw const ApiFailure('mfa_required', 'Finish two-step.'),
        },
      );
      expect(c.auth.calls, contains('refresh'));
    });

    testWidgets('spend past the warning level is flagged', (tester) async {
      final c = await pumpProvider(tester, state: providersState(spend: 16.4));
      expect(find.text('Past your warning level'), findsOneWidget);
      expect(c.container.read(navAttentionProvider)['/provider'], 'warn');
    });
  });

  group('plan creation banner', () {
    testWidgets('down, from the server\'s own answer', (tester) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'health.get': (p) => {
            'status': planStatus(
              'down',
              headline: 'Plans are failing',
              detail: 'Nobody can create a plan right now.',
            ),
          },
        },
      );
      expect(textHas('Plans are failing.'), findsOneWidget);
      expect(textHas('Nobody can create a plan right now.'), findsOneWidget);
      expect(c.container.read(navAttentionProvider)['/provider'], 'bad');
    });

    testWidgets('a fallback that cannot take over', (tester) async {
      await pumpProvider(
        tester,
        state: providersState(
          providers: [
            provider('claude', fallback: true, testOk: false),
            provider('gemini', active: true),
            provider('openai', last4: null),
            provider('cloudflare'),
          ],
        ),
      );
      expect(
        textHas('Plans are working, but the fallback is not.'),
        findsOneWidget,
      );
      expect(
        textHas("Claude can't take over right now. If Gemini fails"),
        findsOneWidget,
      );
    });

    testWidgets('nothing when all is well', (tester) async {
      final c = await pumpProvider(tester);
      expect(textHas('Plans are being created normally'), findsNothing);
      expect(c.container.read(navAttentionProvider)['/provider'], isNull);
    });
  });

  group('selection', () {
    testWidgets('?sel= chooses the provider shown', (tester) async {
      final c = await pumpProvider(tester, at: '/provider?sel=cloudflare');
      expect(find.text('By Cloudflare'), findsOneWidget);
      expect(find.text("Today's free allowance"), findsOneWidget);
      expectLast(c, 'providers.usage', {'id': 'cloudflare', 'period': 'today'});
    });

    testWidgets('an unknown ?sel= falls back to the active one', (
      tester,
    ) async {
      await pumpProvider(tester, at: '/provider?sel=nope');
      expect(find.text('By Google'), findsOneWidget);
    });

    testWidgets('picking one updates the address and loads its usage', (
      tester,
    ) async {
      final c = await pumpProvider(tester);
      await selectProvider(tester, 'openai');
      expect(location(c), '/provider?sel=openai');
      expect(find.text('By OpenAI'), findsOneWidget);
      expect(find.text('No key saved'), findsWidgets);
      expect(
        find.text('Save a key before this provider can be used.'),
        findsOneWidget,
      );
      expectLast(c, 'providers.usage', {'id': 'openai', 'period': 'today'});
      expect(c.api.count('providers.get'), 1);
    });

    testWidgets('an address change from elsewhere is followed', (tester) async {
      final c = await pumpProvider(tester);
      c.router.go('/provider?sel=claude');
      await settle(tester);
      expect(find.text('By Anthropic'), findsOneWidget);
      expectLast(c, 'providers.usage', {'id': 'claude', 'period': 'today'});
    });
  });

  group('API key', () {
    testWidgets('the field hides what is typed and is not offered back', (
      tester,
    ) async {
      await pumpProvider(tester, at: '/provider?sel=openai');
      await tap(tester, button('Add a key'));
      final f = tester.widget<TextField>(keyField());
      expect(f.obscureText, isTrue);
      expect(f.autofillHints ?? const <String>[], isEmpty);
      expect(f.enableSuggestions, isFalse);
      expect(f.autocorrect, isFalse);
      expect(f.restorationId, isNull);
      expect(find.text('OpenAI key'), findsOneWidget);
      expect(
        find.text(
          'We test the key first. It is only saved if the test passes.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('too short, or with a space, is refused before sending', (
      tester,
    ) async {
      final c = await pumpProvider(tester, at: '/provider?sel=openai');
      await tap(tester, button('Add a key'));
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.keyTooShort), findsOneWidget);
      await typeKey(tester, 'short-key-15chr');
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.keyTooShort), findsOneWidget);
      await typeKey(tester, 'a key with spaces in it 123');
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.keyNotWhole), findsOneWidget);
      expect(c.api.count('providers.setKey'), 0);
    });

    testWidgets('16 characters is long enough, as on the server', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=openai',
        handlers: {
          'providers.setKey': (p) => provider('openai', last4: '3456'),
        },
      );
      await tap(tester, button('Add a key'));
      await typeKey(tester, '  abcdefghij123456  ');
      await tap(tester, button('Test and save key'));
      expectLast(c, 'providers.setKey', {
        'id': 'openai',
        'key': 'abcdefghij123456',
      });
    });

    testWidgets('saved: editor closes, key is forgotten, snackbar shows', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.setKey': (p) =>
              provider('gemini', active: true, last4: 'wxyz'),
        },
      );
      await tap(tester, button('Replace key'));
      expect(find.text('New Gemini key'), findsOneWidget);
      expect(
        find.text(
          "We test the key first. If it doesn't work, the old key stays in "
          'place.',
        ),
        findsOneWidget,
      );
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));

      expectLast(c, 'providers.setKey', {'id': 'gemini', 'key': goodKey});
      expect(keyField(), findsNothing);
      expect(
        find.text('Gemini key saved. It passed its test.'),
        findsOneWidget,
      );
      expect(textHas('Key saved, ends in ••••wxyz'), findsOneWidget);
      // Nothing on screen, in any field or in the address holds the key.
      expect(allText(tester), isNot(contains(goodKey)));
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .where((e) => e.controller.text.contains(goodKey)),
        isEmpty,
      );
      expect(location(c), isNot(contains(goodKey)));

      // Opening the editor again starts empty.
      await tap(tester, button('Replace key'));
      expect(tester.widget<TextField>(keyField()).controller!.text, isEmpty);
    });

    testWidgets('rejected: not saved, the old key is still in place', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.setKey': (p) => throw const ApiFailure(
            'provider_rejected',
            'Gemini did not accept that key.',
          ),
        },
      );
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));
      expect(
        find.text(
          "Gemini did not accept this key, so it wasn't saved. Check you "
          'copied all of it. The old key is still in place.',
        ),
        findsOneWidget,
      );
      expect(keyField(), findsOneWidget);
      expect(enabled(tester, 'Test and save key'), isTrue);
      expect(allText(tester), isNot(contains(goodKey)));
      expect(c.api.count('providers.setKey'), 1);
    });

    testWidgets('rejected with no earlier key', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=openai',
        handlers: {
          'providers.setKey': (p) =>
              throw const ApiFailure('provider_rejected', 'No.'),
        },
      );
      await tap(tester, button('Add a key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));
      expect(
        find.text(
          "OpenAI did not accept this key, so it wasn't saved. Check you "
          'copied all of it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('unreachable is a different message, and can be retried', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.setKey': (p) =>
              throw const ApiFailure('provider_unreachable', 'No route.'),
        },
      );
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));
      expect(
        find.text(
          "We couldn't reach Gemini to test this key, so it wasn't saved. "
          'That is a connection problem, not a problem with the key. Try '
          'again.',
        ),
        findsOneWidget,
      );
      // What was typed is kept for the retry.
      expect(tester.widget<TextField>(keyField()).controller!.text, goodKey);
      c.api.handlers['providers.setKey'] = (p) =>
          provider('gemini', active: true, last4: 'wxyz');
      await tap(tester, button('Test and save key'));
      expect(keyField(), findsNothing);
      expect(c.api.count('providers.setKey'), 2);
    });

    testWidgets('any other failure never repeats the key', (tester) async {
      await pumpProvider(
        tester,
        handlers: {
          'providers.setKey': (p) =>
              throw ApiFailure('invalid', 'Bad value: ${p['key']}'),
        },
      );
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.keySaveFailed), findsOneWidget);
      expect(allText(tester), isNot(contains(goodKey)));
    });

    testWidgets('the server\'s own refusal is shown in its words', (
      tester,
    ) async {
      await pumpProvider(
        tester,
        handlers: {
          'providers.setKey': (p) => throw const ApiFailure(
            'invalid',
            "That doesn't look like a full key. Paste the whole key, with "
                'no spaces.',
          ),
        },
      );
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.keyNotWhole), findsOneWidget);
    });

    testWidgets('Cancel forgets what was typed', (tester) async {
      final c = await pumpProvider(tester);
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Cancel'));
      expect(keyField(), findsNothing);
      await tap(tester, button('Replace key'));
      expect(tester.widget<TextField>(keyField()).controller!.text, isEmpty);
      expect(c.api.count('providers.setKey'), 0);
    });

    testWidgets('picking another provider closes and clears the editor', (
      tester,
    ) async {
      await pumpProvider(tester);
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      await selectProvider(tester, 'claude');
      expect(keyField(), findsNothing);
      await selectProvider(tester, 'gemini');
      expect(keyField(), findsNothing);
      await tap(tester, button('Replace key'));
      expect(tester.widget<TextField>(keyField()).controller!.text, isEmpty);
    });

    testWidgets('leaving the page drops the key', (tester) async {
      final c = await pumpProvider(tester);
      await tap(tester, button('Replace key'));
      await typeKey(tester, goodKey);
      final controller = tester.widget<TextField>(keyField()).controller!;
      c.router.go('/account');
      await settle(tester);
      expect(location(c), '/account');
      // The controller was emptied before it was thrown away.
      expect(controller.value.text, isEmpty);
      c.router.go('/provider');
      await settle(tester);
      expect(keyField(), findsNothing);
    });

    testWidgets('Cloudflare also needs the account ID', (tester) async {
      final c = await pumpProvider(
        tester,
        state: providersState(
          providers: [
            provider('claude', fallback: true),
            provider('gemini', active: true),
            provider('openai', last4: null),
            provider('cloudflare', last4: null),
          ],
        ),
        at: '/provider?sel=cloudflare',
        handlers: {
          'providers.setKey': (p) => provider('cloudflare', last4: 'wxyz'),
        },
      );
      expect(textHas('Cloudflare account ID:'), findsNothing);
      await tap(tester, button('Add a key'));
      await typeKey(tester, goodKey);
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.accountMissing), findsOneWidget);
      await type(tester, 'Cloudflare account ID', 'not-an-account');
      await tap(tester, button('Test and save key'));
      expect(find.text(ProviderPage.accountWrong), findsOneWidget);
      expect(c.api.count('providers.setKey'), 0);

      await type(tester, 'Cloudflare account ID', accountId);
      await tap(tester, button('Test and save key'));
      expectLast(c, 'providers.setKey', {
        'id': 'cloudflare',
        'key': goodKey,
        'account_id': accountId,
      });
      // Not a secret: shown once saved.
      expect(textHas('Cloudflare account ID: $accountId'), findsOneWidget);
    });

    testWidgets('replacing a Cloudflare key starts from the saved account', (
      tester,
    ) async {
      await pumpProvider(tester, at: '/provider?sel=cloudflare');
      await tap(tester, button('Replace key'));
      expect(
        tester
            .widget<EditableText>(field('Cloudflare account ID'))
            .controller
            .text,
        accountId,
      );
    });
  });

  group('remove key', () {
    testWidgets('not offered for the active provider', (tester) async {
      await pumpProvider(tester);
      expect(button('Replace key'), findsOneWidget);
      expect(button('Remove'), findsNothing);
    });

    testWidgets('asks first, then removes', (tester) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.removeKey': (p) => providersState(
            providers: [
              provider('claude', last4: null),
              provider('gemini', active: true),
              provider('openai', last4: null),
              provider('cloudflare'),
            ],
          ),
        },
      );
      await tap(tester, button('Remove'));
      expect(find.text('Remove the Claude key?'), findsOneWidget);
      expect(
        find.text(
          "Claude can't be used for plans until you add a new key. It is "
          'the fallback now, so there will be no fallback.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'This only removes the key from VitalTable. To switch the key off '
          'completely, delete it in your Anthropic account as well.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Keep key'));
      expect(c.api.count('providers.removeKey'), 0);

      await tap(tester, button('Remove'));
      await tap(tester, button('Remove key'));
      expectLast(c, 'providers.removeKey', {'id': 'claude'});
      expect(find.text('Claude key removed.'), findsOneWidget);
      expect(button('Add a key'), findsOneWidget);
      expect(optionsOf(tester, 'fallback-select'), [
        'No fallback',
        'Cloudflare Workers AI',
      ]);
    });

    testWidgets('a failure keeps the dialog open with Try again', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=cloudflare',
        handlers: {
          'providers.removeKey': (p) => throw const ApiFailure.notSent(),
        },
      );
      await tap(tester, button('Remove'));
      await tap(tester, button('Remove key'));
      expect(
        find.text("We couldn't remove the key.$nothingChanged"),
        findsOneWidget,
      );
      expect(
        find.text('Remove the Cloudflare Workers AI key?'),
        findsOneWidget,
      );
      c.api.handlers['providers.removeKey'] = (p) => providersState();
      await tap(tester, button('Try again'));
      expect(find.text('Remove the Cloudflare Workers AI key?'), findsNothing);
      expect(c.api.count('providers.removeKey'), 2);
    });

    testWidgets('a refusal the server explains is shown as it is', (
      tester,
    ) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.removeKey': (p) => throw const ApiFailure(
            'conflict',
            'Claude is writing plans right now. Switch to another provider '
                'first, then remove its key.',
          ),
        },
      );
      await tap(tester, button('Remove'));
      await tap(tester, button('Remove key'));
      expect(textHas('Claude is writing plans right now.'), findsOneWidget);
    });
  });

  group('model', () {
    testWidgets('a provider that is not active changes straight away', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.setModel': (p) =>
              provider('claude', fallback: true, model: p['model']! as String),
        },
      );
      expect(optionsOf(tester, 'model-select'), [
        'Claude Haiku 5.5',
        'Claude Sonnet 5.5',
      ]);
      expect(find.text(r'About $0.0018 a plan'), findsOneWidget);
      await choose(tester, 'model-select', 'Claude Sonnet 5.5');
      expectLast(c, 'providers.setModel', {
        'id': 'claude',
        'model': 'claude-sonnet-5-5',
      });
      expect(find.text('Claude now uses Claude Sonnet 5.5.'), findsOneWidget);
      expect(find.text(r'About $0.04 a plan'), findsOneWidget);
    });

    testWidgets('a failed change says so and can be retried', (tester) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.setModel': (p) => throw const ApiFailure.notSent(),
        },
      );
      await choose(tester, 'model-select', 'Claude Sonnet 5.5');
      expect(
        find.text("We couldn't change the model.$nothingChanged"),
        findsOneWidget,
      );
      expect(find.text(r'About $0.0018 a plan'), findsOneWidget);
      c.api.handlers['providers.setModel'] = (p) =>
          provider('claude', fallback: true, model: 'claude-sonnet-5-5');
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(c.api.count('providers.setModel'), 2);
      expect(find.text(r'About $0.04 a plan'), findsOneWidget);
    });

    testWidgets('the active provider asks before changing', (tester) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.setModel': (p) =>
              provider('gemini', active: true, model: p['model']! as String),
        },
      );
      await choose(tester, 'model-select', 'Gemini 3.6 Flash');
      expect(
        find.text('Change the model to Gemini 3.6 Flash?'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Gemini is writing plans right now, so this changes how every new '
          'plan is written straight away.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Keep Gemini 2.5 Flash-Lite'));
      expect(c.api.count('providers.setModel'), 0);
      expect(find.text(r'About $0.0014 a plan'), findsOneWidget);

      await choose(tester, 'model-select', 'Gemini 3.6 Flash');
      await tap(tester, button('Change model'));
      expectLast(c, 'providers.setModel', {
        'id': 'gemini',
        'model': 'gemini-3.6-flash',
      });
      expect(find.text('Gemini now uses Gemini 3.6 Flash.'), findsOneWidget);
    });

    testWidgets('a failure in the dialog keeps it open', (tester) async {
      await pumpProvider(
        tester,
        handlers: {
          'providers.setModel': (p) => throw const ApiFailure.notSent(),
        },
      );
      await choose(tester, 'model-select', 'Gemini 3.6 Flash');
      await tap(tester, button('Change model'));
      expect(
        find.text("We couldn't change the model.$nothingChanged"),
        findsOneWidget,
      );
      expect(button('Try again'), findsOneWidget);
    });

    testWidgets('Cloudflare models carry no price', (tester) async {
      await pumpProvider(tester, at: '/provider?sel=cloudflare');
      expect(
        find.text("No charge inside Cloudflare's free daily allowance"),
        findsOneWidget,
      );
    });
  });

  group('test connection', () {
    testWidgets('shows a spinner, then the pass', (tester) async {
      final gate = Completer<void>();
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.test': (p) async {
            await gate.future;
            return provider('claude', fallback: true);
          },
        },
      );
      await tap(tester, button('Test connection'));
      expect(
        find.text('Asking Claude for a small test plan...'),
        findsOneWidget,
      );
      expect(enabled(tester, 'Test connection'), isFalse);
      gate.complete();
      await settle(tester);
      expectLast(c, 'providers.test', {'id': 'claude'});
      expect(find.text('Claude is connected and working.'), findsOneWidget);
      expect(
        find.text('Passed. Claude replied in 1.9 seconds.'),
        findsOneWidget,
      );
      expect(textHas('Last tested Today,'), findsOneWidget);
    });

    testWidgets('a key the provider no longer accepts', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.test': (p) =>
              provider('claude', fallback: true, testOk: false),
        },
      );
      await tap(tester, button('Test connection'));
      expect(find.text('Claude test failed.'), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      expect(
        textHas(
          'Claude did not accept the saved key. It may have been deleted or '
          'switched off in your Claude account. Paste a new key to fix it.',
        ),
        findsOneWidget,
      );
      expect(enabled(tester, 'Use for plans'), isFalse);
    });

    testWidgets('a provider that could not be reached', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.test': (p) => provider(
            'claude',
            fallback: true,
            testOk: false,
            errorKind: 'unreachable',
          ),
        },
      );
      await tap(tester, button('Test connection'));
      expect(
        textHas("We couldn't reach Claude to run the test."),
        findsOneWidget,
      );
      expect(textHas('not a problem with your key'), findsOneWidget);
      expect(textHas('did not accept the saved key'), findsNothing);
    });

    testWidgets('when the request itself fails nothing changes', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {'providers.test': (p) => throw const ApiFailure.notSent()},
      );
      await tap(tester, button('Test connection'));
      expect(
        find.text("We couldn't reach Claude. The test did not run."),
        findsOneWidget,
      );
      expect(
        find.text('Passed. Claude replied in 1.9 seconds.'),
        findsOneWidget,
      );
      c.api.handlers['providers.test'] = (p) =>
          provider('claude', fallback: true);
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(c.api.count('providers.test'), 2);
    });

    testWidgets('needs a key', (tester) async {
      await pumpProvider(tester, at: '/provider?sel=openai');
      expect(find.text('Add a key to test the connection.'), findsOneWidget);
      expect(enabled(tester, 'Test connection'), isFalse);
    });
  });

  group('use for plans', () {
    testWidgets('only when usable and the last test passed', (tester) async {
      await pumpProvider(
        tester,
        state: providersState(
          providers: [
            provider('claude', testOk: null),
            provider('gemini', active: true),
            provider('openai', last4: null),
            provider('cloudflare'),
          ],
        ),
      );
      // The active provider has no such button.
      expect(button('Use for plans'), findsNothing);
      await selectProvider(tester, 'claude');
      expect(enabled(tester, 'Use for plans'), isFalse);
      expect(
        find.text(
          'This provider needs a key that passes its test before it can be '
          'used.',
        ),
        findsOneWidget,
      );
      await selectProvider(tester, 'openai');
      expect(enabled(tester, 'Use for plans'), isFalse);
      await selectProvider(tester, 'cloudflare');
      expect(enabled(tester, 'Use for plans'), isTrue);
    });

    testWidgets('the dialog spells out the change, then switches', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.setActive': (p) => providersState(
            providers: [
              provider('claude', active: true),
              provider('gemini', fallback: true),
              provider('openai', last4: null),
              provider('cloudflare'),
            ],
          ),
        },
      );
      await tap(tester, button('Use for plans'));
      expect(find.text('Use Claude for plans?'), findsOneWidget);
      expect(
        textHas(
          'Every new plan will be written by Claude (Claude Haiku 5.5) '
          'straight away, for everyone using the app.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Plans being written right now finish on Gemini.'),
        findsOneWidget,
      );
      expect(
        find.text(r'Cost per plan goes from $0.0014 to $0.0018.'),
        findsOneWidget,
      );
      // Claude was the fallback, so the two swap.
      expect(find.text('Gemini becomes the fallback.'), findsOneWidget);
      await tap(tester, button('Stay on Gemini'));
      expect(c.api.count('providers.setActive'), 0);

      await tap(tester, button('Use for plans'));
      await tap(tester, button('Switch to Claude'));
      expectLast(c, 'providers.setActive', {'id': 'claude'});
      expect(find.text('Claude is now writing plans.'), findsOneWidget);
      expect(find.text('If Claude fails, use'), findsOneWidget);
      expect(button('Use for plans'), findsNothing);
    });

    testWidgets('the fallback line when it stays, and when there is none', (
      tester,
    ) async {
      await pumpProvider(tester, at: '/provider?sel=cloudflare');
      await tap(tester, button('Use for plans'));
      expect(find.text('Claude stays as the fallback.'), findsOneWidget);
      expect(
        find.text(r'Cost per plan goes from $0.0014 to no charge.'),
        findsOneWidget,
      );
      // Allowance is fine: no warning.
      expect(textHas("today's free allowance"), findsNothing);
      await tap(tester, button('Stay on Gemini'));
    });

    testWidgets('no fallback at all', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        state: providersState(
          providers: [
            provider('claude'),
            provider('gemini', active: true),
            provider('openai', last4: null),
            provider('cloudflare'),
          ],
        ),
      );
      await tap(tester, button('Use for plans'));
      expect(find.text('There is still no fallback.'), findsOneWidget);
    });

    testWidgets('warns when Cloudflare is near its allowance', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=cloudflare',
        state: providersState(neurons: 'near'),
      );
      await tap(tester, button('Use for plans'));
      expect(
        textHas("Cloudflare has used 86% of today's free allowance."),
        findsOneWidget,
      );
    });

    testWidgets('warns when Cloudflare is over its allowance', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=cloudflare',
        state: providersState(neurons: 'over'),
      );
      await tap(tester, button('Use for plans'));
      expect(
        textHas(
          "Cloudflare's free allowance for today is already used up. Plans "
          'may fail until 00:00 UTC.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failure keeps the dialog open with Try again', (
      tester,
    ) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.setActive': (p) => throw const ApiFailure.notSent(),
        },
      );
      await tap(tester, button('Use for plans'));
      await tap(tester, button('Switch to Claude'));
      expect(
        find.text("We couldn't switch provider.$nothingChanged"),
        findsOneWidget,
      );
      expect(find.text('Use Claude for plans?'), findsOneWidget);
      c.api.handlers['providers.setActive'] = (p) => providersState(
        providers: [
          provider('claude', active: true),
          provider('gemini', fallback: true),
          provider('openai', last4: null),
          provider('cloudflare'),
        ],
      );
      await tap(tester, button('Try again'));
      expect(find.text('Use Claude for plans?'), findsNothing);
      expect(find.text('Claude is now writing plans.'), findsOneWidget);
    });

    testWidgets('a refusal the server explains is shown as it is', (
      tester,
    ) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=claude',
        handlers: {
          'providers.setActive': (p) => throw const ApiFailure(
            'conflict',
            "Claude hasn't passed a connection test. Test the connection "
                'first.',
          ),
        },
      );
      await tap(tester, button('Use for plans'));
      await tap(tester, button('Switch to Claude'));
      expect(
        textHas("Claude hasn't passed a connection test."),
        findsOneWidget,
      );
    });
  });

  group('fallback', () {
    testWidgets('lists only usable providers that are not active', (
      tester,
    ) async {
      await pumpProvider(tester);
      expect(optionsOf(tester, 'fallback-select'), [
        'No fallback',
        'Claude',
        'Cloudflare Workers AI',
      ]);
    });

    testWidgets('a fallback whose key stopped working stays listed', (
      tester,
    ) async {
      await pumpProvider(
        tester,
        state: providersState(
          providers: [
            provider('claude', fallback: true, testOk: false),
            provider('gemini', active: true),
            provider('openai', testOk: false),
            provider('cloudflare'),
          ],
        ),
      );
      expect(optionsOf(tester, 'fallback-select'), [
        'No fallback',
        'Claude (key not working)',
        'Cloudflare Workers AI',
      ]);
    });

    testWidgets('choosing one saves it, with Undo', (tester) async {
      Json withFallback(String? id) => providersState(
        providers: [
          provider('claude', fallback: id == 'claude'),
          provider('gemini', active: true),
          provider('openai', last4: null),
          provider('cloudflare', fallback: id == 'cloudflare'),
        ],
      );
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.setFallback': (p) => withFallback(p['id'] as String?),
        },
      );
      await choose(tester, 'fallback-select', 'Cloudflare Workers AI');
      expectLast(c, 'providers.setFallback', {'id': 'cloudflare'});
      expect(
        find.text('Cloudflare Workers AI is now the fallback.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expectLast(c, 'providers.setFallback', {'id': 'claude'});
      expect(find.text('Fallback put back.'), findsOneWidget);

      await choose(tester, 'fallback-select', 'No fallback');
      expectLast(c, 'providers.setFallback', {'id': null});
      expect(find.text('Fallback removed.'), findsOneWidget);
      expect(c.container.read(navAttentionProvider)['/provider'], 'warn');
    });

    testWidgets('a failed change says so and can be retried', (tester) async {
      final c = await pumpProvider(
        tester,
        handlers: {
          'providers.setFallback': (p) => throw const ApiFailure.notSent(),
        },
      );
      await choose(tester, 'fallback-select', 'Cloudflare Workers AI');
      expect(
        find.text("We couldn't change the fallback.$nothingChanged"),
        findsOneWidget,
      );
      c.api.handlers['providers.setFallback'] = (p) => providersState();
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(c.api.count('providers.setFallback'), 2);
    });
  });

  group('Cloudflare allowance', () {
    testWidgets('normal', (tester) async {
      await pumpProvider(tester, at: '/provider?sel=cloudflare');
      expect(find.text('Plenty left'), findsOneWidget);
      expect(textHas('3,120'), findsOneWidget);
      expect(textHas('of 10,000 neurons used today (31%)'), findsOneWidget);
      expect(
        textHas('The allowance resets at 00:00 UTC, in 5 hours 12 minutes.'),
        findsOneWidget,
      );
      final meter = tester.widget<AcMeter>(
        find.byWidgetPredicate(
          (w) => w is AcMeter && w.label == 'Neurons used today',
        ),
      );
      expect(meter.tone, AcTone.ok);
      expect(meter.mark, 0.8);
      expect(textHas('refuses requests until the reset'), findsNothing);
    });

    testWidgets('near the limit', (tester) async {
      final c = await pumpProvider(
        tester,
        at: '/provider?sel=cloudflare',
        state: providersState(neurons: 'near'),
      );
      expect(find.text('Close to the limit'), findsOneWidget);
      expect(textHas('(86%)'), findsOneWidget);
      expect(
        textHas(
          'After that Cloudflare refuses requests until the reset, unless '
          'the Cloudflare account is on a paid plan.',
        ),
        findsOneWidget,
      );
      // Cloudflare is not in use here, so no call to set a fallback.
      expect(
        find.text('Set a fallback provider so plans keep working.'),
        findsNothing,
      );
      expect(c.container.read(navAttentionProvider)['/provider'], 'warn');
    });

    testWidgets('near the limit, active and with no fallback', (tester) async {
      await pumpProvider(
        tester,
        state: providersState(
          neurons: 'near',
          providers: [
            provider('claude'),
            provider('gemini'),
            provider('openai', last4: null),
            provider('cloudflare', active: true),
          ],
        ),
      );
      expect(
        find.text('Set a fallback provider so plans keep working.'),
        findsOneWidget,
      );
    });

    testWidgets('over the limit', (tester) async {
      await pumpProvider(
        tester,
        at: '/provider?sel=cloudflare',
        state: providersState(neurons: 'over'),
      );
      expect(find.text('Used up'), findsOneWidget);
      expect(
        textHas(
          "Today's free allowance is used up, by 412 neurons. On "
          "Cloudflare's free plan, requests are refused until 00:00 UTC. On "
          r'its paid plan they carry on and are charged at $0.011 per 1,000 '
          'neurons.',
        ),
        findsOneWidget,
      );
      final meter = tester.widget<AcMeter>(
        find.byWidgetPredicate(
          (w) => w is AcMeter && w.label == 'Neurons used today',
        ),
      );
      expect(meter.tone, AcTone.bad);
    });

    testWidgets('over the limit while active: who is covering', (tester) async {
      await pumpProvider(
        tester,
        state: providersState(
          neurons: 'over',
          providers: [
            provider('claude', fallback: true),
            provider('gemini'),
            provider('openai', last4: null),
            provider('cloudflare', active: true),
          ],
        ),
      );
      expect(textHas('Claude is covering as the fallback.'), findsOneWidget);
    });

    testWidgets('over the limit while active with no fallback', (tester) async {
      await pumpProvider(
        tester,
        state: providersState(
          neurons: 'over',
          providers: [
            provider('claude'),
            provider('gemini'),
            provider('openai', last4: null),
            provider('cloudflare', active: true),
          ],
        ),
      );
      expect(
        find.text('Plans are failing. Switch provider or set a fallback.'),
        findsOneWidget,
      );
    });

    testWidgets('other providers have no allowance block', (tester) async {
      await pumpProvider(tester);
      expect(find.text("Today's free allowance"), findsNothing);
    });
  });

  group('usage', () {
    testWidgets('figures, and the three periods', (tester) async {
      final c = await pumpProvider(tester);
      expect(find.text('412'), findsOneWidget);
      expect(find.text('1.2 million'), findsOneWidget);
      expect(find.text('708,000'), findsOneWidget);
      expect(find.text('Failed requests'), findsOneWidget);
      expect(find.text(r'$0.62'), findsOneWidget);
      expect(
        textHas("Cost is our estimate from Google's published prices"),
        findsOneWidget,
      );

      await tap(tester, find.text('7 days'));
      expectLast(c, 'providers.usage', {'id': 'gemini', 'period': 'd7'});
      await tap(tester, find.text('30 days'));
      expectLast(c, 'providers.usage', {'id': 'gemini', 'period': 'd30'});
      await tap(tester, find.text('Today'));
      expectLast(c, 'providers.usage', {'id': 'gemini', 'period': 'today'});
      expect(writes(c), 0);
    });

    testWidgets('no requests in the period', (tester) async {
      await pumpProvider(
        tester,
        handlers: {
          'providers.usage': (p) => {
            'requests': 0,
            'tokens_in': 0,
            'tokens_out': 0,
            'failed': 0,
            'cost': 0,
          },
        },
      );
      expect(
        find.text('No requests to Gemini in this period.'),
        findsOneWidget,
      );
      expect(find.text('Tokens sent'), findsNothing);
    });

    testWidgets('a failed load can be retried on its own', (tester) async {
      final c = await pumpProvider(
        tester,
        handlers: {'providers.usage': (p) => throw const ApiFailure.notSent()},
      );
      expect(textHas("We couldn't load the usage figures."), findsOneWidget);
      // The rest of the page is unaffected.
      expect(find.text('Plans are written by'), findsOneWidget);
      c.api.handlers['providers.usage'] = (p) => usageJson;
      await tap(tester, find.text('Try again'));
      expect(find.text('412'), findsOneWidget);
    });
  });

  testWidgets('"Change it in App settings" opens App settings', (tester) async {
    final c = await pumpProvider(tester);
    await tap(tester, find.text('Change it in App settings'));
    expect(location(c), '/settings?section=limits');
  });
}
