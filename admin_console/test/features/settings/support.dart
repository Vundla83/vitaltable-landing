import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_admin/app/app.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/settings/setting_defs.dart';
import 'package:vt_admin/features/settings/settings_widgets.dart';
import 'package:vt_admin/features/settings/unload_guard.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../../helpers/pump.dart';

const owner = 'maya@example.com';
const admin = 'dana.okafor@example.com';
const viewer = 'priya.nair@example.com';

const nothingChanged =
    " Nothing was changed. You're offline. Reconnect and try again.";

/// Stands in for the browser's "Leave site?" question.
class FakeUnloadGuard implements UnloadGuard {
  bool isActive = false;
  bool disposed = false;

  /// Every value it was set to, in order.
  final List<bool> history = [];

  @override
  set active(bool value) {
    isActive = value;
    if (history.isEmpty || history.last != value) history.add(value);
  }

  @override
  void dispose() => disposed = true;
}

const _defaults = <String, Object>{
  'freePlans': 3,
  'shareProOnly': true,
  'termsUrl': 'https://example.com/terms',
  'privacyUrl': 'https://example.com/privacy',
  'supportEmail': 'help@example.com',
  'timeout': 60,
  'attempts': 2,
  'dailyCap': 10,
  'dailyCapMsg':
      "You've created a lot of plans today. You can create more tomorrow.",
  'spendWarn': 15,
  'maint': false,
  'maintMsg':
      "We're making some improvements. VitalTable will be back shortly.",
  'minVersion': '1.1.9',
  'updateMsg': 'Please update VitalTable to keep creating plans.',
  'annOn': false,
  'annMsg': '',
  'rcEntitlement': 'premium',
  'rcPackage': 'rc_monthly',
};

/// `settings.get`: every setting at version 1, changed 12 days ago by
/// Maya, plus the server-only `latestVersion`. [values] replaces values;
/// [versions] replaces versions.
List<Json> settingsJson({
  Map<String, Object> values = const {},
  Map<String, int> versions = const {},
  String latest = '2.0.0',
}) => [
  for (final e in _defaults.entries)
    {
      'key': e.key,
      'value': values[e.key] ?? e.value,
      'version': versions[e.key] ?? 1,
      'updated_by': 'Maya Lindqvist',
      'updated_at': DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 12))
          .toIso8601String(),
      'editable': true,
    },
  {
    'key': 'latestVersion',
    'value': latest,
    'version': 1,
    'updated_by': null,
    'updated_at': null,
    'editable': false,
  },
];

class SettingsConsole {
  SettingsConsole(this.console, this.unload);

  final Console console;
  final FakeUnloadGuard unload;

  FakeAdminApi get api => console.api;

  /// The address showing now.
  String get path => console.path;

  /// The `changes` of the most recent `settings.save`.
  List<Object?> get lastChanges =>
      api.calls.lastWhere((c) => c.action == 'settings.save').params['changes']!
          as List<Object?>;
}

/// The whole console at App settings, on a fixed list of settings and a
/// stand-in for the browser's unload question.
Future<SettingsConsole> pumpSettings(
  WidgetTester tester, {
  String email = owner,
  List<Json>? settings,
  Map<String, FakeHandler> handlers = const {},
  Size size = const Size(1366, 900),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final gateway = signedInAs(email);
  final api = FakeAdminApi(DemoBackend(gateway).handlers);
  api.handlers['settings.get'] = (p) => settings ?? settingsJson();
  api.handlers.addAll(handlers);
  final unload = FakeUnloadGuard();
  final container = ProviderContainer(
    overrides: [
      authGatewayProvider.overrideWithValue(gateway),
      adminApiProvider.overrideWithValue(api),
      unloadGuardProvider.overrideWithValue(unload),
    ],
  );
  addTearDown(container.dispose);
  final console = Console(container, gateway, api);
  console.router.go('/settings');
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ConsoleApp()),
  );
  await settle(tester);
  return SettingsConsole(console, unload);
}

/// The text input of the setting [key].
Finder input(String key) => find.descendant(
  of: find.byWidgetPredicate((w) => w is SettingInput && w.settingKey == key),
  matching: find.byType(EditableText),
);

/// The switch of the setting [key].
Finder toggle(String key) =>
    find.byWidgetPredicate((w) => w is SettingSwitch && w.settingKey == key);

/// What the field of [key] holds now.
String textOf(WidgetTester tester, String key) =>
    tester.widget<EditableText>(input(key)).controller.text;

bool isOn(WidgetTester tester, String key) =>
    tester.widget<SettingSwitch>(toggle(key)).value;

/// Opens the section that holds [key], if it is not showing already.
Future<void> showSetting(WidgetTester tester, String key) async {
  final shown = find.byWidgetPredicate(
    (w) =>
        (w is SettingInput && w.settingKey == key) ||
        (w is SettingSwitch && w.settingKey == key),
  );
  if (shown.evaluate().isNotEmpty) return;
  final element = tester.element(find.byType(Navigator).first);
  GoRouter.of(element).go('/settings?section=${sectionOf(key).id}');
  await settle(tester);
}

Future<void> setText(WidgetTester tester, String key, String text) async {
  await showSetting(tester, key);
  await tester.ensureVisible(input(key));
  await tester.enterText(input(key), text);
  await settle(tester);
}

Future<void> flip(WidgetTester tester, String key) async {
  await showSetting(tester, key);
  final target = find.descendant(
    of: toggle(key),
    matching: find.byType(InkWell),
  );
  await tester.ensureVisible(target);
  await settle(tester);
  await tester.tap(target);
  await settle(tester);
}

/// Text anywhere on screen, including inside styled runs.
Finder textHas(String text) => find.textContaining(text, findRichText: true);

/// Presses "Review and save" on the save bar.
Future<void> review(WidgetTester tester) async {
  await tester.tap(button('Review and save'));
  await settle(tester);
}

/// Switches the running console to the dark theme.
Future<void> goDark(WidgetTester tester, Console c) async {
  addTearDown(browser.storageClear);
  c.container.read(themeModeProvider.notifier).toggle(Brightness.light);
  await settle(tester);
}

/// The three widths the mockup is checked at.
const sizes = [Size(375, 800), Size(768, 900), Size(1366, 900)];
