import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../components/components.dart';
import '../../data/admin_api.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'provider_format.dart';
import 'provider_widgets.dart';

/// AI provider: which service writes plans, its key, model, connection
/// test, spend and usage.
///
/// A key is write-only. It lives in one text controller while it is being
/// typed, is sent once to `providers.setKey`, and is cleared when it is
/// saved, when the person cancels, when they pick another provider and
/// when the page goes away. It is never put in the address, a message or
/// a log.
class ProviderPage extends ConsumerStatefulWidget {
  const ProviderPage({super.key});

  static const keyTooShort =
      'That looks too short to be a key. Paste the whole key.';
  static const keyNotWhole =
      "That doesn't look like a full key. Paste the whole key, with no "
      'spaces.';
  static const accountMissing =
      'Enter your Cloudflare account ID as well as the key.';
  static const accountWrong =
      "That doesn't look like a Cloudflare account ID. It is 32 letters and "
      'numbers.';
  static const keySaveFailed =
      "We couldn't save the key. Something went wrong. Try again.";

  @override
  ConsumerState<ProviderPage> createState() => _ProviderPageState();
}

class _ProviderPageState extends ConsumerState<ProviderPage> {
  ProvidersState? _state;
  bool _loading = true;
  bool _failed = false;

  /// The server's "is plan creation working" answer, for the banner.
  PlanStatus? _status;

  String? _urlSel;
  String? _sel;

  String _period = 'today';
  Usage? _usage;
  bool _usageLoading = false;
  bool _usageFailed = false;
  int _usageSeq = 0;

  /// The provider whose key editor is open, if any.
  String? _keyEdit;
  final _keyCtl = TextEditingController();
  final _accountCtl = TextEditingController();
  final _keyFocus = FocusNode();
  final _accountFocus = FocusNode();
  String? _keyError;
  String? _accountError;
  bool _keySaving = false;

  String? _testing;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load(first: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    String? sel;
    try {
      sel = GoRouterState.of(context).uri.queryParameters['sel'];
    } on Object {
      // Shown outside the router (a test of this page alone).
    }
    if (sel == _urlSel) return;
    _urlSel = sel;
    if (sel == null || sel == _sel) return;
    // The address changed under the page (a link from another page).
    _sel = sel;
    _closeKeyEditor();
    if (_state != null) unawaited(_loadUsage(notify: false));
  }

  @override
  void dispose() {
    // Nothing typed as a key outlives the page.
    _keyCtl.clear();
    _keyCtl.dispose();
    _accountCtl.dispose();
    _keyFocus.dispose();
    _accountFocus.dispose();
    super.dispose();
  }

  AdminApi get _api => ref.read(adminApiProvider);

  // --------------------------------------------------------------- data

  void _recheckIfSignedOut(ApiFailure e) {
    if (e.code == 'mfa_required' || e.code == 'unauthenticated') {
      unawaited(ref.read(sessionProvider).recheck(e));
    }
  }

  Future<void> _load({bool first = false}) async {
    if (!first) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final data = await _api.call<Json>('providers.get');
      if (!mounted) return;
      setState(() {
        _state = ProvidersState.fromJson(data);
        _loading = false;
      });
      _stateChanged();
      unawaited(_loadUsage());
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// After anything that changes providers: the banner and the navigation
  /// dot follow.
  void _stateChanged() {
    _markNav();
    unawaited(_loadStatus());
  }

  Future<void> _loadStatus() async {
    try {
      final data = await _api.call<Json>('health.get');
      if (!mounted) return;
      final status = data['status'];
      setState(
        () => _status = status is Map
            ? PlanStatus.fromJson(status.cast<String, Object?>())
            : null,
      );
      _markNav();
    } on ApiFailure {
      // The banner is extra; the page works without it.
    }
  }

  void _markNav() {
    final s = _state;
    if (s == null) return;
    final fallback = _fallbackOf(s);
    String? dot;
    if (s.neurons.state != 'normal' ||
        s.month.spend > s.month.warnAt ||
        fallback == null ||
        s.providers.any((p) => p.key != null && p.test?.ok == false)) {
      dot = 'warn';
    }
    if (_status?.state == 'down') dot = 'bad';
    final ctl = ref.read(navAttentionProvider.notifier);
    if (ctl.state['/provider'] == dot) return;
    final next = {...ctl.state};
    if (dot == null) {
      next.remove('/provider');
    } else {
      next['/provider'] = dot;
    }
    ctl.state = next;
  }

  AiProvider? _find(String? id) {
    for (final p in _state?.providers ?? const <AiProvider>[]) {
      if (p.id == id) return p;
    }
    return null;
  }

  AiProvider? _activeOf(ProvidersState s) {
    for (final p in s.providers) {
      if (p.isActive) return p;
    }
    return null;
  }

  AiProvider? _fallbackOf(ProvidersState s) {
    for (final p in s.providers) {
      if (p.isFallback && !p.isActive) return p;
    }
    return null;
  }

  /// The provider in the detail panel: the one asked for, else the active
  /// one, else the first.
  AiProvider? get _selected {
    final s = _state;
    if (s == null || s.providers.isEmpty) return null;
    return _find(_sel) ?? _activeOf(s) ?? s.providers.first;
  }

  void _setState(ProvidersState next) {
    setState(() => _state = next);
    _stateChanged();
  }

  void _replace(AiProvider next) {
    final s = _state;
    if (s == null) return;
    _setState(
      ProvidersState(
        providers: [for (final p in s.providers) p.id == next.id ? next : p],
        month: s.month,
        neurons: s.neurons,
      ),
    );
  }

  Future<void> _loadUsage({bool notify = true}) async {
    final p = _selected;
    if (p == null) return;
    final seq = ++_usageSeq;
    void start() {
      _usageLoading = true;
      _usageFailed = false;
    }

    if (notify) {
      setState(start);
    } else {
      start();
    }
    try {
      final data = await _api.call<Json>('providers.usage', {
        'id': p.id,
        'period': _period,
      });
      if (!mounted || seq != _usageSeq) return;
      setState(() {
        _usage = Usage.fromJson(data);
        _usageLoading = false;
      });
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted || seq != _usageSeq) return;
      setState(() {
        _usageLoading = false;
        _usageFailed = true;
      });
    }
  }

