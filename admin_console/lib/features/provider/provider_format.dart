/// How the AI provider page words numbers, money and times.
library;

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String monthName(DateTime t) => _months[t.month - 1];
String _mon(DateTime t) => _months[t.month - 1].substring(0, 3);
String _two(int n) => n.toString().padLeft(2, '0');

/// "$14.21".
String money(num n) => '\$${n.toStringAsFixed(2)}';

/// "11,840".
String count(num n) {
  final digits = n.round().abs().toString();
  final out = StringBuffer(n.round() < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// "35 million", "1.2 million", or the plain count below a million.
String bigCount(num n) => n >= 1e6
    ? '${(n / 1e6).toStringAsFixed(n >= 1e7 ? 0 : 1)} million'
    : count(n);

/// What one plan costs: "$0.0021" under a cent, "$0.04" otherwise.
String planCost(double cost) =>
    cost < 0.01 ? '\$${cost.toStringAsFixed(4)}' : money(cost);

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

int _daysBetween(DateTime at, DateTime now) {
  final a = at.toLocal();
  final n = now.toLocal();
  return DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(a.year, a.month, a.day)).inDays;
}

/// "today", "yesterday", "5 days ago", then the date.
String agoText(DateTime at, DateTime now) {
  final days = _daysBetween(at, now);
  final a = at.toLocal();
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 14) return '$days days ago';
  return '${a.day} ${_mon(a)} ${a.year}';
}

/// "Today, 14:08", "Yesterday, 17:03", "14 Nov 2026, 10:22".
String whenText(DateTime at, DateTime now) {
  final a = at.toLocal();
  final time = '${_two(a.hour)}:${_two(a.minute)}';
  final days = _daysBetween(at, now);
  if (days <= 0) return 'Today, $time';
  if (days == 1) return 'Yesterday, $time';
  return '${a.day} ${_mon(a)} ${a.year}, $time';
}

/// "5 hours 12 minutes", "40 minutes", "less than a minute".
String durationText(Duration d) {
  if (d.inMinutes < 1) return 'less than a minute';
  final h = d.inHours;
  final m = d.inMinutes % 60;
  return [
    if (h > 0) plural(h, 'hour'),
    if (m > 0) plural(m, 'minute'),
  ].join(' ');
}

/// "21:30 UTC".
String utcTime(DateTime t) {
  final u = t.toUtc();
  return '${_two(u.hour)}:${_two(u.minute)} UTC';
}

/// A reply time: "1.9" from 1,900 milliseconds.
String seconds(int ms) => (ms / 1000).toStringAsFixed(1);
