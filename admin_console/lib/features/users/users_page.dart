import 'dart:async';

import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'list_kit.dart';

/// The list address (with its search, filter and page) the person last
/// opened a user from, so "All users" on the detail page returns there.
final usersListLocationProvider = StateProvider<String>((ref) => Routes.users);

/// What the list is showing. It lives in the address (`?q=&filter=&page=`)
/// so Back, a reload and a shared link all return to the same view.
@immutable
class UsersQuery {
  const UsersQuery({this.q = '', this.filter = 'all', this.page = 1});

  factory UsersQuery.fromUri(Uri uri) {
    final p = uri.queryParameters;
    final filter = p['filter'];
    return UsersQuery(
      q: (p['q'] ?? '').trim(),
      filter: filters.any((f) => f.$1 == filter) ? filter! : 'all',
      page: (int.tryParse(p['page'] ?? '') ?? 1).clamp(1, 1 << 30),
    );
  }

  static const filters = [
    ('all', 'Everyone'),
    ('pro', 'Pro'),
    ('free', 'Free'),
    ('out', 'Used all free plans'),
  ];

  final String q;
  final String filter;
  final int page;

  bool get filtered => q.isNotEmpty || filter != 'all';

  UsersQuery copyWith({String? q, String? filter, int? page}) => UsersQuery(
    q: q ?? this.q,
    filter: filter ?? this.filter,
    page: page ?? this.page,
  );

  String get location => Uri(
    path: Routes.users,
    queryParameters: {
      if (q.isNotEmpty) 'q': q,
      if (filter != 'all') 'filter': filter,
      if (page != 1) 'page': '$page',
    }.nullIfEmpty,
  ).toString();

  Map<String, Object?> get params => {
    if (q.isNotEmpty) 'q': q,
    'filter': filter,
    'page': page,
  };

  @override
  bool operator ==(Object other) =>
      other is UsersQuery &&
      other.q == q &&
      other.filter == filter &&
      other.page == page;

  @override
  int get hashCode => Object.hash(q, filter, page);
}

extension on Map<String, String> {
  Map<String, String>? get nullIfEmpty => isEmpty ? null : this;
}

