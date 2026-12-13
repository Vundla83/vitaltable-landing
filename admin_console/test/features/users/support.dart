import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/users/list_kit.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../../helpers/pump.dart';

const owner = 'maya@example.com';
const admin = 'dana.okafor@example.com';
const viewer = 'priya.nair@example.com';

const nothingChanged =
    " Nothing was changed. You're offline. Reconnect and try again.";

/// Every action that changes something on these pages.
const writeActions = {'users.grant', 'users.delete', 'activity.export'};

/// The id of the demo backend's user number [i] (0 is the newest).
String uid(int i) => 'usr_${(0x7c2e0a41 + i * 7919).toRadixString(16)}';

/// The address showing now, query included.
String location(Console c) =>
    c.router.routerDelegate.currentConfiguration.uri.toString();

/// The toolbar's search input.
Finder searchField() => find.descendant(
  of: find.byType(SearchBox),
  matching: find.byType(EditableText),
);

Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(searchField(), text);
  await settle(tester);
}

/// A filter chip, by its text.
Finder chip(String text) => find.descendant(
  of: find.byWidgetPredicate((w) => w is FilterChips),
  matching: find.text(text),
);

int writes(Console c) =>
    c.api.calls.where((x) => writeActions.contains(x.action)).length;

/// Switches the running console to the dark theme.
Future<void> goDark(WidgetTester tester, Console c) async {
  addTearDown(browser.storageClear);
  c.container.read(themeModeProvider.notifier).toggle(Brightness.light);
  await settle(tester);
}

/// The three widths the mockup is checked at.
const sizes = [Size(375, 800), Size(768, 900), Size(1366, 900)];

/// Checks the params of the most recent call to [action].
void expectLast(Console c, String action, Map<String, Object?> params) =>
    expect(c.api.calls.lastWhere((x) => x.action == action).params, params);
