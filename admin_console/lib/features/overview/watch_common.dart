import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// What Overview, Analytics and Plan health share: the day-range switch,
/// number and date wording, chart buckets and a few small layout pieces.

/// The time period chosen on Overview or Analytics. One choice for both,
/// as in the mockup.
final watchRangeProvider = StateProvider<int>((ref) => 30);

/// The 7 / 30 / 90 days switch in the page header.
class RangeSwitch extends ConsumerWidget {
  const RangeSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AcSegmented<int>(
    label: 'Time period',
    options: const [(7, '7 days'), (30, '30 days'), (90, '90 days')],
    value: ref.watch(watchRangeProvider),
    onChanged: (d) => ref.read(watchRangeProvider.notifier).state = d,
  );
}

/// After a failed call: a session that is no longer good enough is
/// re-read, so the router can send the person to sign-in or set-up.
void recheckIfSignedOut(WidgetRef ref, Object error) {
  if (error is ApiFailure &&
      (error.code == 'mfa_required' || error.code == 'unauthenticated')) {
    ref.read(sessionProvider).recheck(error);
  }
}

// ------------------------------------------------------------ wording

/// 12345 as "12,345".
String fmtInt(num n) {
  final s = n.round().abs().toString();
  final out = StringBuffer(n.round() < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

String fmtMoney(num n) => '\$${n.toStringAsFixed(2)}';

/// One decimal place, without a trailing ".0" ("98.9", "14").
String fmtOneDp(num n) {
  final s = n.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

String plural(int n, String word) => '${fmtInt(n)} $word${n == 1 ? '' : 's'}';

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
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dayShort(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String dayFull(DateTime d) => '${dayShort(d)} ${d.year}';
String dayLong(DateTime d) => '${_weekdays[d.weekday - 1]} ${dayShort(d)}';
String clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// "Today, 18:21", "Yesterday, 21:05" or "21 Nov 2026, 19:44", in the
/// browser's own time zone.
String whenText(DateTime? at, {DateTime? now}) {
  if (at == null) return '–';
  final t = at.toLocal();
  final n = (now ?? DateTime.now()).toLocal();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(t.year, t.month, t.day)).inDays;
  final day = days == 0
      ? 'Today'
      : days == 1
      ? 'Yesterday'
      : dayFull(t);
  return '$day, ${clock(t)}';
}

/// "2 minutes ago", "3 hours ago", or the date once it is over a day.
String agoText(DateTime at, {DateTime? now}) {
  final gap = (now ?? DateTime.now()).difference(at);
  if (gap.inMinutes < 1) return 'less than a minute ago';
  if (gap.inMinutes < 60) {
    return '${gap.inMinutes} minute${gap.inMinutes == 1 ? '' : 's'} ago';
  }
  if (gap.inHours < 24) {
    return '${gap.inHours} hour${gap.inHours == 1 ? '' : 's'} ago';
  }
  return 'on ${dayFull(at.toLocal())}';
}

// ------------------------------------------------------------- charts

/// One bar: a day, or a week once the period is longer than a month.
@immutable
class ChartBucket {
  const ChartBucket(this.value, this.label, this.tip);

  final double value;

  /// Under the axis: "23 Nov".
  final String label;

  /// In the readout: "Mon 23 Nov" or "Week from 17 Nov".
  final String tip;
}

/// Days as they come for up to a month; weeks (counted back from the last
/// day) for anything longer, as the mockup does for 90 days. [mean]
/// averages a week's days instead of adding them (rates).
List<ChartBucket> bucketPoints(List<Point> points, {bool mean = false}) {
  DateTime? dayOf(Point p) => DateTime.tryParse(p.day);
  if (points.length <= 31) {
    return [
      for (final p in points)
        ChartBucket(
          p.v,
          dayOf(p) == null ? p.day : dayShort(dayOf(p)!),
          dayOf(p) == null ? p.day : dayLong(dayOf(p)!),
        ),
    ];
  }
  final out = <ChartBucket>[];
  for (var end = points.length; end > 0; end -= 7) {
    final start = end - 7 < 0 ? 0 : end - 7;
    final week = points.sublist(start, end);
    final total = week.fold<double>(0, (a, p) => a + p.v);
    final first = dayOf(week.first);
    final name = first == null ? week.first.day : dayShort(first);
    out.insert(
      0,
      ChartBucket(
        mean ? (total / week.length * 10).round() / 10 : total,
        name,
        'Week from $name',
      ),
    );
  }
  return out;
}

/// "1,204 sign-ups in 30 days, about 40 a day. Busiest: Sun 22 Nov (61)."
String seriesSummary(List<ChartBucket> buckets, String unit, int days) {
  if (buckets.isEmpty) return 'No $unit in $days days.';
  final total = buckets.fold<double>(0, (a, b) => a + b.value);
  final best = buckets.reduce((a, b) => b.value > a.value ? b : a);
  return '${fmtInt(total)} $unit in $days days, about '
      '${fmtInt(total / days)} a day. Busiest: '
      '${best.tip.replaceFirst('Week from', 'week from')} '
      '(${fmtInt(best.value)}).';
}

bool allZero(List<Point> points) => points.every((p) => p.v == 0);

/// A bar chart with the mockup's text alternative: [summary] is printed
/// above the bars and read out, with [label] saying what the chart is.
class SeriesChart extends StatelessWidget {
  const SeriesChart({
    super.key,
    required this.label,
    required this.buckets,
    required this.unit,
    required this.summary,
    this.percent = false,
  });

  final String label;
  final List<ChartBucket> buckets;

  /// After a bar's value in the readout: "sign-ups", "of plans failed".
  final String unit;
  final String summary;

  /// Values are percentages: drawn in the error colour with a % axis.
  final bool percent;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: AcBarChart(
      summary: summary,
      suffix: percent ? '%' : '',
      error: percent,
      bars: [
        for (final b in buckets)
          AcBar(
            value: b.value,
            label: b.label,
            tip:
                '${b.tip}: '
                '${percent ? '${fmtOneDp(b.value)}%' : fmtInt(b.value)} $unit',
          ),
      ],
    ),
  );
}

// ------------------------------------------------------------- layout

/// A panel's heading row that wraps: the title (and lead) on the left,
/// [trailing] on the right, or underneath when there is no room.
class PanelHead extends StatelessWidget {
  const PanelHead({
    super.key,
    required this.title,
    this.lead,
    this.trailing,
    this.flush = false,
  });

  final String title;
  final String? lead;
  final Widget? trailing;

  /// Inside an `AcPanel(flush: true)`: brings its own side padding.
  final bool flush;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final lead = this.lead;
    final trailing = this.trailing;
    final double pad = AcBreakpoints.stacked(context) ? 18 : 24;
    return Padding(
      padding: flush
          ? EdgeInsets.fromLTRB(pad, pad - 4, pad, 8)
          : const EdgeInsets.only(bottom: 16),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: VtText.titleS.copyWith(color: c.ink),
                  ),
                ),
                if (lead != null) ...[
                  const SizedBox(height: 4),
                  Text(lead, style: VtText.body.copyWith(color: c.muted)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A rounded track with a filled share, 0 to 1 (funnel steps and ranked
/// lists). Decorative: the number is always printed beside it.
class ShareTrack extends StatelessWidget {
  const ShareTrack(this.share, {super.key, this.height = 12});

  final double share;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final value = share.isNaN ? 0.0 : share.clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.sunken,
                    borderRadius: BorderRadius.circular(VtRadius.full),
                  ),
                ),
              ),
              if (value > 0)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: box.maxWidth * value < 4 && box.maxWidth >= 4
                      ? 4
                      : box.maxWidth * value,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.brand,
                      borderRadius: BorderRadius.circular(VtRadius.full),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A stat cell that goes somewhere, announced as a button.
class LinkedStat extends StatelessWidget {
  const LinkedStat({
    super.key,
    required this.label,
    required this.value,
    required this.sub,
    required this.onTap,
  });

  final String label;
  final String value;
  final Widget sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: AcStatCell(label: label, value: value, sub: sub, onTap: onTap),
  );
}
