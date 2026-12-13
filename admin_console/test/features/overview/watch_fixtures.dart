import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/providers.dart';

import '../../helpers/pump.dart';

/// Server answers for the Overview, Analytics and Plan health tests.

typedef J = Map<String, Object?>;

J planStatus({String state = 'ok', bool fallback = true}) => {
  'state': state,
  'headline': switch (state) {
    'covered' => 'Plans are being written by Claude, the fallback',
    'down' => 'Plans are failing',
    _ => 'Plans are being created normally',
  },
  'detail': switch (state) {
    'covered' =>
      'Gemini stopped accepting its key at 18:31, so Claude has taken over.',
    'down' => 'Gemini stopped accepting its key, and there is no fallback.',
    _ => 'Last plan created 2 minutes ago.',
  },
  'active': {'id': 'gemini', 'name': 'Gemini', 'model_label': 'Flash'},
  'fallback': fallback ? {'id': 'claude', 'name': 'Claude'} : null,
  'first_time_pct': 99.3,
  'last_plan_at': DateTime.now()
      .toUtc()
      .subtract(const Duration(minutes: 2, seconds: 20))
      .toIso8601String(),
  'typical_wait_s': 14,
};

/// [n] days ending on 23 Nov 2026, each with the value [v] gives it.
List<J> points(int n, num Function(int i) v) => [
  for (var i = 0; i < n; i++)
    {
      'day': DateTime(
        2026,
        11,
        23,
      ).subtract(Duration(days: n - 1 - i)).toIso8601String().substring(0, 10),
      'v': v(i),
    },
];

J logRow(int i) => {
  'id': 'log$i',
  'at': DateTime.now().toUtc().subtract(Duration(hours: i)).toIso8601String(),
  'who': 'Dana Okafor',
  'area': 'Settings',
  'summary': 'Change number $i',
  'before': null,
  'after': null,
};

const attentionItems = <J>[
  {
    'tone': 'bad',
    'text': 'Maintenance mode is on. Nobody can use the app.',
    'link_label': 'Open App settings',
    'go': 'settings',
  },
  {
    'tone': 'warn',
    'text': "Cloudflare Workers AI has used 86% of today's free allowance.",
    'link_label': 'See the allowance',
    'go': 'provider',
    'sel': 'cloudflare',
  },
  {
    'tone': 'info',
    'text': "1 admin invite hasn't been accepted yet.",
    'link_label': 'See invites',
    'go': 'admins',
  },
];

J overview({
  int days = 30,
  String state = 'ok',
  bool fallback = true,
  bool pro = true,
  List<J> attention = attentionItems,
  int rows = 6,
}) => {
  'status': planStatus(state: state, fallback: fallback),
  'cells': {
    'signups': {'value': 1204, 'prev': 1000},
    'plans': {'value': 3010, 'prev': 3500},
    'used_all_free': {'value': 335, 'pct': 27.8},
    'pro': pro ? {'value': 1284, 'joined': 78} : null,
    'failed': {'value': 47, 'pct': 1.6},
    'ai_today': {'requests': 412, 'cost': 0.62},
  },
  'series': {
    'signups': points(days, (i) => 10 + i),
    'plans': points(days, (i) => 100 + i),
  },
  'attention': attention,
  'latest': [for (var i = 0; i < rows; i++) logRow(i)],
};

J emptyOverview() => {
  'status': {
    ...planStatus(),
    'headline': 'Ready for your first users',
    'detail': 'Plan creation is set up and working.',
    'first_time_pct': null,
    'last_plan_at': null,
    'typical_wait_s': null,
  },
  'cells': {
    'signups': {'value': 0, 'prev': 0},
    'plans': {'value': 0, 'prev': 0},
    'used_all_free': {'value': 0, 'pct': 0},
    'pro': {'value': 0, 'joined': 0},
    'failed': {'value': 0, 'pct': 0},
    'ai_today': {'requests': 0, 'cost': 0},
  },
  'series': {'signups': points(30, (_) => 0), 'plans': points(30, (_) => 0)},
  'attention': <J>[],
  'latest': <J>[],
};