  // ---------------------------------------------------------- selection

  void _select(String id) {
    if (id == _selected?.id) return;
    setState(() {
      _sel = id;
      _closeKeyEditor();
    });
    unawaited(_loadUsage());
    // Only the provider's id goes in the address.
    GoRouter.maybeOf(
      context,
    )?.go(Uri(path: '/provider', queryParameters: {'sel': id}).toString());
  }

  // ---------------------------------------------------------------- key

  /// Forgets whatever was typed. Callers wrap it in setState when the page
  /// is showing.
  void _closeKeyEditor() {
    _keyCtl.clear();
    _accountCtl.clear();
    _keyEdit = null;
    _keyError = null;
    _accountError = null;
    _keySaving = false;
  }

  void _openKeyEditor(AiProvider p) {
    setState(() {
      _closeKeyEditor();
      _keyEdit = p.id;
      _accountCtl.text = p.accountId ?? '';
    });
  }

  Future<void> _saveKey(AiProvider p) async {
    if (_keySaving) return;
    final key = _keyCtl.text.trim();
    final account = _accountCtl.text.trim();
    final cloudflare = p.id == 'cloudflare';
    String? keyError;
    String? accountError;
    // The server's own rules, so a key it would refuse never leaves here.
    if (key.length < 16) {
      keyError = ProviderPage.keyTooShort;
    } else if (key.length > 500 || RegExp(r'\s').hasMatch(key)) {
      keyError = ProviderPage.keyNotWhole;
    }
    if (cloudflare) {
      if (account.isEmpty) {
        accountError = ProviderPage.accountMissing;
      } else if (!RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(account)) {
        accountError = ProviderPage.accountWrong;
      }
    }
    if (keyError != null || accountError != null) {
      setState(() {
        _keyError = keyError;
        _accountError = accountError;
      });
      acFocus(keyError != null ? _keyFocus : _accountFocus);
      return;
    }

    setState(() {
      _keyError = null;
      _accountError = null;
      _keySaving = true;
    });
    final hadKey = p.key != null;
    try {
      final data = await _api.call<Json>('providers.setKey', {
        'id': p.id,
        'key': key,
        if (cloudflare) 'account_id': account,
      });
      if (!mounted) return;
      if (_keyEdit == p.id) setState(_closeKeyEditor);
      _replace(AiProvider.fromJson(data));
      showAcSnack('${p.name} key saved. It passed its test.');
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted || _keyEdit != p.id) return;
      final message = switch (e.code) {
        'provider_rejected' =>
          "${p.name} did not accept this key, so it wasn't saved. Check you "
              'copied all of it'
              '${hadKey ? '. The old key is still in place.' : '.'}',
        'provider_unreachable' =>
          "We couldn't reach ${p.name} to test this key, so it wasn't "
              'saved. That is a connection problem, not a problem with the '
              'key. Try again.',
        // The server's own wording for a key or account ID it won't take.
        // Never one that repeats what was typed.
        'invalid' when e.message.isNotEmpty && !e.message.contains(key) =>
          e.message,
        'forbidden' => 'You have view-only access, so the key was not saved.',
        _ => () {
          final text = failureText(e, "We couldn't save the key.");
          return text.contains(key) ? ProviderPage.keySaveFailed : text;
        }(),
      };
      setState(() {
        _keySaving = false;
        _keyError = message;
      });
      acFocus(_keyFocus);
    }
  }

  Future<void> _removeKey(AiProvider p) async {
    final next = await showAcDialog<ProvidersState>(
      context,
      title: 'Remove the ${p.name} key?',
      okLabel: 'Remove key',
      cancelLabel: 'Keep key',
      danger: true,
      failureMessage: "We couldn't remove the key.",
      onReload: _load,
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            "${p.name} can't be used for plans until you add a new key."
            '${p.isFallback ? ' It is the fallback now, so there will be no fallback.' : ''}',
          ),
          const SizedBox(height: 10),
          Text(
            'This only removes the key from VitalTable. To switch the key '
            'off completely, delete it in your ${p.maker} account as well.',
          ),
        ],
      ),
      onOk: (dialog) => _stateCall('providers.removeKey', {'id': p.id}),
    );
    if (next == null || !mounted) return;
    _setState(next);
    showAcSnack('${p.name} key removed.');
  }

  /// A dialog's call to an action that answers with the whole state. A
  /// refusal the server explains (409) is shown in its words.
  Future<ProvidersState> _stateCall(String action, Json params) async {
    try {
      return ProvidersState.fromJson(await _api.call<Json>(action, params));
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (e.code == 'conflict' && e.message.isNotEmpty) {
        throw AcDialogError(e.message);
      }
      rethrow;
    }
  }

  // --------------------------------------------------------------- test

  Future<void> _test(String id) async {
    final p = _find(id);
    if (p == null || _testing != null) return;
    setState(() => _testing = id);
    try {
      final data = await _api.call<Json>('providers.test', {'id': id});
      if (!mounted) return;
      final next = AiProvider.fromJson(data);
      setState(() => _testing = null);
      _replace(next);
      showAcSnack(
        next.test?.ok == true
            ? '${p.name} is connected and working.'
            : '${p.name} test failed.',
      );
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() => _testing = null);
      showAcSnack(
        e.code == 'conflict' && e.message.isNotEmpty
            ? e.message
            : "We couldn't reach ${p.name}. The test did not run.",
        actionLabel: 'Try again',
        onAction: () => _test(id),
      );
    }
  }

  // -------------------------------------------------------------- model

  Future<void> _changeModel(AiProvider p, String modelId) async {
    String label(String id) {
      for (final m in p.models) {
        if (m.id == id) return m.label;
      }
      return id;
    }

    Future<AiProvider> send() async => AiProvider.fromJson(
      await _api.call<Json>('providers.setModel', {
        'id': p.id,
        'model': modelId,
      }),
    );

    if (p.isActive) {
      final next = await showAcDialog<AiProvider>(
        context,
        title: 'Change the model to ${label(modelId)}?',
        okLabel: 'Change model',
        cancelLabel: 'Keep ${label(p.model)}',
        failureMessage: "We couldn't change the model.",
        onReload: _load,
        builder: (context, dialog) => Text(
          '${p.name} is writing plans right now, so this changes how every '
          'new plan is written straight away.',
        ),
        onOk: (dialog) async {
          try {
            return await send();
          } on ApiFailure catch (e) {
            _recheckIfSignedOut(e);
            rethrow;
          }
        },
      );
      if (next == null || !mounted) return;
      _replace(next);
      showAcSnack('${p.name} now uses ${label(modelId)}.');
      return;
    }

    setState(() => _busy = true);
    try {
      final next = await send();
      if (!mounted) return;
      setState(() => _busy = false);
      _replace(next);
      showAcSnack('${p.name} now uses ${label(modelId)}.');
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() => _busy = false);
      final reload = failureNeedsReload(e);
      showAcSnack(
        failureText(e, "We couldn't change the model."),
        actionLabel: reload ? 'Reload' : 'Try again',
        onAction: () {
          if (reload) return unawaited(_load());
          final now = _find(p.id);
          if (now != null) unawaited(_changeModel(now, modelId));
        },
      );
    }
  }

  // ------------------------------------------------------------ fallback

  Future<void> _setFallback(String? id, {bool undo = false}) async {
    final s = _state;
    if (s == null || _busy) return;
    final before = _fallbackOf(s)?.id;
    setState(() => _busy = true);
    try {
      final next = ProvidersState.fromJson(
        await _api.call<Json>('providers.setFallback', {'id': id}),
      );
      if (!mounted) return;
      setState(() => _busy = false);
      _setState(next);
      if (undo) return showAcSnack('Fallback put back.');
      showAcSnack(
        id == null
            ? 'Fallback removed.'
            : '${_find(id)?.name ?? 'That provider'} is now the fallback.',
        actionLabel: 'Undo',
        onAction: () => _setFallback(before, undo: true),
      );
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() => _busy = false);
      final reload = failureNeedsReload(e);
      showAcSnack(
        e.code == 'conflict' && e.message.isNotEmpty
            ? e.message
            : failureText(e, "We couldn't change the fallback."),
        actionLabel: reload ? 'Reload' : 'Try again',
        onAction: reload
            ? () => unawaited(_load())
            : () => _setFallback(id, undo: undo),
      );
    }
  }

  // -------------------------------------------------------------- active

  static String _costWords(AiProvider p) {
    for (final m in p.models) {
      if (m.id == p.model) {
        final cost = m.costPerPlan;
        return cost != null && cost > 0 ? planCost(cost) : 'no charge';
      }
    }
    return 'no charge';
  }

  String _modelLabel(AiProvider p) {
    for (final m in p.models) {
      if (m.id == p.model) return m.label;
    }
    return p.model;
  }

  Future<void> _makeActive(AiProvider p) async {
    final s = _state;
    if (s == null) return;
    final old = _activeOf(s);
    final fallback = _fallbackOf(s);
    final swap = p.isFallback;
    final fallbackLine = swap
        ? (old != null && old.key != null
              ? '${old.name} becomes the fallback.'
              : 'There will be no fallback.')
        : fallback == null
        ? 'There is still no fallback.'
        : '${fallback.name} stays as the fallback.';
    final n = s.neurons;
    final pct = n.limit > 0 ? (n.used / n.limit * 100).round() : 0;
    final allowance = p.id != 'cloudflare' || n.state == 'normal'
        ? null
        : n.state == 'over'
        ? "Cloudflare's free allowance for today is already used up. Plans "
              'may fail until 00:00 UTC.'
        : "Cloudflare has used $pct% of today's free allowance.";

    final next = await showAcDialog<ProvidersState>(
      context,
      title: 'Use ${p.name} for plans?',
      okLabel: 'Switch to ${p.name}',
      cancelLabel: old == null ? 'Cancel' : 'Stay on ${old.name}',
      failureMessage: "We couldn't switch provider.",
      onReload: _load,
      builder: (context, dialog) {
        Widget bullet(String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(child: Text('•  ')),
              Expanded(child: Text(text)),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Every new plan will be written by '),
                  TextSpan(text: p.name, style: semiBold),
                  TextSpan(
                    text:
                        ' (${_modelLabel(p)}) straight away, for everyone '
                        'using the app.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            if (old != null) ...[
              bullet('Plans being written right now finish on ${old.name}.'),
              bullet(
                'Cost per plan goes from ${_costWords(old)} to '
                '${_costWords(p)}.',
              ),
            ] else
              bullet('Cost per plan will be ${_costWords(p)}.'),
            bullet(fallbackLine),
            if (allowance != null) ...[
              const SizedBox(height: 12),
              AcBanner(allowance, kind: AcBannerKind.caution),
            ],
          ],
        );
      },
      onOk: (dialog) => _stateCall('providers.setActive', {'id': p.id}),
    );
    if (next == null || !mounted) return;
    _setState(next);
    showAcSnack('${p.name} is now writing plans.');
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final (title, lead) = pageHeads['/provider']!;
    final s = _state;
    final Widget child;
    if (_loading) {
      child = const AcPageState.loading();
    } else if (_failed || s == null) {
      child = AcPageState.error(onRetry: _load);
    } else if (s.providers.isEmpty) {
      child = AcPageState.empty(
        icon: Icons.auto_awesome_outlined,
        title: 'No AI providers are set up',
        text:
            'The server did not list any providers. Try again in a minute; '
            'if this stays, the database set-up is not finished.',
        action: AcButton(
          label: 'Try again',
          icon: Icons.refresh,
          onPressed: _load,
        ),
      );
    } else {
      child = _content(context, s);
    }
    return AcPage(title: title, lead: lead, child: child);
  }

  Widget _content(BuildContext context, ProvidersState s) {
    final canWrite = ref.watch(canWriteProvider);
    final width = MediaQuery.sizeOf(context).width;
    final selected = _selected!;
    final active = _activeOf(s);
    final fallback = _fallbackOf(s);
    final banner = _statusBanner(s, active, fallback);

    final list = [
      for (final p in s.providers)
        ProviderListItem(
          key: ValueKey('provider-${p.id}'),
          provider: p,
          modelLabel: _modelLabel(p),
          selected: p.id == selected.id,
          onTap: () => _select(p.id),
        ),
    ];
    final detail = _detail(context, s, selected, canWrite: canWrite);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (banner != null) ...[banner, const SizedBox(height: VtSpace.x6)],
        _spendPanel(context, s),
        const SizedBox(height: VtSpace.x6),
        _whoPanel(context, s, active, fallback, canWrite: canWrite),
        const SizedBox(height: VtSpace.x6),
        if (width > 1180)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 300,
                child: Semantics(
                  container: true,
                  label: 'Providers',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, item) in list.indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        item,
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: VtSpace.x6),
              Expanded(child: detail),
            ],
          )
        else ...[
          Semantics(
            container: true,
            label: 'Providers',
            child: LayoutBuilder(
              builder: (context, box) {
                // As many across as fit at 200 wide each, sharing the row.
                final per = ((box.maxWidth + 8) / 208).floor().clamp(
                  1,
                  list.length,
                );
                final w = (box.maxWidth - 8 * (per - 1)) / per;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in list) SizedBox(width: w, child: item),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: VtSpace.x6),
          detail,
        ],
      ],
    );
  }

  Widget? _statusBanner(
    ProvidersState s,
    AiProvider? active,
    AiProvider? fallback,
  ) {
    final status = _status;
    if (status != null && status.state != 'ok') {
      return AcBanner(
        status.detail,
        lead: status.headline.endsWith('.')
            ? status.headline
            : '${status.headline}.',
        kind: status.state == 'down'
            ? AcBannerKind.error
            : AcBannerKind.caution,
      );
    }
    final cloudflareOut = s.neurons.state == 'over';
    if (active != null &&
        fallback != null &&
        (!fallback.usable || (fallback.id == 'cloudflare' && cloudflareOut))) {
      return AcBanner(
        "${fallback.name} can't take over right now. If ${active.name} "
        'fails, plans fail.',
        lead: 'Plans are working, but the fallback is not.',
        kind: AcBannerKind.caution,
      );
    }
    return null;
  }

  Widget _spendPanel(BuildContext context, ProvidersState s) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final m = s.month;
    final past = m.spend > m.warnAt;
    final now = DateTime.now().toUtc();
    final month = monthName(now);
    final range = now.day == 1 ? '1 $month' : '1 to ${now.day} $month';
    return Semantics(
      container: true,
      label: 'AI spend this month',
      child: AcPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.start,
              spacing: 12,
              runSpacing: 8,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Estimated AI spend, $month so far',
                          style: VtText.titleS.copyWith(color: c.ink),
                        ),
                      ),
                      Text(
                        'All providers together, $range. At this pace, about '
                        '${money(m.projected)} by the end of the month.',
                        style: caption,
                      ),
                    ],
                  ),
                ),
                past
                    ? const AcPill(
                        'Past your warning level',
                        tone: AcTone.warn,
                        icon: Icons.warning_amber_rounded,
                      )
                    : const AcPill(
                        'Under your warning level',
                        tone: AcTone.ok,
                        icon: Icons.check,
                      ),
              ],
            ),
            const SizedBox(height: VtSpace.x4),
            BigFigure(
              money(m.spend),
              'against your ${money(m.warnAt)} warning level',
            ),
            const SizedBox(height: 8),
            AcMeter(
              value: m.warnAt > 0 ? (m.spend / m.warnAt).clamp(0.0, 1.0) : 0,
              label: 'AI spend against the warning level',
              tone: past ? AcTone.warn : AcTone.ok,
              mark: null,
            ),
            const SizedBox(height: VtSpace.x4),
            FactGrid([
              for (final p in s.providers)
                (p.name, money(m.byProvider[p.id] ?? 0)),
            ]),
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'The warning level only tells you; it never stops plans. ',
                  style: caption,
                ),
                AcLink(
                  'Change it in App settings',
                  small: true,
                  onPressed: () =>
                      GoRouter.maybeOf(context)?.go('/settings?section=limits'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _whoPanel(
    BuildContext context,
    ProvidersState s,
    AiProvider? active,
    AiProvider? fallback, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final wide = MediaQuery.sizeOf(context).width >= AcBreakpoints.drawer;

    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Plans are written by', style: caption),
        const SizedBox(height: 2),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              active?.name ?? 'No provider yet',
              style: VtText.titleM.copyWith(color: c.ink),
            ),
            if (active != null) ProviderStatusPill(active),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          active == null
              ? 'Pick a provider below and choose "Use for plans".'
              : 'Model: ${_modelLabel(active)}. To change provider, pick one '
                    'below and choose "Use for plans".',
          style: VtText.body.copyWith(color: c.muted),
        ),
      ],
    );

    const none = '';
    final label = active == null
        ? 'Fallback provider'
        : 'If ${active.name} fails, use';
    final options = <(String, String)>[
      (none, 'No fallback'),
      for (final p in s.providers)
        if (!p.isActive && (p.usable || p.id == fallback?.id))
          (p.id, p.usable ? p.name : '${p.name} (key not working)'),
    ];
    final fallbackBox = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Text(label, style: caption)),
        const SizedBox(height: 6),
        ProviderSelect<String>(
          key: const ValueKey('fallback-select'),
          label: label,
          value: fallback?.id ?? none,
          options: options,
          disabledReason: canWrite ? null : viewOnlyReason,
          onChanged: canWrite && !_busy
              ? (v) => _setFallback(v == none ? null : v)
              : null,
        ),
        const SizedBox(height: 6),
        Text(
          'A fallback is a second provider that takes over for a plan when '
          'the first one fails. Only providers with a working key are '
          'listed.',
          style: caption,
        ),
      ],
    );

    return AcPanel(
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: who),
                const SizedBox(width: 40),
                Expanded(child: fallbackBox),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [who, const SizedBox(height: 20), fallbackBox],
            ),
    );
  }

  Widget _detail(
    BuildContext context,
    ProvidersState s,
    AiProvider p, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final canUse = p.usable && p.test?.ok == true;

    final sections = <Widget>[
      _keySection(context, p, canWrite: canWrite),
      _modelSection(context, p, canWrite: canWrite),
      _connectionSection(context, p, canWrite: canWrite),
      if (p.id == 'cloudflare') _neuronSection(context, s),
      _usageSection(context, p),
    ];

    return Semantics(
      container: true,
      label: p.name,
      child: AcPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        p.name,
                        style: VtText.titleM.copyWith(color: c.ink),
                      ),
                    ),
                    Text('By ${p.maker}', style: caption),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ProviderStatusPill(p),
                    if (!p.isActive)
                      AcButton(
                        label: 'Use for plans',
                        onPressed: canWrite && canUse
                            ? () => _makeActive(p)
                            : null,
                        disabledReason: !canWrite
                            ? viewOnlyReason
                            : 'Needs a key that passes its test',
                      ),
                  ],
                ),
              ],
            ),
            if (!p.isActive && !canUse) ...[
              const SizedBox(height: 8),
              Text(
                p.key == null
                    ? 'Save a key before this provider can be used.'
                    : 'This provider needs a key that passes its test '
                          'before it can be used.',
                style: caption,
              ),
            ],
            const SizedBox(height: VtSpace.x4),
            for (final (i, section) in sections.indexed) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Divider(height: 1, thickness: 1, color: c.line),
                ),
              section,
            ],
          ],
        ),
      ),
    );
  }

  Widget _keySection(
    BuildContext context,
    AiProvider p, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final key = p.key;
    final editing = _keyEdit == p.id && canWrite;
    final account = p.accountId;
    final cloudflare = p.id == 'cloudflare';

    final Widget body;
    if (editing) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Hidden as it is typed, never offered back by the browser, and
          // held nowhere but its controller.
          AcTextField(
            label: key == null ? '${p.name} key' : 'New ${p.name} key',
            controller: _keyCtl,
            focusNode: _keyFocus,
            obscure: true,
            autofocus: true,
            enabled: !_keySaving,
            error: _keyError,
            hint:
                'We test the key first. '
                '${key == null ? 'It is only saved if the test passes.' : "If it doesn't work, the old key stays in place."}',
            onChanged: (_) {
              if (_keyError != null) setState(() => _keyError = null);
            },
            onSubmitted: (_) => _saveKey(p),
          ),
          if (cloudflare) ...[
            const SizedBox(height: 14),
            AcTextField(
              label: 'Cloudflare account ID',
              controller: _accountCtl,
              focusNode: _accountFocus,
              enabled: !_keySaving,
              error: _accountError,
              maxLength: 64,
              hint:
                  'Not a secret; it tells Cloudflare which account to use. '
                  'It is 32 letters and numbers.',
              onChanged: (_) {
                if (_accountError != null) {
                  setState(() => _accountError = null);
                }
              },
              onSubmitted: (_) => _saveKey(p),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AcButton(
                label: _keySaving
                    ? 'Testing the new key...'
                    : 'Test and save key',
                loading: _keySaving,
                onPressed: () => _saveKey(p),
              ),
              AcButton(
                label: 'Cancel',
                kind: AcButtonKind.text,
                onPressed: _keySaving ? null : () => setState(_closeKeyEditor),
              ),
            ],
          ),
        ],
      );
    } else if (key != null) {
      final at = key.updatedAt;
      final updated = [
        'Updated',
        if (at != null) agoText(at, DateTime.now()),
        if (key.updatedBy.isNotEmpty) 'by ${key.updatedBy}',
      ];
      body = Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: IconLine(
              icon: const Icon(Icons.key),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Key saved, ends in '),
                        TextSpan(text: '••••${key.last4}', style: semiBold),
                      ],
                    ),
                    style: VtText.body.copyWith(color: c.ink),
                  ),
                  if (updated.length > 1)
                    Text(updated.join(' '), style: caption),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AcButton(
                label: 'Replace key',
                kind: AcButtonKind.secondary,
                onPressed: canWrite ? () => _openKeyEditor(p) : null,
                disabledReason: viewOnlyReason,
              ),
              if (!p.isActive)
                AcButton(
                  label: 'Remove',
                  kind: AcButtonKind.dangerText,
                  onPressed: canWrite ? () => _removeKey(p) : null,
                  disabledReason: viewOnlyReason,
                ),
            ],
          ),
        ],
      );
    } else {
      body = Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: IconLine(
              icon: const Icon(Icons.key),
              child: Text(
                'No key saved',
                style: VtText.body.copyWith(color: c.muted),
              ),
            ),
          ),
          AcButton(
            label: 'Add a key',
            onPressed: canWrite ? () => _openKeyEditor(p) : null,
            disabledReason: viewOnlyReason,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SubHeading('API key'),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            'A key is the password that lets VitalTable use your ${p.maker} '
            'account. Once saved it is never shown again, to anyone. To '
            'change it, paste a new one.',
            style: caption,
          ),
        ),
        const SizedBox(height: 10),
        body,
        if (account != null && account.isNotEmpty && !editing) ...[
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Cloudflare account ID: '),
                TextSpan(text: account, style: semiBold),
                const TextSpan(
                  text:
                      '. Not a secret; it tells Cloudflare which account to '
                      'use.',
                ),
              ],
            ),
            style: caption,
          ),
        ],
      ],
    );
  }

  Widget _modelSection(
    BuildContext context,
    AiProvider p, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final known = p.models.any((m) => m.id == p.model);
    double? cost;
    for (final m in p.models) {
      if (m.id == p.model) cost = m.costPerPlan;
    }
    final costLine = cost != null && cost > 0
        ? 'About ${planCost(cost)} a plan'
        : p.id == 'cloudflare'
        ? "No charge inside Cloudflare's free daily allowance"
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ExcludeSemantics(child: SubHeading('Model')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: ProviderSelect<String>(
                key: const ValueKey('model-select'),
                label: 'Model',
                value: p.model,
                options: [
                  // A model the server no longer lists stays visible.
                  if (!known) (p.model, p.model),
                  for (final m in p.models) (m.id, m.label),
                ],
                disabledReason: canWrite ? null : viewOnlyReason,
                onChanged: canWrite && !_busy
                    ? (v) => _changeModel(p, v)
                    : null,
              ),
            ),
            if (costLine.isNotEmpty) Text(costLine, style: caption),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            'The model is the version of the AI that writes the plan. Bigger '
            'models write better plans but cost more and take longer.',
            style: caption,
          ),
        ),
      ],
    );
  }

  Widget _connectionSection(
    BuildContext context,
    AiProvider p, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final body = VtText.body.copyWith(color: c.ink);
    final test = p.test;
    final testing = _testing == p.id;
    final now = DateTime.now();
    final at = test?.at;
    final last = at == null ? null : 'Last tested ${whenText(at, now)}';
    final unreachable = test?.errorKind == 'unreachable';

    final Widget status;
    if (testing) {
      status = IconLine(
        icon: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: c.muted,
            semanticsLabel: 'Testing',
          ),
        ),
        child: Text('Asking ${p.name} for a small test plan...', style: body),
      );
    } else if (p.key == null) {
      status = Text(
        'Add a key to test the connection.',
        style: VtText.body.copyWith(color: c.muted),
      );
    } else if (test == null) {
      status = IconLine(
        icon: const Icon(Icons.info_outline),
        color: c.caution,
        child: Text('Not tested yet', style: body.copyWith(color: c.caution)),
      );
    } else if (test.ok) {
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconLine(
            icon: const Icon(Icons.check),
            color: c.brand,
            child: Text(
              'Passed. ${p.name} replied in ${seconds(test.ms)} seconds.',
              style: body,
            ),
          ),
          if (last != null) Text(last, style: caption),
        ],
      );
    } else {
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconLine(
            icon: const Icon(Icons.warning_amber_rounded),
            color: c.error,
            child: Text(
              'Failed',
              style: body.merge(semiBold).copyWith(color: c.error),
            ),
          ),
          if (last != null) Text(last, style: caption),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SubHeading('Connection'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: status,
              ),
            ),
            AcButton(
              label: 'Test connection',
              kind: AcButtonKind.secondary,
              icon: Icons.refresh,
              onPressed: canWrite && p.key != null && _testing == null
                  ? () => _test(p.id)
                  : null,
              disabledReason: !canWrite
                  ? viewOnlyReason
                  : p.key == null
                  ? 'Add a key first'
                  : 'A test is running',
            ),
          ],
        ),
        if (p.key != null && test != null && !test.ok && !testing) ...[
          const SizedBox(height: 12),
          if (unreachable)
            AcBanner(
              'That is a connection problem, not a problem with your key. '
              'Try again in a minute.',
              lead: "We couldn't reach ${p.name} to run the test.",
              kind: AcBannerKind.caution,
            )
          else
            AcBanner(
              '${p.name} did not accept the saved key. It may have been '
              'deleted or switched off in your ${p.name} account. Paste a '
              'new key to fix it.',
              kind: AcBannerKind.error,
            ),
        ],
      ],
    );
  }

  Widget _neuronSection(BuildContext context, ProvidersState s) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final n = s.neurons;
    final active = _activeOf(s);
    final fallback = _fallbackOf(s);
    final inUse = active?.id == 'cloudflare';
    final pct = n.limit > 0 ? (n.used / n.limit * 100).round() : 0;
    final now = DateTime.now().toUtc();
    final resets = n.resetsAt?.toUtc();
    final left = resets == null || !resets.isAfter(now)
        ? null
        : resets.difference(now);

    // When today's pace reaches the limit, if that is before the reset.
    String? runsOut;
    if (resets != null && n.used > 0 && n.used < n.limit) {
      final dayStart = resets.subtract(const Duration(days: 1));
      final elapsed = now.difference(dayStart).inSeconds;
      if (elapsed > 0) {
        final at = dayStart.add(
          Duration(seconds: (elapsed * n.limit / n.used).round()),
        );
        if (at.isBefore(resets)) runsOut = utcTime(at);
      }
    }

    final (pill, tone) = switch (n.state) {
      'over' => (
        const AcPill(
          'Used up',
          tone: AcTone.bad,
          icon: Icons.warning_amber_rounded,
        ),
        AcTone.bad,
      ),
      'near' => (
        const AcPill(
          'Close to the limit',
          tone: AcTone.warn,
          icon: Icons.warning_amber_rounded,
        ),
        AcTone.warn,
      ),
      _ => (
        const AcPill('Plenty left', tone: AcTone.ok, icon: Icons.check),
        AcTone.ok,
      ),
    };
    final over = n.used - n.limit;

    Widget strong(String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text, style: semiBold),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [const SubHeading("Today's free allowance"), pill],
        ),
        const SizedBox(height: 8),
        BigFigure(
          count(n.used),
          'of ${count(n.limit)} neurons used today ($pct%)',
        ),
        const SizedBox(height: 8),
        AcMeter(
          value: n.limit > 0 ? (n.used / n.limit).clamp(0.0, 1.0) : 0,
          label: 'Neurons used today',
          tone: tone,
        ),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            'Neurons are how Cloudflare measures AI work. The allowance '
            'resets at 00:00 UTC'
            '${left == null ? '' : ', in ${durationText(left)}'}. The mark '
            'on the bar is 80%, where we start warning you.',
            style: caption,
          ),
        ),
        if (n.state == 'near') ...[
          const SizedBox(height: 12),
          AcBanner(
            '${runsOut == null ? "Today's free allowance is nearly used up." : "At today's pace the allowance runs out at about $runsOut."} '
            'After that Cloudflare refuses requests until the reset, unless '
            'the Cloudflare account is on a paid plan.',
            kind: AcBannerKind.caution,
            action: inUse && fallback == null
                ? strong('Set a fallback provider so plans keep working.')
                : null,
          ),
        ],
        if (n.state == 'over') ...[
          const SizedBox(height: 12),
          AcBanner(
            "Today's free allowance is used up"
            '${over > 0 ? ', by ${count(over)} neuron${over == 1 ? '' : 's'}' : ''}. '
            "On Cloudflare's free plan, requests are refused until 00:00 "
            'UTC. On its paid plan they carry on and are charged at \$0.011 '
            'per 1,000 neurons.'
            '${inUse && fallback != null ? ' ${fallback.name} is covering as the fallback.' : ''}',
            kind: AcBannerKind.error,
            action: inUse && fallback == null
                ? strong(
                    'Plans are failing. Switch provider or set a fallback.',
                  )
                : null,
          ),
        ],
      ],
    );
  }

  Widget _usageSection(BuildContext context, AiProvider p) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final muted = VtText.body.copyWith(color: c.muted);
    final u = _usage;

    final Widget body;
    if (_usageFailed) {
      body = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text("We couldn't load the usage figures. ", style: muted),
          AcLink('Try again', onPressed: _loadUsage),
        ],
      );
    } else if (_usageLoading || u == null) {
      body = Semantics(
        label: 'Loading usage',
        liveRegion: true,
        child: const FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: 0.6,
          child: VtSkeleton(height: 26),
        ),
      );
    } else if (u.requests == 0) {
      body = Text('No requests to ${p.name} in this period.', style: muted);
    } else {
      body = FactGrid([
        ('Requests', count(u.requests)),
        ('Tokens sent', bigCount(u.tokensIn)),
        ('Tokens received', bigCount(u.tokensOut)),
        ('Failed requests', count(u.failed)),
        ('Estimated cost', money(u.cost)),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            const SubHeading('Usage'),
            AcSegmented<String>(
              label: 'Usage period',
              options: const [
                ('today', 'Today'),
                ('d7', '7 days'),
                ('d30', '30 days'),
              ],
              value: _period,
              onChanged: (v) {
                if (v == _period) return;
                setState(() => _period = v);
                unawaited(_loadUsage());
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        body,
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            'Tokens are the units AI providers charge by, roughly 4 letters '
            "each. Cost is our estimate from ${p.maker}'s published prices; "
            'the bill from ${p.maker} is the final word.',
            style: caption,
          ),
        ),
      ],
    );
  }
}
