import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/features/settings/setting_defs.dart';

/// The page's checks must agree with the server's
/// (supabase/functions/_shared/settings.ts): same limits, same messages.
void main() {
  SettingDef def(String key) => settingDefs.firstWhere((d) => d.key == key);
  String? check(
    String key,
    Object value, {
    Map<String, Object?> others = const {},
    String latest = '2.0.0',
  }) => validate(def(key), {...others, key: value}, latestVersion: latest);

  test('every editable setting of the contract is on the page, once', () {
    expect(settingDefs.map((d) => d.key).toList(), [
      'freePlans',
      'shareProOnly',
      'termsUrl',
      'privacyUrl',
      'supportEmail',
      'timeout',
      'attempts',
      'dailyCap',
      'dailyCapMsg',
      'spendWarn',
      'maint',
      'maintMsg',
      'minVersion',
      'updateMsg',
      'annOn',
      'annMsg',
      'rcEntitlement',
      'rcPackage',
    ]);
    expect(settingDefs.any((d) => d.key == latestVersionKey), isFalse);
  });

  test('number limits are the server\'s', () {
    const limits = {
      'freePlans': (0, 20),
      'timeout': (20, 120),
      'attempts': (1, 4),
      'dailyCap': (1, 50),
      'spendWarn': (1, 9999),
    };
    for (final e in limits.entries) {
      final (min, max) = e.value;
      final message = 'Enter a whole number from $min to $max';
      expect(check(e.key, '$min'), isNull, reason: e.key);
      expect(check(e.key, '$max'), isNull, reason: e.key);
      expect(check(e.key, '${max + 1}'), message, reason: e.key);
      if (min > 0) expect(check(e.key, '${min - 1}'), message, reason: e.key);
      for (final bad in ['', 'abc', '1.5', '-1', '1e1']) {
        expect(check(e.key, bad), message, reason: '${e.key} "$bad"');
      }
    }
  });

  test('"Give up after" stops at 120 seconds', () {
    expect(check('timeout', '120'), isNull);
    expect(check('timeout', '121'), 'Enter a whole number from 20 to 120');
    expect(check('timeout', '180'), isNotNull);
  });

  test('links: https only, and may be empty', () {
    const message = 'Enter a full web address that starts with https://';
    for (final key in ['termsUrl', 'privacyUrl']) {
      expect(check(key, ''), isNull);
      expect(check(key, 'https://example.com/terms'), isNull);
      expect(check(key, 'http://example.com'), message);
      expect(check(key, 'example.com'), message);
      expect(check(key, 'https://example'), message);
      expect(check(key, 'https://example.com/a b'), message);
      expect(check(key, 'https://example.com/${'a' * 300}'), message);
    }
  });

  test('support email', () {
    const message = 'Enter an email address, like help@example.com';
    expect(check('supportEmail', ''), isNull);
    expect(check('supportEmail', 'help@example.com'), isNull);
    expect(check('supportEmail', 'help@example'), message);
    expect(check('supportEmail', 'help example.com'), message);
    expect(check('supportEmail', '${'a' * 250}@example.com'), message);
  });

  test('messages people see may not be blank or too long', () {
    for (final key in ['dailyCapMsg', 'maintMsg', 'updateMsg']) {
      expect(check(key, 'Back soon.'), isNull);
      expect(check(key, ''), 'Write the message people will see');
      expect(check(key, '   '), 'Write the message people will see');
      expect(check(key, 'a' * 160), isNull);
      expect(check(key, 'a' * 161), 'Use 160 characters or fewer');
    }
  });

  test('the announcement is needed only while it is on', () {
    const message = 'Write the announcement, or turn it off';
    expect(check('annMsg', '', others: {'annOn': false}), isNull);
    expect(check('annMsg', '', others: {'annOn': true}), message);
    expect(check('annMsg', '  ', others: {'annOn': true}), message);
    expect(check('annMsg', 'Hello', others: {'annOn': true}), isNull);
    expect(check('annMsg', 'a' * 121), 'Use 120 characters or fewer');
  });

  test('oldest version: three numbers, never above the newest', () {
    const format = 'Use three numbers with dots, like 2.0.0';
    expect(check('minVersion', '1.1.9'), isNull);
    expect(check('minVersion', '2.0.0'), isNull);
    for (final bad in ['', '2.0', 'v2.0.0', '2.0.0+45', '2.0.x']) {
      expect(check('minVersion', bad), format, reason: bad);
    }
    expect(
      check('minVersion', '2.0.1'),
      'This is newer than the newest version in the stores (2.0.0). Everyone '
      'would be locked out.',
    );
    expect(check('minVersion', '10.0.0'), isNotNull);
    // The newest version is the server's, not a constant.
    expect(check('minVersion', '2.0.1', latest: '2.1.0'), isNull);
    expect(check('minVersion', '2.1.1', latest: '2.1.0'), contains('(2.1.0)'));
    // A broken server value falls back to 2.0.0, as the server does.
    expect(check('minVersion', '2.0.1', latest: 'nonsense'), isNotNull);
  });

  test('identifiers', () {
    const message =
        'Use letters, numbers, dots, dashes and underscores only, with no '
        'spaces';
    for (final key in ['rcEntitlement', 'rcPackage']) {
      expect(check(key, 'rc_monthly-2.0'), isNull);
      expect(check(key, ''), message);
      expect(check(key, 'rc monthly'), message);
      expect(check(key, 'a' * 65), message);
    }
  });

  test('values are worded as the mockup words them', () {
    expect(showValue(def('maint'), true), 'On');
    expect(showValue(def('maint'), false), 'Off');
    expect(showValue(def('timeout'), 60), '60 seconds');
    expect(showValue(def('timeout'), '75'), '75 seconds');
    expect(showValue(def('spendWarn'), 15), r'$15 a month');
    expect(showValue(def('annMsg'), ''), '(empty)');
    expect(showValue(def('minVersion'), '1.1.9'), '1.1.9');
  });

  test('what counts as changed, and what is sent', () {
    expect(isChanged(def('timeout'), '60', 60), isFalse);
    expect(isChanged(def('timeout'), ' 60 ', 60), isFalse);
    expect(isChanged(def('timeout'), '61', 60), isTrue);
    expect(isChanged(def('timeout'), '', 60), isTrue);
    expect(isChanged(def('maint'), true, false), isTrue);
    expect(isChanged(def('annMsg'), '', ''), isFalse);
    expect(valueOf(def('timeout'), '75'), 75);
    expect(valueOf(def('maint'), true), true);
    expect(valueOf(def('annMsg'), 'Hello'), 'Hello');
  });

  test('effect tags: who a change reaches', () {
    expect(def('freePlans').effect, SettingEffect.firstPlan);
    expect(def('spendWarn').effect, SettingEffect.console);
    for (final key in ['maint', 'minVersion', 'rcEntitlement', 'rcPackage']) {
      expect(def(key).effect, SettingEffect.risk, reason: key);
    }
    expect(def('timeout').effect, SettingEffect.live);
  });
}
