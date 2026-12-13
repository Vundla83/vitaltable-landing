import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'status_band.dart';
import 'watch_common.dart';

/// Overview: is plan creation working, the key numbers for the chosen
/// period, what needs the admin's attention and the latest changes.
/// Nothing here changes anything, so every role sees the same page.
class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});

  /// The navigation dots for an attention list: each item that is not
  /// just information marks its page, and Plan health follows the status.
  static Map<String, String> dotsFor(List<Attention> items, String state) {
    final dots = <String, String>{};
    for (final a in items) {
      if (a.tone != 'warn' && a.tone != 'bad') continue;
      final route = '/${a.go}';
      dots[route] = dots[route] == 'bad' || a.tone == 'bad' ? 'bad' : 'warn';
    }
    if (state == 'down') dots['/health'] = 'bad';
    if (state == 'covered') dots['/health'] = 'warn';
    return dots;
  }

  /// Where an attention item's link goes. A provider item carries the
  /// provider to open in `sel`.
  static String routeFor(Attention a) {
    final sel = a.sel;
    return a.go == 'provider' && sel != null && sel.isNotEmpty
        ? '/provider?sel=${Uri.encodeQueryComponent(sel)}'
        : '/${a.go}';
  }

  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
  Overview? _data;
  int _days = 30;
  DateTime? _loadedAt;
  bool _failed = false;
  int _seq = 0;
  bool _chartPlans = false;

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
      final data = Overview.fromJson(
        await ref.read(adminApiProvider).call<Json>('overview.get', {
          'days': days,
        }),
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = data;
        _days = days;
        _loadedAt = DateTime.now();
      });
      ref.read(navAttentionProvider.notifier).state = OverviewPage.dotsFor(
        data.attention,
        data.status.state,
      );
    } catch (e) {
      if (!mounted || seq != _seq) return;
      recheckIfSignedOut(ref, e);
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(watchRangeProvider, (_, _) => _load());
    final (title, lead) = pageHeads['/overview']!;
    final data = _data;
    final at = _loadedAt;
    return AcPage(
      title: title,
      lead: data != null && at != null
          ? '$lead Updated at ${clock(at)} today.'
          : lead,
      actions: const [RangeSwitch()],
      child: _failed
          ? AcPageState.error(onRetry: _load)
          : data == null
          ? const AcPageState.loading()
          : _content(context, data),
    );
  }

  Widget _content(BuildContext context, Overview o) {
    final width = MediaQuery.sizeOf(context).width;
    final chart = _chartPanel(o);
    final attention = _attentionPanel(context, o.attention);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatusBand(status: o.status, onOpen: (route) => context.go(route)),
        const SizedBox(height: VtSpace.x6),
        Semantics(
          container: true,
          label: 'Key numbers',
          child: AcLedger(
            columns: width >= 1400 ? 6 : 3,
            children: _cells(context, o.cells),
          ),
        ),
        const SizedBox(height: VtSpace.x6),
        if (width <= 1180) ...[
          chart,
          const SizedBox(height: VtSpace.x6),
          attention,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: chart),
              const SizedBox(width: VtSpace.x6),
              Expanded(child: attention),
            ],
          ),
        const SizedBox(height: VtSpace.x6),
        _latestPanel(context, o.latest),
      ],
    );
  }

  List<Widget> _cells(BuildContext context, OverviewCells x) {
    final c = context.vt;
    void go(String route) => context.go(route);
    final pro = x.pro;
    return [
      LinkedStat(
        label: 'New sign-ups',
        value: fmtInt(x.signups),
        sub: _Delta(x.signups, x.signupsPrev, _days),
        onTap: () => go('/analytics'),
      ),
      LinkedStat(
        label: 'Plans created',
        value: fmtInt(x.plans),
        sub: _Delta(x.plans, x.plansPrev, _days),
        onTap: () => go('/analytics'),
      ),
      LinkedStat(
        label: 'Used all their free plans',
        value: fmtInt(x.usedAllFree),
        sub: Text('${x.usedAllFreePct.round()}% of new sign-ups'),
        onTap: () => go('/analytics'),
      ),
      LinkedStat(
        label: 'Pro subscribers',
        value: pro == null ? '–' : fmtInt(pro),
        sub: Text(
          pro == null
              ? 'Not available until RevenueCat is connected'
              : '${fmtInt(x.proJoined ?? 0)} joined in these $_days days',
        ),
        onTap: () => go('/analytics'),
      ),
      LinkedStat(
        label: 'Plans that failed',
        value: fmtInt(x.failed),
        sub: Text(
          x.plans + x.failed > 0
              ? '${x.failedPct.toStringAsFixed(1)}% of attempts'
              : 'No attempts yet',
          style: TextStyle(color: c.muted),
        ),
        onTap: () => go('/health'),
      ),
      LinkedStat(
        label: 'AI requests today',
        value: fmtInt(x.aiRequestsToday),
        sub: Text('About ${fmtMoney(x.aiCostToday)} so far'),
        onTap: () => go('/provider'),
      ),
    ];
  }

  Widget _chartPanel(Overview o) {
    final plans = _chartPlans;
    final name = plans ? 'Plans created' : 'Sign-ups';
    final unit = plans ? 'plans' : 'sign-ups';
    final points = plans ? o.plans : o.signups;
    final buckets = bucketPoints(points);
    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelHead(
            title: '$name, last $_days days',
            trailing: AcSegmented<bool>(
              label: 'What to chart',
              options: const [(false, 'Sign-ups'), (true, 'Plans created')],
              value: plans,
              onChanged: (v) => setState(() => _chartPlans = v),
            ),
          ),
          if (points.isEmpty || allZero(points))
            const AcStateBlock(
              icon: Icons.bar_chart,
              title: 'Nothing to chart yet',
              text:
                  'Once people start signing up, each day shows as a bar '
                  'here.',
            )
          else
            SeriesChart(
              label: '$name over the last $_days days',
              buckets: buckets,
              unit: unit,
              summary: seriesSummary(buckets, unit, _days),
            ),
        ],
      ),
    );
  }

  Widget _attentionPanel(BuildContext context, List<Attention> items) {
    final c = context.vt;
    Widget row(IconData icon, Color color, List<Widget> body) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: ExcludeSemantics(child: Icon(icon, size: 22, color: color)),
          ),
          const SizedBox(width: VtSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: body,
            ),
          ),
        ],
      ),
    );

    final rows = items.isEmpty
        ? [
            row(Icons.check, c.brand, [
              Text(
                'Nothing needs you right now.',
                style: VtText.body.copyWith(color: c.ink),
              ),
              Text(
                'Problems with keys, allowances and invites show up here.',
                style: VtText.caption.copyWith(color: c.muted),
              ),
            ]),
          ]
        : [
            for (final a in items)
              row(
                switch (a.tone) {
                  'bad' => Icons.error_outline,
                  'warn' => Icons.warning_amber_rounded,
                  _ => Icons.info_outline,
                },
                switch (a.tone) {
                  'bad' => c.error,
                  'warn' => c.caution,
                  _ => c.muted,
                },
                [
                  Semantics(
                    label: switch (a.tone) {
                      'bad' => 'Problem: ${a.text}',
                      'warn' => 'Warning: ${a.text}',
                      _ => null,
                    },
                    excludeSemantics: a.tone == 'bad' || a.tone == 'warn',
                    child: Text(
                      a.text,
                      style: VtText.body.copyWith(color: c.ink),
                    ),
                  ),
                  AcLink(
                    a.linkLabel,
                    small: true,
                    onPressed: () => context.go(OverviewPage.routeFor(a)),
                  ),
                ],
              ),
          ];

    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const PanelHead(title: 'Needs your attention'),
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
            r,
          ],
        ],
      ),
    );
  }

  Widget _latestPanel(BuildContext context, List<LogRow> latest) {
    final c = context.vt;
    final rows = latest.take(5).toList();
    final double pad = AcBreakpoints.stacked(context) ? 18 : 24;
    return AcPanel(
      flush: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          PanelHead(
            flush: true,
            title: 'Latest changes',
            trailing: AcLink(
              'See the full activity log',
              onPressed: () => context.go('/activity'),
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 20),
              child: Text(
                'No changes yet. Anything an admin changes is listed here.',
                style: VtText.body.copyWith(color: c.muted),
              ),
            )
          else
            AcDataTable(
              columns: const [
                AcColumn('When', flex: 2),
                AcColumn('Who', flex: 2),
                AcColumn('What changed', flex: 6, primary: true),
              ],
              rows: [
                for (final l in rows)
                  AcTableRow(
                    cells: [
                      Text(whenText(l.at), style: TextStyle(color: c.muted)),
                      Text(l.who),
                      Text(l.summary),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// "Up 8% on the 30 days before", coloured by direction. More is better
/// for both numbers it is used on.
class _Delta extends StatelessWidget {
  const _Delta(this.current, this.previous, this.days);

  final int current;
  final int previous;
  final int days;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    if (previous == 0) return const Text('No earlier numbers to compare');
    final pct = ((current - previous) / previous * 100).round();
    if (pct == 0) return Text('Same as the $days days before');
    final up = pct > 0;
    final color = up ? c.brand : c.error;
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                up ? Icons.arrow_upward : Icons.arrow_downward,
                size: 14,
                color: color,
              ),
            ),
          ),
          TextSpan(
            text:
                '${up ? 'Up' : 'Down'} ${pct.abs()}% on the $days days before',
          ),
        ],
      ),
      style: TextStyle(color: color),
    );
  }
}
