/// What the App settings page shows for each setting: its group, label,
/// help text, limits and the check its value must pass.
///
/// The limits and messages are the server's
/// (`supabase/functions/_shared/settings.ts`); the two must agree, so a
/// value this page accepts is one the server will save.
library;

import 'package:flutter/foundation.dart';

enum SettingType { number, toggle, url, email, textarea, version, ident }

/// Who a change reaches, shown as a tag next to the label.
enum SettingEffect {
  /// People who have not made their first plan yet.
  firstPlan,

  /// Everyone, the next time they open the app.
  live,

  /// Everyone, and a wrong value stops people using the app or buying Pro.
  risk,

  /// The console only.
  console,
}

@immutable
class SettingDef {
  const SettingDef(
    this.key,
    this.label,
    this.type,
    this.effect, {
    this.help = '',
    this.min = 0,
    this.max = 0,
    this.maxLen = 0,
    this.prefix,
    this.suffix,
    this.required = false,
    this.requiredIf,
  });

  final String key;
  final String label;
  final SettingType type;
  final SettingEffect effect;
  final String help;

  /// Whole-number range, for [SettingType.number].
  final int min;
  final int max;

  /// Longest text allowed, in characters (0 for no limit of its own).
  final int maxLen;
  final String? prefix;
  final String? suffix;

  /// Text that may not be blank.
  final bool required;

  /// Text that may not be blank while this switch is on.
  final String? requiredIf;

  bool get isText => type != SettingType.toggle;
}

enum SettingPreview { maintenance, announcement }

@immutable
class SettingGroup {
  const SettingGroup(
    this.title,
    this.desc,
    this.items, {
    required this.id,
    this.preview,
    this.note,
    this.connection = false,
  });

  /// Its address: `/settings?section=<id>`.
  final String id;

  /// Connects the app to another service, so it is listed under
  /// "Connections, change with care".
  final bool connection;

  final String title;
  final String desc;
  final List<SettingDef> items;
  final SettingPreview? preview;

  /// One extra line under the description.
  final String? note;
}

