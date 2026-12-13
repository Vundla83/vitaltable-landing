import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../overview/watch_common.dart';

/// Plan health: whether plans are being created, how long people wait,
/// the services the app depends on, and the plan requests that failed in
/// the last 7 days. Read-only for every role.
class HealthPage extends ConsumerStatefulWidget {
  const HealthPage({super.key});

  static const failuresLead =
      'The last 7 days. A failed request never uses up one of the '
      "person's free plans.";
  static const filterFailed = "We couldn't load those failed requests.";

  /// The names people know the providers by.
  static String providerName(String id) => switch (id) {
    'gemini' => 'Gemini',
    'claude' => 'Claude',
    'openai' => 'OpenAI',
    'cloudflare' => 'Cloudflare Workers AI',
    _ => id,
  };

  static String rightNow(String state) => switch (state) {
    'down' => 'Failing',
    'covered' => 'Covered by the fallback',
    _ => 'Working normally',
  };

  @override
  ConsumerState<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends ConsumerState<HealthPage> {
  Health? _data;
  bool _failed = false;
  int _seq = 0;

  /// The reason chips, from the last load that was not filtered.
  List<FailureReason> _reasons = const [];

  /// The chosen reason, or null for all.
  String? _reason;

  /// The reason being fetched (shown as chosen while it loads).
  String? _wanted;
  bool _filtering = false;
  bool _filterFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Health> _fetch(String? reason) async => Health.fromJson(
    await ref.read(adminApiProvider).call<Json>('health.get', {
      'reason': ?reason,
    }),
  );

  void _publish(Health h) {
    final dots = {...ref.read(navAttentionProvider)};
    switch (h.status.state) {
      case 'down':
        dots['/health'] = 'bad';
      case 'covered':
        dots['/health'] = 'warn';
      default:
        dots.remove('/health');
    }
    ref.read(navAttentionProvider.notifier).state = dots;
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _data = null;
      _failed = false;
      _reason = null;
      _wanted = null;
      _filtering = false;
      _filterFailed = false;
    });
    try {
      final data = await _fetch(null);
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = data;
        _reasons = data.reasons;
      });
      _publish(data);
    } catch (e) {
      if (!mounted || seq != _seq) return;
      recheckIfSignedOut(ref, e);
      setState(() => _failed = true);
    }
  }

  Future<void> _filter(String? reason) async {
    if (_filtering && reason == _wanted) return;
    if (!_filtering && !_filterFailed && reason == _reason) return;
    final seq = ++_seq;
    setState(() {
      _wanted = reason;
      _filtering = true;
      _filterFailed = false;
    });
    try {
      final data = await _fetch(reason);
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = data;
        _reason = reason;
        _filtering = false;
        if (reason == null) _reasons = data.reasons;
      });
      _publish(data);
    } catch (e) {
      if (!mounted || seq != _seq) return;
      recheckIfSignedOut(ref, e);
      // The rows on screen still belong to the earlier choice, so the
      // chips go back to it; "Try again" asks for the new one once more.
      setState(() {
        _filtering = false;
        _filterFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, lead) = pageHeads['/health']!;
    final data = _data;
    return AcPage(
      title: title,
      lead: lead,
      child: _failed
          ? AcPageState.error(onRetry: _load)
          : data == null
          ? const AcPageState.loading()
          : _content(context, data),
    );
  }

  Widget _content(BuildContext context, Health h) {
    final c = context.vt;
    final s = h.status;
    final width = MediaQuery.sizeOf(context).width;
    final last = s.lastPlanAt;
    final wait = s.typicalWaitS;
    final firstTime = s.firstTimePct;
    final noFailures = h.failures.isEmpty && _reason == null && !_filtering;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.state != 'ok') ...[
          AcBanner(
            s.detail,
            lead: s.headline.endsWith('.') ? s.headline : '${s.headline}.',
            kind: s.state == 'down' ? AcBannerKind.error : AcBannerKind.caution,
            action: AcLink(
              'Open AI provider',
              onPressed: () => context.go('/provider'),
            ),
          ),
          const SizedBox(height: VtSpace.x5),
        ],
        AcLedger(
          columns: width <= AcBreakpoints.gateSplit ? 2 : 3,
          children: [
            _TextStat(
              label: 'Right now',
              value: HealthPage.rightNow(s.state),
              sub: last == null
                  ? 'No plans requested yet'
                  : s.state == 'down'
                  ? 'No plan created since ${_since(last)}'
                  : 'Last plan created ${agoText(last)}',
            ),
            AcStatCell(
              label: 'Typical wait for a plan',
              value: wait == null ? '–' : '${fmtOneDp(wait)} seconds',
              sub: Text(
                wait == null
                    ? 'No plans yet'
                    : 'Half of plans are quicker than this',
              ),
            ),
            AcStatCell(
              label: 'Worked first time today',
              value: firstTime == null ? '–' : '${fmtOneDp(firstTime)}%',
              sub: Text(
                firstTime == null
                    ? 'No plans yet'
                    : 'Plans created on the first try',
              ),
            ),
          ],
        ),
        const SizedBox(height: VtSpace.x6),
        AcPanel(
          flush: true,
          title: 'Services the app depends on',
          child: AcDataTable(
            columns: const [
              AcColumn('What it does', flex: 3, primary: true),
              AcColumn('Service', flex: 6),
              AcColumn('Status', flex: 2),
            ],
            rows: [
              for (final svc in h.services)
                AcTableRow(
                  cells: [
                    Text(svc.name),
                    Text(svc.note, style: TextStyle(color: c.muted)),
                    switch (svc.state) {
                      'bad' => const AcPill(
                        'Failing',
                        tone: AcTone.bad,
                        icon: Icons.warning_amber_rounded,
                      ),
                      'warn' => const AcPill(
                        'Needs a look',
                        tone: AcTone.warn,
                        icon: Icons.warning_amber_rounded,
                      ),
                      _ => const AcPill(
                        'Working',
                        tone: AcTone.ok,
                        icon: Icons.check,
                      ),
                    },
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 36),
        Semantics(
          header: true,
          child: Text(
            'Recent failed plan requests',
            style: VtText.titleS.copyWith(color: c.ink),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            HealthPage.failuresLead,
            style: VtText.body.copyWith(color: c.muted),
          ),
        ),
        const SizedBox(height: VtSpace.x3),
        if (noFailures && !_filterFailed)
          const AcPageState.empty(
            icon: Icons.check,
            title: 'No failed plans',
            text:
                'Nothing has gone wrong. If a plan fails, it is listed here '
                'with the reason.',
          )
        else
          ..._failures(context, h),
      ],
    );
  }

  /// "18:31" for today, otherwise the date and time.
  String _since(DateTime at) {
    final t = at.toLocal(), n = DateTime.now();
    return t.year == n.year && t.month == n.month && t.day == n.day
        ? clock(t)
        : whenText(at);
  }

  List<Widget> _failures(BuildContext context, Health h) {
    final c = context.vt;
    final chosen = _filtering ? _wanted : _reason;
    final labels = {for (final r in _reasons) r.kind: r.label};
    final rows = h.failures;
    return [
      Semantics(
        container: true,
        label: 'Filter by reason',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ReasonChip(
              label: 'All reasons',
              selected: chosen == null,
              onTap: () => _filter(null),
            ),
            for (final r in _reasons)
              ReasonChip(
                label: r.label,
                selected: chosen == r.kind,
                onTap: () => _filter(r.kind),
              ),
          ],
        ),
      ),
      const SizedBox(height: VtSpace.x4),
      if (_filterFailed) ...[
        AcBanner(
          'The list below has not changed. Check your connection and try '
          'again.',
          lead: HealthPage.filterFailed,
          kind: AcBannerKind.error,
          action: AcLink('Try again', onPressed: () => _filter(_wanted)),
        ),
        const SizedBox(height: VtSpace.x4),
      ],
      AnimatedOpacity(
        opacity: _filtering ? 0.5 : 1,
        duration: VtMotion.of(context, VtMotion.press),
        child: AcPanel(
          flush: true,
          footer: Text(
            '${plural(rows.length, 'failed request')}'
            '${_reason == null ? '' : ' with this reason'} in the last 7 days',
          ),
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
                  child: Text(
                    'No failed requests with this reason.',
                    style: VtText.body.copyWith(color: c.muted),
                  ),
                )
              : AcDataTable(
                  columns: const [
                    AcColumn('When', flex: 3),
                    AcColumn('Who', flex: 5, primary: true),
                    AcColumn('What went wrong', flex: 6),
                    AcColumn('Provider', flex: 3),
                    AcColumn('Tries', flex: 2, numeric: true),
                  ],
                  rows: [
                    for (final f in rows)
                      AcTableRow(
                        cells: [
                          Text(
                            whenText(f.at),
                            style: TextStyle(color: c.muted),
                          ),
                          _who(context, f),
                          _why(context, f, labels),
                          Text(HealthPage.providerName(f.provider)),
                          Text(
                            '${f.tries}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
        ),
      ),
    ];
  }

  Widget _who(BuildContext context, PlanFailure f) {
    final id = f.userId;
    final email = f.email;
    if (id == null || id.isEmpty) {
      // Nothing to open: say the account is gone, or that there was none.
      return f.userGone
          ? const Text('Deleted account')
          : Semantics(label: 'No account', child: const Text('–'));
    }
    return AcLink(
      f.userGone || email == null || email.isEmpty ? 'Deleted account' : email,
      onPressed: () => context.go('/users/${Uri.encodeComponent(id)}'),
    );
  }

  Widget _why(BuildContext context, PlanFailure f, Map<String, String> labels) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    final title = labels[f.reasonKind] ?? f.reasonKind;
    return Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title),
        if (f.reasonText.isNotEmpty && f.reasonText != title)
          Text(f.reasonText, style: VtText.caption.copyWith(color: c.muted)),
        if (f.wasFallback)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: AcPill('On the fallback', icon: Icons.refresh),
          ),
      ],
    );
  }
}