J analytics({int days = 30, bool subscribed = true}) => {
  'signups': points(days, (i) => 10 + i),
  'plans': points(days, (i) => 100),
  'fail_rate': points(days, (i) => i == 3 ? 13 : 1),
  'funnel': {
    'signed_up': 1000,
    'first_plan': 760,
    'used_all_free': 278,
    'subscribed': subscribed ? 65 : null,
  },
  'top': {
    'diets': [
      {'label': 'No preference', 'v': 1650},
      {'label': 'Vegetarian', 'v': 900},
      {'label': 'Keto', 'v': 450},
    ],
    'goals': [
      {'label': 'Weight loss', 'v': 2000},
      {'label': 'Maintenance', 'v': 1000},
    ],
    'households': [
      {'label': '2 people', 'v': 1800},
      {'label': '4 people', 'v': 1200},
    ],
  },
};

J emptyAnalytics() => {
  'signups': points(30, (_) => 0),
  'plans': points(30, (_) => 0),
  'fail_rate': points(30, (_) => 0),
  'funnel': {
    'signed_up': 0,
    'first_plan': 0,
    'used_all_free': 0,
    'subscribed': null,
  },
  'top': {'diets': <J>[], 'goals': <J>[], 'households': <J>[]},
};

const reasonLabels = {
  'slow': 'Took too long',
  'busy': 'Provider was busy',
  'bad': "Reply wasn't a usable plan",
};

J failure(
  int i,
  String kind, {
  String? userId = 'u1',
  String? email = 'noah.fischer@example.com',
  bool gone = false,
  bool fallback = false,
  String provider = 'gemini',
}) => {
  'at': DateTime.now()
      .toUtc()
      .subtract(Duration(hours: 1 + i * 30))
      .toIso8601String(),
  'provider': provider,
  'reason_kind': kind,
  'reason_text': switch (kind) {
    'slow' => 'No reply within the time limit, after every try.',
    'busy' => 'The provider said it had too many requests.',
    _ => 'The reply could not be read as a 7-day plan.',
  },
  'user_id': userId,
  'email': email,
  'user_gone': gone,
  'was_fallback': fallback,
  'tries': 2,
};

final allFailures = <J>[
  failure(0, 'slow'),
  failure(
    1,
    'busy',
    userId: 'u2',
    email: 'zainab.yusuf@example.com',
    fallback: true,
    provider: 'cloudflare',
  ),
  failure(2, 'bad', userId: 'gone1', email: null, gone: true),
  failure(3, 'slow', userId: null, email: null),
];

/// Answers `health.get` like the server: filtered by `reason`, with the
/// reasons counted over everything.
J health(J params, {String state = 'ok', List<J>? failures}) {
  final all = failures ?? allFailures;
  final reason = params['reason'];
  final counts = <String, int>{};
  for (final f in all) {
    counts.update(f['reason_kind']! as String, (v) => v + 1, ifAbsent: () => 1);
  }
  return {
    'status': planStatus(state: state),
    'services': [
      {
        'name': 'Accounts and saved plans',
        'state': 'ok',
        'note': "Supabase, the app's database. Working.",
      },
      {
        'name': 'Plan writing',
        'state': state == 'ok' ? 'ok' : 'bad',
        'note': 'Gemini, the active AI provider.',
      },
      {
        'name': 'Fallback',
        'state': state == 'covered' ? 'warn' : 'ok',
        'note': 'Claude, used if the active provider fails.',
      },
    ],
    'failures': [
      for (final f in all)
        if (reason == null || f['reason_kind'] == reason) f,
    ],
    'reasons': [
      for (final e in counts.entries)
        {'kind': e.key, 'label': reasonLabels[e.key], 'count': e.value},
    ],
  };
}

/// The full address showing, query included.
String address(Console c) =>
    c.router.routerDelegate.currentConfiguration.uri.toString();

/// Fails if the console called anything that changes data.
void expectNoWrites(Console c) {
  for (final call in c.api.calls) {
    final role = adminActionRoles[call.action];
    expect(
      role == 'R' || call.action == 'me.get',
      isTrue,
      reason: '${call.action} is not a read',
    );
  }
}

/// Switches the console to the dark theme (and back with [dark] false).
Future<void> setDark(WidgetTester tester, Console c, {bool dark = true}) async {
  c.container
      .read(themeModeProvider.notifier)
      .toggle(dark ? Brightness.light : Brightness.dark);
  await settle(tester);
}

const widths = [375.0, 768.0, 1366.0];