const settingGroups = <SettingGroup>[
  SettingGroup(
    'Free plans and Pro',
    'What people get before they subscribe, and what Pro adds.',
    [
      SettingDef(
        'freePlans',
        'Free plans for new users',
        SettingType.number,
        SettingEffect.firstPlan,
        help:
            'How many plans someone can create before being asked to '
            'subscribe. People who have already made a plan keep the number '
            'they have.',
        min: 0,
        max: 20,
        suffix: 'plans',
      ),
      SettingDef(
        'shareProOnly',
        'Sharing a shopping list is Pro only',
        SettingType.toggle,
        SettingEffect.live,
        help:
            'On: free users see the Pro offer when they tap Share. Off: '
            'everyone can share.',
      ),
    ],
    id: 'plans',
  ),
  SettingGroup(
    'Links and contact',
    'Shown on the Pro offer screen and in Profile.',
    [
      SettingDef(
        'termsUrl',
        'Terms of use link',
        SettingType.url,
        SettingEffect.live,
        maxLen: 300,
      ),
      SettingDef(
        'privacyUrl',
        'Privacy policy link',
        SettingType.url,
        SettingEffect.live,
        maxLen: 300,
      ),
      SettingDef(
        'supportEmail',
        'Support email',
        SettingType.email,
        SettingEffect.live,
        help: 'Where "Contact support" in the app sends people.',
        maxLen: 254,
      ),
    ],
    id: 'links',
  ),
  SettingGroup(
    'Plan creation limits',
    'How long the app waits for a plan, and how many times it tries.',
    [
      SettingDef(
        'timeout',
        'Give up after',
        SettingType.number,
        SettingEffect.live,
        help:
            'If a plan takes longer than this, the person sees "That took '
            'too long" and can try again. A failed plan never uses up a free '
            'plan.',
        min: 20,
        max: 120,
        suffix: 'seconds',
      ),
      SettingDef(
        'attempts',
        'Tries per plan',
        SettingType.number,
        SettingEffect.live,
        help:
            'How many times we ask the AI provider before giving up. More '
            'tries means fewer failures, but a longer wait and a higher '
            'cost.',
        min: 1,
        max: 4,
        suffix: 'tries',
      ),
      SettingDef(
        'dailyCap',
        'Most plans one person can create in a day',
        SettingType.number,
        SettingEffect.live,
        help:
            'Applies to everyone, including Pro members. It stops a single '
            'account running up a large AI bill. Most people create 1 or 2 '
            'plans a day.',
        min: 1,
        max: 50,
        suffix: 'plans a day',
      ),
      SettingDef(
        'dailyCapMsg',
        'Message when someone reaches the daily limit',
        SettingType.textarea,
        SettingEffect.live,
        help: 'Shown in the app instead of starting a new plan.',
        maxLen: 160,
        required: true,
      ),
      SettingDef(
        'spendWarn',
        'Warn me when AI spend in a month passes',
        SettingType.number,
        SettingEffect.console,
        help:
            'An estimate in US dollars, across all providers. Passing it '
            'adds a warning to Overview and AI provider. It never stops '
            'plans.',
        min: 1,
        max: 9999,
        prefix: r'$',
        suffix: 'a month',
      ),
    ],
    id: 'limits',
  ),
  SettingGroup(
    'App availability',
    'Pause the app for everyone, or ask people on old versions to update.',
    [
      SettingDef(
        'maint',
        'Maintenance mode',
        SettingType.toggle,
        SettingEffect.risk,
        help: 'On: nobody can use the app. They see the message below instead.',
      ),
      SettingDef(
        'maintMsg',
        'Maintenance message',
        SettingType.textarea,
        SettingEffect.live,
        maxLen: 160,
        required: true,
      ),
      SettingDef(
        'minVersion',
        'Oldest app version that still works',
        SettingType.version,
        SettingEffect.risk,
        // The newest version is added from the server's latestVersion.
        help:
            'People on an older version are asked to update before they can '
            'carry on.',
      ),
      SettingDef(
        'updateMsg',
        '"Please update" message',
        SettingType.textarea,
        SettingEffect.live,
        maxLen: 160,
        required: true,
      ),
    ],
    preview: SettingPreview.maintenance,
    note:
        'These settings only reach people on app version 2.0.0 or later. '
        'Older versions of the app do not read them.',
    id: 'availability',
  ),
  SettingGroup(
    'Announcement banner',
    'A short message at the top of the Plans screen. Use it sparingly.',
    [
      SettingDef(
        'annOn',
        'Show an announcement',
        SettingType.toggle,
        SettingEffect.live,
      ),
      SettingDef(
        'annMsg',
        'Announcement text',
        SettingType.textarea,
        SettingEffect.live,
        maxLen: 120,
        requiredIf: 'annOn',
      ),
    ],
    preview: SettingPreview.announcement,
    id: 'announcement',
  ),
  SettingGroup(
    'Subscription identifiers',
    'Advanced. These connect the app to RevenueCat, the service that '
        'handles Pro payments. They must match RevenueCat exactly, or people '
        'will not be able to buy or use Pro.',
    [
      SettingDef(
        'rcEntitlement',
        'Entitlement identifier',
        SettingType.ident,
        SettingEffect.risk,
        help: 'The name RevenueCat uses for "this person has Pro".',
        maxLen: 64,
      ),
      SettingDef(
        'rcPackage',
        'Package identifier',
        SettingType.ident,
        SettingEffect.risk,
        help: 'The subscription shown on the Pro offer screen.',
        maxLen: 64,
      ),
    ],
    id: 'subscription',
    connection: true,
  ),
];

/// App settings' sections, in order. Email sending has no settings of
/// its own here: it has its own server actions.
const settingSections = <SettingGroup>[
  ...settingGroups,
  SettingGroup(
    'Email sending',
    'Who sends the emails people get when they sign up, reset a password '
        'or are invited to this console.',
    [],
    id: emailSectionId,
    connection: true,
    note:
        'Changes here apply to the next email sent, about a minute after you '
        'save.',
  ),
];

const emailSectionId = 'email';

/// The section [id], or the first section when there is none by that name.
SettingGroup sectionById(String? id) => settingSections.firstWhere(
  (s) => s.id == id,
  orElse: () => settingSections.first,
);

/// The section that holds the setting [key].
SettingGroup sectionOf(String key) =>
    settingSections.firstWhere((s) => s.items.any((d) => d.key == key));

final List<SettingDef> settingDefs = List.unmodifiable([
  for (final g in settingGroups) ...g.items,
]);

/// The server-only setting that `minVersion` may not pass.
const latestVersionKey = 'latestVersion';
const latestVersionDefault = '2.0.0';

final _versionRe = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');
final _urlRe = RegExp(r'^https://[^\s/.]+\.[^\s]+$');
final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _identRe = RegExp(r'^[A-Za-z0-9_.-]+$');
final _digitsRe = RegExp(r'^\d+$');

