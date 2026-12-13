import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../overview/watch_common.dart';

/// Analytics: sign-ups and plans over time, the path from sign-up to
/// subscriber, what people ask for, and how often plans fail. Read-only
/// for every role.
class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key});

  static const sourcesNote =
      "Sign-ups, plans and choices come from the app's own database. "
      'Subscriber numbers come from RevenueCat, the service that handles '
      'payments, and can be up to an hour behind.';

  static const proUnavailable =
      'Not available yet. Subscriber numbers appear once RevenueCat is '
      'connected.';

  /// "On average, 1.8% of plan requests failed each day over 30 days.
  /// Worst: Fri 13 Nov (13%)."
  static String failSummary(List<Point> rates, int days) {
    if (rates.isEmpty || allZero(rates)) {
      return 'No failed plan requests in $days days.';
    }
    final mean = rates.fold<double>(0, (a, p) => a + p.v) / rates.length;
    final worst = rates.reduce((a, b) => b.v > a.v ? b : a);
    final day = DateTime.tryParse(worst.day);
    return 'On average, ${fmtOneDp(mean)}% of plan requests failed each day '
        'over $days days. Worst: ${day == null ? worst.day : dayLong(day)} '
        '(${fmtOneDp(worst.v)}%).';
  }

  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  Analytics? _data;
  int _days = 30;
  bool _failed = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    final days = ref.read(watchRangeProvider);
    setState(() {
      _data = null;
      _failed = false;
    });
    try {
      final data = Analytics.fromJson(
        await ref.read(adminApiProvider).call<Json>('analytics.get', {
          'days': days,
        }),
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = data;
        _days = days;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      recheckIfSignedOut(ref, e);
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(watchRangeProvider, (_, _) => _load());
    final (title, lead) = pageHeads['/analytics']!;
    final data = _data;
    return AcPage(
      title: title,
      lead: lead,
      actions: const [RangeSwitch()],
      child: _failed
          ? AcPageState.error(onRetry: _load)
          : data == null
          ? const AcPageState.loading()
          : _isEmpty(data)
          ? const AcPageState.empty(
              icon: Icons.bar_chart,
              title: 'No numbers yet',
              text:
                  'Analytics fills in as people sign up and create plans. '
                  'Check back after your first few users.',
            )
          : _content(context, data),
    );
  }

  bool _isEmpty(Analytics a) =>
      allZero(a.signups) && allZero(a.plans) && a.funnel.signedUp == 0;

  Widget _content(BuildContext context, Analytics a) {
    final c = context.vt;
    final single = MediaQuery.sizeOf(context).width < AcBreakpoints.drawer;
    final signups = _seriesPanel(
      'Sign-ups over time',
      'Sign-ups over the last $_days days',
      a.signups,
      'sign-ups',
    );
    final plans = _seriesPanel(
      'Plans created over time',
      'Plans created over the last $_days days',
      a.plans,
      'plans',
    );
    final rates = bucketPoints(a.failRate, mean: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (single) ...[
          signups,
          const SizedBox(height: VtSpace.x6),
          plans,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: signups),
              const SizedBox(width: VtSpace.x6),
              Expanded(child: plans),
            ],
          ),
        const SizedBox(height: VtSpace.x6),
        _funnelPanel(context, a.funnel),
        const SizedBox(height: VtSpace.x6),
        _askedForPanel(context, a, single),
        const SizedBox(height: VtSpace.x6),
        AcPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              PanelHead(
                title: 'Plans that failed',
                lead:
                    'The share of plan requests that ended in an error '
                    'instead of a plan.',
                trailing: AcLink(
                  'See recent failures',
                  onPressed: () => context.go('/health'),
                ),
              ),
              if (a.failRate.isEmpty)
                Text(
                  'No plan requests yet.',
                  style: VtText.body.copyWith(color: c.muted),
                )
              else
                SeriesChart(
                  label: 'Failure rate over the last $_days days',
                  buckets: rates,
                  unit: 'of plans failed',
                  percent: true,
                  summary: AnalyticsPage.failSummary(a.failRate, _days),
                ),
            ],
          ),
        ),
        const SizedBox(height: VtSpace.x4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Text(
            AnalyticsPage.sourcesNote,
            style: VtText.caption.copyWith(color: c.muted),
          ),
        ),
      ],
    );
  }

  Widget _seriesPanel(
    String title,
    String label,
    List<Point> points,
    String unit,
  ) {
    final buckets = bucketPoints(points);
    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelHead(title: title),
          SeriesChart(
            label: label,
            buckets: buckets,
            unit: unit,
            summary: seriesSummary(buckets, unit, _days),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ funnel

  Widget _funnelPanel(BuildContext context, Funnel f) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    const db = "From the app's database";
    final steps = <(String name, String source, int? count)>[
      ('Signed up', db, f.signedUp),
      ('Created their first plan', db, f.firstPlan),
      ('Used all their free plans', db, f.usedAllFree),
      ('Subscribed to Pro', 'From RevenueCat', f.subscribed),
    ];
    final first = f.signedUp;
    final subscribed = f.subscribed;

    // Where the most people are lost, among the steps we have numbers for.
    String? drop;
    const places = [
      'signing up',
      'the first plan',
      'the last free plan',
      'subscribing',
    ];
    var worst = 2.0;
    for (var i = 1; i < steps.length; i++) {
      final now = steps[i].$3, before = steps[i - 1].$3;
      if (now == null || before == null || before == 0) continue;
      if (now / before < worst) {
        worst = now / before;
        drop = 'The biggest drop is between ${places[i - 1]} and ${places[i]}.';
      }
    }

    Widget step(int i) {
      final (name, source, count) = steps[i];
      final before = i == 0 ? null : steps[i - 1].$3;
      final title = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${i + 1}. $name',
            style: VtText.label.copyWith(color: c.ink, height: 1.5),
          ),
          Text(source, style: VtText.caption.copyWith(color: c.muted)),
        ],
      );
      final number = Text(
        count == null ? '–' : fmtInt(count),
        textAlign: TextAlign.right,
        style: VtText.titleS.copyWith(
          color: c.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      final track = ShareTrack(count == null || first == 0 ? 0 : count / first);
      final String? note = count == null
          ? AnalyticsPage.proUnavailable
          : i == 0
          ? null
          : before == null || before == 0 || first == 0
          ? null
          : '${(count / before * 100).round()}% of the step before, '
                '${(count / first * 100).round()}% of all sign-ups';
      final noteText = note == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(note, style: VtText.caption.copyWith(color: c.muted)),
            );
      return Semantics(
        container: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(child: title),
                        const SizedBox(width: VtSpace.x4),
                        number,
                      ],
                    ),
                    const SizedBox(height: 4),
                    track,
                    ?noteText,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 230, child: title),
                    const SizedBox(width: VtSpace.x4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 24,
                            child: Row(
                              children: [
                                Expanded(child: track),
                                const SizedBox(width: VtSpace.x4),
                                SizedBox(width: 84, child: number),
                              ],
                            ),
                          ),
                          ?noteText,
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      );
    }

    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelHead(
            title: 'From sign-up to subscriber',
            lead:
                'Of the ${fmtInt(first)} people who signed up in the last '
                '$_days days, how many reached each step.'
                '${drop == null ? '' : ' $drop'}',
            trailing: subscribed == null || first == 0
                ? null
                : AcPill(
                    '${(subscribed / first * 100).toStringAsFixed(1)}% of '
                    'sign-ups subscribed',
                    tone: AcTone.ok,
                  ),
          ),
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
            step(i),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------- what people ask

  Widget _askedForPanel(BuildContext context, Analytics a, bool single) {
    final c = context.vt;
    final plans = a.plans.fold<double>(0, (s, p) => s + p.v).round();

    Widget rank(String title, List<Bar> bars) {
      final sum = bars.fold<int>(0, (s, b) => s + b.v);
      // Each list covers every plan in the period, so its own total is
      // the whole; the period's plan count is used when it is larger.
      final whole = plans > sum ? plans : sum;
      final top = bars.fold<int>(0, (m, b) => b.v > m ? b.v : m);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: VtText.label.copyWith(color: c.ink, height: 1.5),
            ),
          ),
          const SizedBox(height: VtSpace.x2),
          if (bars.isEmpty || whole == 0)
            Text(
              'No plans in this period.',
              style: VtText.caption.copyWith(color: c.muted),
            )
          else
            for (final b in bars)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            b.label,
                            style: VtText.body.copyWith(color: c.ink),
                          ),
                        ),
                        const SizedBox(width: VtSpace.x3),
                        Text(
                          '${(b.v / whole * 100).round()}%',
                          style: VtText.label.copyWith(
                            color: c.ink,
                            height: 1.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    ShareTrack(top == 0 ? 0 : b.v / top, height: 8),
                  ],
                ),
              ),
        ],
      );
    }

    final lists = [
      rank('Diet', a.diets),
      rank('Goal', a.goals),
      rank('Household size', a.households),
    ];
    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelHead(
            title: 'What people ask for',
            lead:
                'Share of the ${fmtInt(plans)} plans created in the last '
                '$_days days.',
          ),
          if (single)
            for (final (i, l) in lists.indexed) ...[
              if (i > 0) const SizedBox(height: VtSpace.x6),
              l,
            ]
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, l) in lists.indexed) ...[
                  if (i > 0) const SizedBox(width: VtSpace.x10),
                  Expanded(child: l),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