/// A stat cell whose figure is a phrase ("Working normally"), set in the
/// mockup's smaller title size so it fits.
class _TextStat extends StatelessWidget {
  const _TextStat({
    required this.label,
    required this.value,
    required this.sub,
  });

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    return ColoredBox(
      color: c.surface,
      child: Padding(
        padding: stacked
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
            : const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: VtText.caption.copyWith(color: c.muted)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(value, style: VtText.titleM.copyWith(color: c.ink)),
            ),
            Text(sub, style: VtText.caption.copyWith(color: c.muted)),
          ],
        ),
      ),
    );
  }
}

/// One choice in the "Filter by reason" row: a rounded chip that shows a
/// tick and the brand tint when chosen.
class ReasonChip extends StatelessWidget {
  const ReasonChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(VtRadius.full),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.brandContainer : c.surface,
        shape: shape.copyWith(
          side: BorderSide(color: selected ? c.brand : c.lineStrong),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          hoverColor: selected ? null : c.sunken,
          child: Container(
            constraints: const BoxConstraints(minHeight: kAcControl),
            padding: EdgeInsets.only(left: selected ? 10 : 14, right: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check, size: 16, color: c.onBrandContainer),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: VtText.caption.copyWith(
                      color: selected ? c.onBrandContainer : c.ink,
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