/// -1, 0 or 1, or null when either is not three numbers with dots.
int? compareVersions(String a, String b) {
  final pa = _versionRe.firstMatch(a.trim());
  final pb = _versionRe.firstMatch(b.trim());
  if (pa == null || pb == null) return null;
  for (var i = 1; i <= 3; i++) {
    final d = int.parse(pa.group(i)!) - int.parse(pb.group(i)!);
    if (d != 0) return d < 0 ? -1 : 1;
  }
  return 0;
}

/// The whole number typed in a number field, or null when it is not one.
int? numberOf(Object? draft) {
  final text = '${draft ?? ''}'.trim();
  return _digitsRe.hasMatch(text) ? int.tryParse(text) : null;
}

/// What a field starts as for a saved value: a bool for a switch, the text
/// to type over for everything else.
Object draftOf(SettingDef def, Object? saved) => switch (def.type) {
  SettingType.toggle => saved == true,
  SettingType.number => saved is num ? '${saved.toInt()}' : '${saved ?? ''}',
  _ => saved is String ? saved : '${saved ?? ''}',
};

/// Whether a field's value differs from the saved one.
bool isChanged(SettingDef def, Object? draft, Object? saved) =>
    switch (def.type) {
      SettingType.toggle => (draft == true) != (saved == true),
      SettingType.number =>
        numberOf(draft) == null ||
            numberOf(draft) != numberOf(draftOf(def, saved)),
      _ => draft != draftOf(def, saved),
    };

/// The value to send to the server for a field that has passed [validate].
Object valueOf(SettingDef def, Object? draft) => switch (def.type) {
  SettingType.toggle => draft == true,
  SettingType.number => numberOf(draft) ?? 0,
  _ => '${draft ?? ''}',
};

/// Checks one field. [drafts] is every field as it is on screen (rules
/// that look at another setting see what is typed there). Returns the
/// message to show, or null when the value is fine. Messages and limits
/// are the server's.
String? validate(
  SettingDef def,
  Map<String, Object?> drafts, {
  String latestVersion = latestVersionDefault,
}) {
  final draft = drafts[def.key];
  final text = draft is String ? draft : '';
  switch (def.type) {
    case SettingType.toggle:
      return null;
    case SettingType.number:
      final n = numberOf(draft);
      if (n == null || n < def.min || n > def.max) {
        return 'Enter a whole number from ${def.min} to ${def.max}';
      }
      return null;
    case SettingType.url:
      if (text.isEmpty) return null;
      if (!_urlRe.hasMatch(text) || text.length > def.maxLen) {
        return 'Enter a full web address that starts with https://';
      }
      return null;
    case SettingType.email:
      if (text.isEmpty) return null;
      if (!_emailRe.hasMatch(text) || text.length > def.maxLen) {
        return 'Enter an email address, like help@example.com';
      }
      return null;
    case SettingType.textarea:
      if (text.length > def.maxLen) {
        return 'Use ${def.maxLen} characters or fewer';
      }
      if (text.trim().isEmpty) {
        if (def.required) return 'Write the message people will see';
        if (def.requiredIf != null && drafts[def.requiredIf] == true) {
          return 'Write the announcement, or turn it off';
        }
      }
      return null;
    case SettingType.version:
      if (!_versionRe.hasMatch(text)) {
        return 'Use three numbers with dots, like 2.0.0';
      }
      final latest = _versionRe.hasMatch(latestVersion)
          ? latestVersion
          : latestVersionDefault;
      if (compareVersions(text, latest) == 1) {
        return 'This is newer than the newest version in the stores '
            '($latest). Everyone would be locked out.';
      }
      return null;
    case SettingType.ident:
      if (!_identRe.hasMatch(text) || text.length > def.maxLen) {
        return 'Use letters, numbers, dots, dashes and underscores only, '
            'with no spaces';
      }
      return null;
  }
}

/// A value as the page words it: "On", "60 seconds", "$15 a month",
/// "(empty)". [value] is a saved value or a field's draft.
String showValue(SettingDef def, Object? value) {
  if (def.type == SettingType.toggle) return value == true ? 'On' : 'Off';
  final text = value is num ? '${value.toInt()}' : '${value ?? ''}';
  if (text.isEmpty) return '(empty)';
  final suffix = def.suffix;
  return suffix == null ? text : '${def.prefix ?? ''}$text $suffix';
}

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "today", "yesterday", "5 days ago", then the date.
String agoText(DateTime at, DateTime now) {
  final a = at.toLocal();
  final n = now.toLocal();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(a.year, a.month, a.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 14) return '$days days ago';
  return '${a.day} ${_months[a.month - 1]} ${a.year}';
}
