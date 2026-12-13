import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/provider/provider_widgets.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../../helpers/pump.dart';

const owner = 'maya@example.com';
const admin = 'dana.okafor@example.com';
const viewer = 'priya.nair@example.com';

const nothingChanged =
    " Nothing was changed. You're offline. Reconnect and try again.";

/// Every action on this page that changes something.
const writeActions = {
  'providers.setKey',
  'providers.removeKey',
  'providers.test',
  'providers.setModel',
  'providers.setActive',
  'providers.setFallback',
};

/// A key long enough to pass the page's own check. Not a real key.
const goodKey = 'test-key-0123456789-wxyz';

const accountId = '0a1b2c3d4e5f60718293a4b5c6d7e8f9';

const _models = <String, List<(String, String, double?)>>{
  'claude': [
    ('claude-haiku-5-5', 'Claude Haiku 5.5', 0.0018),
    ('claude-sonnet-5-5', 'Claude Sonnet 5.5', 0.036),
  ],
  'gemini': [
    ('gemini-2.5-flash-lite', 'Gemini 2.5 Flash-Lite', 0.00145),
    ('gemini-3.6-flash', 'Gemini 3.6 Flash', 0.027),
  ],
  'openai': [
    ('gpt-6-luna', 'GPT-6 Luna', 0.0018),
    ('gpt-6.1-terra', 'GPT-6.1 Terra', 0.018),
  ],
  'cloudflare': [
    ('@cf/meta/llama-3.3-70b-instruct-fp8-fast', 'Llama 3.3 70B Fast', null),
    ('@cf/meta/llama-3.1-8b-instruct', 'Llama 3.1 8B', null),
  ],
};

const _names = {
  'claude': ('Claude', 'Anthropic'),
  'gemini': ('Gemini', 'Google'),
  'openai': ('OpenAI', 'OpenAI'),
  'cloudflare': ('Cloudflare Workers AI', 'Cloudflare'),
};

/// One contract-shaped provider. [last4] null means no key; [testOk] null
/// means not tested yet.
Json provider(
  String id, {
  bool active = false,
  bool fallback = false,
  String? last4 = 'abcd',
  bool? testOk = true,
  String? errorKind,
  String? model,
  String? account,
}) {
  final hasKey = last4 != null;
  return {
    'id': id,
    'name': _names[id]!.$1,
    'maker': _names[id]!.$2,
    'model': model ?? _models[id]!.first.$1,
    'models': [
      for (final m in _models[id]!)
        {'id': m.$1, 'label': m.$2, 'cost_per_plan': m.$3},
    ],
    'is_active': active,
    'is_fallback': fallback,
    'key': hasKey
        ? {
            'last4': last4,
            'updated_at': DateTime.now()
                .toUtc()
                .subtract(const Duration(days: 9))
                .toIso8601String(),
            'updated_by': 'Dana Okafor',
          }
        : null,
    'account_id': account ?? (id == 'cloudflare' && hasKey ? accountId : null),
    'test': hasKey && testOk != null
        ? {
            'ok': testOk,
            'at': DateTime.now()
                .toUtc()
                .subtract(const Duration(hours: 2))
                .toIso8601String(),
            'ms': 1900,
            'error_kind': testOk ? null : (errorKind ?? 'rejected'),
          }
        : null,
    'usable': hasKey && testOk != false,
  };
}

/// `providers.get`: Gemini active, Claude the fallback, OpenAI with no
/// key, Cloudflare ready; unless [providers] says otherwise.
Json providersState({
  List<Json>? providers,
  double spend = 7.96,
  double warn = 15,
  String neurons = 'normal',
  int? used,
}) => {
  'providers':
      providers ??
      [
        provider('claude', fallback: true, last4: 'Tk9w'),
        provider('gemini', active: true, last4: '7Q2m'),
        provider('openai', last4: null),
        provider('cloudflare', last4: '4c1e'),
      ],
  'month': {
    'spend': spend,
    'warn_at': warn,
    'projected': 10.38,
    'by_provider': [
      {'id': 'claude', 'spend': 1.84},
      {'id': 'gemini', 'spend': spend - 1.84},
      {'id': 'openai', 'spend': 0},
      {'id': 'cloudflare', 'spend': 0},
    ],
  },
  'neurons': {
    'used':
        used ??
        switch (neurons) {
          'near' => 8640,
          'over' => 10412,
          _ => 3120,
        },
    'limit': 10000,
    'resets_at': DateTime.now()
        .toUtc()
        .add(const Duration(hours: 5, minutes: 12, seconds: 30))
        .toIso8601String(),
    'state': neurons,
  },
};

