import 'dart:async';

import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../users/list_kit.dart';
import 'file_saver.dart';

/// What the log is showing. It lives in the address
/// (`?q=&who=&area=&days=&page=`) so Back and a reload return to it.
@immutable
class ActivityQuery {
  const ActivityQuery({
    this.q = '',
    this.who = '',
    this.area = '',
    this.days = 0,
    this.page = 1,
  });

  factory ActivityQuery.fromUri(Uri uri) {
    final p = uri.queryParameters;
    final days = int.tryParse(p['days'] ?? '') ?? 0;
    final area = p['area'] ?? '';
    return ActivityQuery(
      q: (p['q'] ?? '').trim(),
      who: (p['who'] ?? '').trim(),
      area: areas.contains(area) ? area : '',
      days: ranges.any((r) => r.$1 == days) ? days : 0,
      page: (int.tryParse(p['page'] ?? '') ?? 1).clamp(1, 1 << 30),
    );
  }

  static const areas = ['Settings', 'AI provider', 'Users', 'Admins'];

  /// Days back; 0 is all time.
  static const ranges = [
    (1, 'Today'),
    (7, '7 days'),
    (30, '30 days'),
    (90, '90 days'),
    (0, 'All time'),
  ];

  final String q;

  /// An admin's name; empty for everyone.
  final String who;

  /// Empty for all areas.
  final String area;
  final int days;
  final int page;

  bool get filtered =>
      q.isNotEmpty || who.isNotEmpty || area.isNotEmpty || days != 0;

  ActivityQuery copyWith({
    String? q,
    String? who,
    String? area,
    int? days,
    int? page,
  }) => ActivityQuery(
    q: q ?? this.q,
    who: who ?? this.who,
    area: area ?? this.area,
    days: days ?? this.days,
    page: page ?? this.page,
  );

  /// The filters as `activity.list` and `activity.export` take them.
  Map<String, Object?> get filters => {
    if (q.isNotEmpty) 'q': q,
    if (area.isNotEmpty) 'area': area,
    if (who.isNotEmpty) 'who': who,
    if (days != 0) 'days': days,
  };

  String get location {
    final query = {
      if (q.isNotEmpty) 'q': q,
      if (who.isNotEmpty) 'who': who,
      if (area.isNotEmpty) 'area': area,
      if (days != 0) 'days': '$days',
      if (page != 1) 'page': '$page',
    };
    return Uri(
      path: Routes.activity,
      queryParameters: query.isEmpty ? null : query,
    ).toString();
  }

  @override
  bool operator ==(Object other) =>
      other is ActivityQuery &&
      other.q == q &&
      other.who == who &&
      other.area == area &&
      other.days == days &&
      other.page == page;

  @override
  int get hashCode => Object.hash(q, who, area, days, page);
}

/// A before or after value, in words.
String logValue(Object? v) => switch (v) {
  null => 'Not set',
  true => 'On',
  false => 'Off',
  final String s => s.isEmpty ? 'Empty' : s,
  final List<Object?> l => l.map(logValue).join(', '),
  final Map<Object?, Object?> m =>
    m.length == 1
        ? logValue(m.values.first)
        : m.entries.map((e) => '${e.key}: ${logValue(e.value)}').join('; '),
  _ => '$v',
};

