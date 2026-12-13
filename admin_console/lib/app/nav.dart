import 'package:flutter/material.dart';

import '../components/components.dart';

/// The side navigation, with the mockup's groups, labels and order.
const consoleNav = [
  AcNavGroup('Watch', [
    AcNavItem('/overview', 'Overview', Icons.dashboard_outlined),
    AcNavItem('/analytics', 'Analytics', Icons.bar_chart),
    AcNavItem('/health', 'Plan health', Icons.monitor_heart_outlined),
  ]),
  AcNavGroup('Manage', [
    AcNavItem('/users', 'Users', Icons.people_outline),
    AcNavItem('/provider', 'AI provider', Icons.auto_awesome_outlined),
    AcNavItem('/payments', 'Payments', Icons.payments_outlined),
    AcNavItem('/settings', 'App settings', Icons.tune),
  ]),
  AcNavGroup('Access', [
    AcNavItem('/admins', 'Admins', Icons.verified_user_outlined),
    AcNavItem('/activity', 'Activity log', Icons.schedule),
  ]),
];

/// Each page's title and lead line, from the mockup.
const pageHeads = <String, (String title, String lead)>{
  '/overview': ('Overview', 'How VitalTable is doing right now.'),
  '/analytics': ('Analytics', 'How people find, use and pay for VitalTable.'),
  '/health': (
    'Plan health',
    'Whether plans are being created, how long people wait, and what went '
        'wrong when they failed.',
  ),
  '/users': (
    'Users',
    'Look someone up by email to see their plans, give free plans or delete '
        'their account.',
  ),
  '/provider': (
    'AI provider',
    'Choose which AI service writes the meal plans, and keep its key up to '
        'date.',
  ),
  '/payments': (
    'Payments',
    'Connect VitalTable to RevenueCat, the service that handles Pro '
        'subscriptions.',
  ),
  '/settings': (
    'App settings',
    'Change how the app behaves without releasing a new version.',
  ),
  '/admins': (
    'Admins',
    'Who can sign in to this console, and what they can do.',
  ),
  '/activity': (
    'Activity log',
    "Every change made in this console: who, what and when. Entries can't be "
        'edited or deleted.',
  ),
  '/account': ('My account', 'Your own details and how you sign in.'),
};