/// Users: search by email, filter, page through, open one.
class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});

  /// How long typing must pause before the search is sent.
  static const searchDelay = Duration(milliseconds: 300);

  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  final _search = TextEditingController();
  late final _router = ref.read(routerProvider);
  Timer? _debounce;
  UsersQuery _query = const UsersQuery();
  Page<UserRow>? _data;
  bool _loading = true;
  bool _failed = false;
  bool _everLoaded = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_onRoute);
    _query = _fromAddress() ?? _query;
    _search.text = _query.q;
    _load();
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_onRoute);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  UsersQuery? _fromAddress() {
    final uri = _router.routerDelegate.currentConfiguration.uri;
    return uri.path == Routes.users ? UsersQuery.fromUri(uri) : null;
  }

  /// The address changed (a control here, or Back and Forward).
  void _onRoute() {
    final next = _fromAddress();
    if (!mounted || next == null || next == _query) return;
    setState(() => _query = next);
    if (_debounce == null && _search.text.trim() != next.q) {
      _search.text = next.q;
    }
    _load();
  }

  void _go(UsersQuery next) {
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
        await ref.read(adminApiProvider).call<Json>('users.list', query.params),
        UserRow.fromJson,
      );
      if (!mounted || seq != _seq) return;
      // A page past the end (rows were deleted, or a hand-typed address).
      if (page.rows.isEmpty && page.total > 0 && query.page > 1) {
        final size = page.pageSize < 1 ? 8 : page.pageSize;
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

  void _typed(String text) {
    _debounce?.cancel();
    _debounce = Timer(UsersPage.searchDelay, () => _searchNow(_search.text));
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
    _go(const UsersQuery());
  }

  void _open(UserRow u) {
    ref.read(usersListLocationProvider.notifier).state = _query.location;
    _router.go('${Routes.users}/${u.id}');
  }

  @override
  Widget build(BuildContext context) {
    final (title, lead) = pageHeads[Routes.users]!;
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

    final Widget list;
    if (_failed) {
      list = AcPageState.error(onRetry: _load);
    } else if (data == null) {
      list = const AcPageState.loading();
    } else if (data.total == 0 && !_query.filtered) {
      list = const AcPageState.empty(
        icon: Icons.people_outline,
        title: 'No one has signed up yet',
        text:
            'When people create an account in the app, they appear here, '
            'newest first.',
      );
    } else if (data.rows.isEmpty) {
      list = AcPageState.empty(
        icon: Icons.search,
        title: 'No user matches that',
        text: _query.q.isNotEmpty
            ? 'Nobody\'s email contains "${_query.q}". Check the spelling, '
                  'or try just part of the address.'
            : 'No users match this filter.',
        action: AcButton(
          label: 'Clear search and filters',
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

    return AcPage(
      title: title,
      lead: lead,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ListToolbar(
            search: SearchBox(
              label: 'Search by email',
              controller: _search,
              onChanged: _typed,
              onSubmitted: _searchNow,
            ),
            rest: [
              FilterChips<String>(
                label: 'Filter users',
                options: UsersQuery.filters,
                value: _query.filter,
                onChanged: (f) => _go(_query.copyWith(filter: f, page: 1)),
              ),
            ],
          ),
          Semantics(container: true, liveRegion: true, child: list),
        ],
      ),
    );
  }

  Widget _table(Page<UserRow> data) {
    final c = context.vt;
    final size = data.pageSize < 1 ? 8 : data.pageSize;
    final from = (data.page - 1) * size;
    final pages = (data.total / size).ceil();
    final muted = TextStyle(color: c.muted);
    const tnum = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
    return AcPanel(
      flush: true,
      footer: ListFooter(
        text:
            'Showing ${from + 1} to ${from + data.rows.length} of '
            '${data.total}${_query.filtered ? ' matching' : ', newest first'}',
        onPrevious: data.page > 1
            ? () => _go(_query.copyWith(page: data.page - 1))
            : null,
        onNext: data.page < pages
            ? () => _go(_query.copyWith(page: data.page + 1))
            : null,
      ),
      child: AcDataTable(
        columns: const [
          AcColumn('Email', flex: 5, primary: true),
          AcColumn('Joined', flex: 2),
          AcColumn('Membership', flex: 2),
          AcColumn('Free plans left', flex: 2, numeric: true),
          AcColumn('Plans created', flex: 2, numeric: true),
          AcColumn('Last active', flex: 2),
        ],
        rows: [
          for (final u in data.rows)
            AcTableRow(
              onTap: () => _open(u),
              semanticLabel: 'Open ${u.email}',
              cells: [
                AcLink(u.email, onPressed: () => _open(u)),
                Text(dateFull(u.joinedAt)),
                MembershipPill(u.isPro),
                Text(
                  u.isPro == true ? 'Unlimited' : '${u.freeLeft}',
                  style: tnum,
                ),
                Text('${u.plans}', style: tnum),
                Text(agoText(u.lastActiveAt), style: muted),
              ],
            ),
        ],
      ),
    );
  }
}

/// Pro, Free, or "Not available" while the console has no subscription
/// data (RevenueCat has not sent any yet).
class MembershipPill extends StatelessWidget {
  const MembershipPill(this.isPro, {super.key});

  final bool? isPro;

  static const unavailable = 'Not available';
  static const unavailableWhy =
      "Pro status comes from RevenueCat, which hasn't sent any subscription "
      'data yet.';

  @override
  Widget build(BuildContext context) => switch (isPro) {
    true => const AcPill('Pro', tone: AcTone.pro),
    false => const AcPill('Free'),
    null => const Tooltip(message: unavailableWhy, child: AcPill(unavailable)),
  };
}