/// Activity log: every change made in the console, with filters, paging,
/// an inline detail and a CSV download.
class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({super.key});

  static const searchDelay = Duration(milliseconds: 300);
  static const fileName = 'vitaltable-activity-log.csv';

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  final _search = TextEditingController();
  late final _router = ref.read(routerProvider);
  Timer? _debounce;
  ActivityQuery _query = const ActivityQuery();
  Page<LogRow>? _data;
  List<AdminRow>? _admins;
  bool _loading = true;
  bool _failed = false;
  bool _everLoaded = false;
  bool _exporting = false;
  String? _open;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_onRoute);
    _query = _fromAddress() ?? _query;
    _search.text = _query.q;
    _load();
    _loadAdmins();
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_onRoute);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  ActivityQuery? _fromAddress() {
    final uri = _router.routerDelegate.currentConfiguration.uri;
    return uri.path == Routes.activity ? ActivityQuery.fromUri(uri) : null;
  }

  void _onRoute() {
    final next = _fromAddress();
    if (!mounted || next == null || next == _query) return;
    setState(() {
      _query = next;
      _open = null;
    });
    if (_debounce == null && _search.text.trim() != next.q) {
      _search.text = next.q;
    }
    _load();
  }

  void _go(ActivityQuery next) {
    if (next == _query) return;
    _router.go(next.location);
  }

  Future<void> _load() async {
    final seq = ++_seq;
    final query = _query;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = Page.fromJson(
        await ref.read(adminApiProvider).call<Json>('activity.list', {
          ...query.filters,
          'page': query.page,
        }),
        LogRow.fromJson,
      );
      if (!mounted || seq != _seq) return;
      if (page.rows.isEmpty && page.total > 0 && query.page > 1) {
        final size = page.pageSize < 1 ? 20 : page.pageSize;
        _go(query.copyWith(page: (page.total / size).ceil()));
        return;
      }
      setState(() {
        _data = page;
        _loading = false;
        _everLoaded = true;
      });
    } on ApiFailure catch (e) {
      if (!mounted || seq != _seq) return;
      recheckIfSignedOut(ref, e);
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// Names for the "changed by" filter. The log works without them.
  Future<void> _loadAdmins() async {
    try {
      final rows = listOf(
        await ref.read(adminApiProvider).call<List<Object?>>('admins.list'),
        AdminRow.fromJson,
      );
      if (mounted) setState(() => _admins = rows);
    } on ApiFailure {
      // The filter then offers "Everyone" only.
    }
  }

  void _typed(String text) {
    _debounce?.cancel();
    _debounce = Timer(ActivityPage.searchDelay, () => _searchNow(_search.text));
  }

  void _searchNow(String text) {
    _debounce?.cancel();
    _debounce = null;
    if (!mounted) return;
    _go(_query.copyWith(q: text.trim(), page: 1));
  }

  void _clear() {
    _debounce?.cancel();
    _debounce = null;
    _search.clear();
    _go(const ActivityQuery());
  }

  Future<void> _download() async {
    if (_exporting) return;
    final query = _query;
    final count = _failed || _loading ? null : _data?.total;
    setState(() => _exporting = true);
    try {
      final data = await ref
          .read(adminApiProvider)
          .call<Json>('activity.export', query.filters);
      final csv = data['csv'];
      if (csv is! String) {
        throw const ApiFailure('server', 'Unexpected reply from the server.');
      }
      // The mark at the start tells Excel the file is UTF-8.
      ref
          .read(fileSaverProvider)
          .save(ActivityPage.fileName, csv.startsWith('﻿') ? csv : '﻿$csv');
      showAcSnack(
        '${count == null ? 'Downloaded the activity log.' : 'Downloaded $count ${count == 1 ? 'entry' : 'entries'}.'} '
        'The file opens in Excel or Google Sheets.',
      );
      // The download is itself logged.
      if (mounted) unawaited(_load());
    } on ApiFailure catch (e) {
      recheckIfSignedOut(ref, e);
      showAcSnack(
        "We couldn't download the activity log.",
        actionLabel: 'Try again',
        onAction: _download,
      );
    }
    if (mounted) setState(() => _exporting = false);
  }

  @override
  Widget build(BuildContext context) {
    final (title, lead) = pageHeads[Routes.activity]!;
    final data = _data;

    if (!_everLoaded) {
      return AcPage(
        title: title,
        lead: lead,
        child: _failed
            ? AcPageState.error(onRetry: _load)
            : const AcPageState.loading(),
      );
    }

    final canWrite = ref.watch(canWriteProvider);
    final Widget list;
    if (_failed) {
      list = AcPageState.error(onRetry: _load);
    } else if (data == null) {
      list = const AcPageState.loading();
    } else if (data.total == 0 && !_query.filtered) {
      list = const AcPageState.empty(
        icon: Icons.schedule,
        title: 'No changes yet',
        text:
            'When someone changes a setting, replaces a key, switches '
            'provider, gives free plans or deletes an account, it is listed '
            'here.',
      );
    } else if (data.rows.isEmpty) {
      list = AcPageState.empty(
        icon: Icons.search,
        title: 'Nothing matches',
        text: 'No entries match these filters.',
        action: AcButton(
          label: 'Clear filters',
          kind: AcButtonKind.secondary,
          onPressed: _clear,
        ),
      );
    } else {
      list = AnimatedOpacity(
        opacity: _loading ? 0.6 : 1,
        duration: VtMotion.of(context, VtMotion.state),
        child: _table(data),
      );
    }

    final names = <String>{
      for (final a in _admins ?? const <AdminRow>[])
        if (a.name.isNotEmpty) a.name,
      if (_query.who.isNotEmpty) _query.who,
    }.toList();

    return AcPage(
      title: title,
      lead: lead,
      actions: [
        AcButton(
          label: 'Download as a file',
          kind: AcButtonKind.secondary,
          loading: _exporting,
          onPressed: canWrite ? _download : null,
          disabledReason: viewOnlyReason,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ListToolbar(
            search: SearchBox(
              label: 'Search the log',
              controller: _search,
              onChanged: _typed,
              onSubmitted: _searchNow,
            ),
            rest: [
              _WhoSelect(
                names: names,
                value: _query.who,
                onChanged: (w) => _go(_query.copyWith(who: w, page: 1)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: VtSpace.x4),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AcSegmented<int>(
                  label: 'Time period',
                  options: ActivityQuery.ranges,
                  value: _query.days,
                  onChanged: (d) => _go(_query.copyWith(days: d, page: 1)),
                ),
                FilterChips<String>(
                  label: 'Filter by area',
                  options: [
                    ('', 'All areas'),
                    for (final a in ActivityQuery.areas) (a, a),
                  ],
                  value: _query.area,
                  onChanged: (a) => _go(_query.copyWith(area: a, page: 1)),
                ),
              ],
            ),
          ),
          Semantics(container: true, liveRegion: true, child: list),
        ],
      ),
    );
  }

  Widget _table(Page<LogRow> data) {
    final c = context.vt;
    final size = data.pageSize < 1 ? 20 : data.pageSize;
    final from = (data.page - 1) * size;
    final pages = (data.total / size).ceil();
    return AcPanel(
      flush: true,
      footer: ListFooter(
        text:
            'Showing ${from + 1} to ${from + data.rows.length} of '
            '${data.total}. Select an entry to see the detail. Deleted '
            "accounts are logged without the person's email address.",
        onPrevious: data.page > 1
            ? () => _go(_query.copyWith(page: data.page - 1))
            : null,
        onNext: data.page < pages
            ? () => _go(_query.copyWith(page: data.page + 1))
            : null,
      ),
      child: AcDataTable(
        columns: const [
          AcColumn('When', flex: 2),
          AcColumn('Who', flex: 2),
          AcColumn('What changed', flex: 5, primary: true),
          AcColumn('Area', flex: 2),
        ],
        rows: [
          for (final l in data.rows)
            AcTableRow(
              onTap: () => setState(() => _open = _open == l.id ? null : l.id),
              semanticLabel:
                  '${_open == l.id ? 'Hide' : 'Show'} the detail of: '
                  '${l.summary}',
              cells: [
                Text(whenText(l.at), style: TextStyle(color: c.muted)),
                Text(l.who),
                Text(l.summary),
                AcPill(l.area),
              ],
              detail: _open == l.id ? _detail(l) : null,
            ),
        ],
      ),
    );
  }

  Widget _detail(LogRow l) {
    final c = context.vt;
    final caption = VtText.caption.copyWith(color: c.muted);
    final admins = _admins;
    AdminRow? actor;
    for (final a in admins ?? const <AdminRow>[]) {
      if (a.name == l.who) actor = a;
    }
    final hasValues = l.before != null || l.after != null;
    return Column(
      key: ValueKey('log-detail-${l.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Facts([
          ('When', Text('${whenText(l.at)}, your local time')),
          (
            'Who',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l.who),
                if (admins != null)
                  Text(
                    actor == null
                        ? 'No longer an admin'
                        : '${actor.email}, ${actor.role.label}',
                    style: caption,
                  ),
              ],
            ),
          ),
          ('Area', Text(l.area)),
          if (hasValues) ...[
            ('Before', Text(logValue(l.before))),
            ('After', Text(logValue(l.after))),
          ],
        ]),
        const SizedBox(height: 12),
        Text(
          '${l.summary}. '
          '${hasValues ? '' : 'This kind of change has no before and after values. '}'
          'Entry number ${l.id}.',
          style: caption,
        ),
      ],
    );
  }
}

/// The "changed by" select: Everyone, or one admin by name.
class _WhoSelect extends StatelessWidget {
  const _WhoSelect({
    required this.names,
    required this.value,
    required this.onChanged,
  });

  final List<String> names;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final style = VtText.body.copyWith(color: c.ink);
    return Semantics(
      container: true,
      label: 'Changed by',
      child: Container(
        width: 220,
        height: kAcControl,
        padding: const EdgeInsets.only(left: 14, right: 8),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.lineStrong),
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            style: style,
            dropdownColor: c.surface,
            focusColor: c.sunken,
            borderRadius: BorderRadius.circular(VtRadius.m),
            icon: Icon(Icons.expand_more, size: 20, color: c.muted),
            onChanged: (v) => onChanged(v ?? ''),
            items: [
              const DropdownMenuItem(value: '', child: Text('Everyone')),
              for (final n in names)
                DropdownMenuItem(
                  value: n,
                  child: Text(n, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