Json planStatus(String state, {String? headline, String? detail}) => {
  'state': state,
  'headline': headline ?? 'Plans are being created normally',
  'detail': detail ?? 'The last plan was created 4 minutes ago.',
  'active': {'id': 'gemini', 'name': 'Gemini', 'model_label': 'Gemini'},
  'fallback': null,
  'first_time_pct': 96.4,
  'last_plan_at': null,
  'typical_wait_s': 11,
};

const usageJson = {
  'requests': 412,
  'tokens_in': 1236000,
  'tokens_out': 708000,
  'failed': 3,
  'cost': 0.62,
};

/// The AI provider page on a fixed state. Anything in [handlers] replaces
/// the defaults; every other action still comes from the demo backend.
Future<Console> pumpProvider(
  WidgetTester tester, {
  String email = owner,
  Json? state,
  Map<String, FakeHandler> handlers = const {},
  String at = '/provider',
  Size size = const Size(1366, 900),
  String status = 'ok',
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: at,
  size: size,
  handlers: {
    'providers.get': (p) => state ?? providersState(),
    'providers.usage': (p) => usageJson,
    'health.get': (p) => {
      'status': planStatus(status),
      'services': <Object>[],
      'failures': <Object>[],
      'reasons': <Object>[],
    },
    ...handlers,
  },
);

/// The address showing now, query included.
String location(Console c) =>
    c.router.routerDelegate.currentConfiguration.uri.toString();

int writes(Console c) =>
    c.api.calls.where((x) => writeActions.contains(x.action)).length;

/// Checks the params of the most recent call to [action].
void expectLast(Console c, String action, Map<String, Object?> params) =>
    expect(c.api.calls.lastWhere((x) => x.action == action).params, params);

Finder providerItem(String id) => find.byKey(ValueKey('provider-$id'));

Future<void> selectProvider(WidgetTester tester, String id) =>
    tap(tester, providerItem(id));

/// Text anywhere on screen, including inside styled runs.
Finder textHas(String text) => find.textContaining(text, findRichText: true);

/// Picks [option] in the drop-down with [key].
Future<void> choose(WidgetTester tester, String key, String option) async {
  final select = find.byKey(ValueKey(key));
  await tester.ensureVisible(select);
  await settle(tester);
  await tester.tap(
    find.descendant(of: select, matching: find.byType(DropdownButton<String>)),
  );
  await settle(tester);
  await tester.tap(find.text(option).last);
  await settle(tester);
}

/// The options a drop-down offers, in order.
List<String> optionsOf(WidgetTester tester, String key) => [
  for (final (_, text)
      in tester
          .widget<ProviderSelect<String>>(find.byKey(ValueKey(key)))
          .options)
    text,
];

bool selectEnabled(WidgetTester tester, String key) =>
    tester
        .widget<ProviderSelect<String>>(find.byKey(ValueKey(key)))
        .onChanged !=
    null;

/// The key input's `TextField`, when the editor is open.
Finder keyField() => find.descendant(
  of: find.byWidgetPredicate((w) => w is AcTextField && w.obscure),
  matching: find.byType(TextField),
);

Future<void> typeKey(WidgetTester tester, String text) async {
  await tester.ensureVisible(keyField());
  await tester.enterText(keyField(), text);
  await settle(tester);
}

/// Every piece of text on screen, joined, to prove something is absent.
String allText(WidgetTester tester) {
  final out = StringBuffer();
  for (final w in tester.allWidgets) {
    if (w is Text) out.writeln(w.data ?? w.textSpan?.toPlainText() ?? '');
    if (w is RichText) out.writeln(w.text.toPlainText());
    if (w is Tooltip) out.writeln(w.message ?? '');
    if (w is Semantics) out.writeln(w.properties.label ?? '');
  }
  return out.toString();
}

/// Switches the running console to the dark theme.
Future<void> goDark(WidgetTester tester, Console c) async {
  addTearDown(browser.storageClear);
  c.container.read(themeModeProvider.notifier).toggle(Brightness.light);
  await settle(tester);
}

/// The three widths the mockup is checked at.
const sizes = [Size(375, 800), Size(768, 900), Size(1366, 900)];
