/// Dart mirrors of the `admin-api` contract types
/// (docs/superpowers/plans/2026-11-23-admin-console.md, "Shared contract").
///
/// Every class is immutable and built with `fromJson` from the server's
/// snake_case JSON. Field names are the contract's, in camelCase.
library;

import 'package:flutter/foundation.dart';

typedef Json = Map<String, Object?>;

Json _map(Object? v) => v is Map ? v.cast<String, Object?>() : const {};
List<T> _list<T>(Object? v, T Function(Json) of) =>
    v is List ? List.unmodifiable(v.map((e) => of(_map(e)))) : const [];
String _s(Object? v) => v is String ? v : (v?.toString() ?? '');
String? _sn(Object? v) => v is String ? v : null;
int _i(Object? v) => v is num ? v.toInt() : 0;
int? _in(Object? v) => v is num ? v.toInt() : null;
double _d(Object? v) => v is num ? v.toDouble() : 0;
double? _dn(Object? v) => v is num ? v.toDouble() : null;
bool _b(Object? v) => v == true;
bool? _bn(Object? v) => v is bool ? v : null;
DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// A failed `admin-api` call.
///
/// [code] is one of the contract's codes: `unauthenticated`, `not_admin`,
/// `mfa_required`, `forbidden`, `invalid`, `not_found`, `conflict`,
/// `rate_limited`, `provider_unreachable`, `provider_rejected`, `server`;
/// or one the console adds: `offline` (no connection; see [notSent]) or
/// `timeout` (no answer in time).
@immutable
class ApiFailure implements Exception {
  const ApiFailure(this.code, this.message, [this.details]);

  factory ApiFailure.fromJson(Json json) => ApiFailure(
    _s(json['code']).isEmpty ? 'server' : _s(json['code']),
    _s(json['message']),
    json['details'] is Map ? _map(json['details']) : null,
  );

  /// The request was sent (or may have been) and the connection failed
  /// before an answer came back. For a write, the outcome is unknown.
  const ApiFailure.offline()
    : code = 'offline',
      message = "We couldn't reach VitalTable.",
      details = null;

  /// The browser was offline, so nothing was sent. The one case in which
  /// "nothing was changed" is known to be true.
  const ApiFailure.notSent()
    : code = 'offline',
      message = "You're offline.",
      details = const {'sent': false};

  /// No answer within the time allowed. For a write, the outcome is
  /// unknown: it may still have gone through.
  const ApiFailure.timeout()
    : code = 'timeout',
      message = 'VitalTable is taking too long to answer.',
      details = null;

  final String code;
  final String message;
  final Json? details;

  bool get isOffline => code == 'offline';

  /// True only when the request never left the browser.
  bool get notSent => isOffline && details?['sent'] == false;

  /// The server did part of the work and then failed (`details.partial`).
  /// Its [message] says what was and was not done; do not retry blindly.
  bool get partial => details?['partial'] == true;

  @override
  String toString() => 'ApiFailure($code: $message)';
}

enum AdminRole {
  owner('Owner'),
  admin('Admin'),
  viewer('Viewer');

  const AdminRole(this.label);

  /// As shown in the console.
  final String label;

  static AdminRole parse(Object? v) => switch (v) {
    'owner' => owner,
    'admin' => admin,
    _ => viewer,
  };
}

/// The signed-in admin. `me.get`.
@immutable
class Me {
  const Me({
    required this.userId,
    required this.email,
    required this.name,
    required this.role,
    required this.status,
    required this.twoStepOn,
    required this.recoveryLeft,
  });

  factory Me.fromJson(Json j) => Me(
    userId: _s(j['user_id']),
    email: _s(j['email']),
    name: _s(j['name']),
    role: AdminRole.parse(j['role']),
    status: _s(j['status']),
    twoStepOn: _b(j['two_step_on']),
    recoveryLeft: _i(j['recovery_left']),
  );

  final String userId;
  final String email;
  final String name;
  final AdminRole role;

  /// `invited` or `active`.
  final String status;
  final bool twoStepOn;
  final int recoveryLeft;

  bool get isActive => status == 'active';

  /// Owner and Admin may change things; a Viewer may not.
  bool get canWrite => role != AdminRole.viewer;
  bool get isOwner => role == AdminRole.owner;

  /// The name to show: the saved name, or the email until one is saved.
  String get displayName => name.trim().isEmpty ? email : name;
}

/// One page of a server-paged list.
@immutable
class Page<T> {
  const Page({
    required this.rows,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  factory Page.fromJson(Json j, T Function(Json) row) => Page(
    rows: _list(j['rows'], row),
    total: _i(j['total']),
    page: _i(j['page']),
    pageSize: _i(j['page_size']),
  );

  final List<T> rows;
  final int total;
  final int page;
  final int pageSize;
}

@immutable
class ProviderRef {
  const ProviderRef({required this.id, required this.name, this.modelLabel});

  factory ProviderRef.fromJson(Json j) => ProviderRef(
    id: _s(j['id']),
    name: _s(j['name']),
    modelLabel: _sn(j['model_label']),
  );

  final String id;
  final String name;

  /// Present on the active provider only.
  final String? modelLabel;
}

/// "Is plan creation working", one calculation shared by Overview, the
/// navigation dot, Plan health and AI provider.
@immutable
class PlanStatus {
  const PlanStatus({
    required this.state,
    required this.headline,
    required this.detail,
    required this.active,
    required this.fallback,
    required this.firstTimePct,
    required this.lastPlanAt,
    required this.typicalWaitS,
  });

  factory PlanStatus.fromJson(Json j) => PlanStatus(
    state: _s(j['state']),
    headline: _s(j['headline']),
    detail: _s(j['detail']),
    active: ProviderRef.fromJson(_map(j['active'])),
    fallback: j['fallback'] is Map
        ? ProviderRef.fromJson(_map(j['fallback']))
        : null,
    firstTimePct: _dn(j['first_time_pct']),
    lastPlanAt: _t(j['last_plan_at']),
    typicalWaitS: _dn(j['typical_wait_s']),
  );

  /// `ok`, `covered` (the fallback is carrying it) or `down`.
  final String state;
  final String headline;
  final String detail;
  final ProviderRef active;
  final ProviderRef? fallback;
  final double? firstTimePct;
  final DateTime? lastPlanAt;
  final double? typicalWaitS;
}

@immutable
class Attention {
  const Attention({
    required this.tone,
    required this.text,
    required this.linkLabel,
    required this.go,
    this.sel,
  });

  factory Attention.fromJson(Json j) => Attention(
    tone: _s(j['tone']),
    text: _s(j['text']),
    linkLabel: _s(j['link_label']),
    go: _s(j['go']),
    sel: _sn(j['sel']),
  );

  /// `warn`, `bad` or `info`.
  final String tone;
  final String text;
  final String linkLabel;

  /// `provider`, `settings`, `admins` or `health`.
  final String go;

  /// A provider id to select on the AI provider page.
  final String? sel;
}

@immutable
class Point {
  const Point({required this.day, required this.v});

  factory Point.fromJson(Json j) => Point(day: _s(j['day']), v: _d(j['v']));

  /// `YYYY-MM-DD`, UTC.
  final String day;
  final double v;
}

@immutable
class Bar {
  const Bar({required this.label, required this.v});

  factory Bar.fromJson(Json j) => Bar(label: _s(j['label']), v: _i(j['v']));

  final String label;
  final int v;
}

@immutable
class OverviewCells {
  const OverviewCells({
    required this.signups,
    required this.signupsPrev,
    required this.plans,
    required this.plansPrev,
    required this.usedAllFree,
    required this.usedAllFreePct,
    required this.pro,
    required this.proJoined,
    required this.failed,
    required this.failedPct,
    required this.aiRequestsToday,
    required this.aiCostToday,
  });

  factory OverviewCells.fromJson(Json j) {
    final pro = j['pro'] is Map ? _map(j['pro']) : null;
    return OverviewCells(
      signups: _i(_map(j['signups'])['value']),
      signupsPrev: _i(_map(j['signups'])['prev']),
      plans: _i(_map(j['plans'])['value']),
      plansPrev: _i(_map(j['plans'])['prev']),
      usedAllFree: _i(_map(j['used_all_free'])['value']),
      usedAllFreePct: _d(_map(j['used_all_free'])['pct']),
      pro: pro == null ? null : _i(pro['value']),
      proJoined: pro == null ? null : _i(pro['joined']),
      failed: _i(_map(j['failed'])['value']),
      failedPct: _d(_map(j['failed'])['pct']),
      aiRequestsToday: _i(_map(j['ai_today'])['requests']),
      aiCostToday: _d(_map(j['ai_today'])['cost']),
    );
  }

  final int signups;
  final int signupsPrev;
  final int plans;
  final int plansPrev;
  final int usedAllFree;
  final double usedAllFreePct;

  /// Null (with [proJoined]) until the subscriptions mirror has data.
  final int? pro;
  final int? proJoined;
  final int failed;
  final double failedPct;
  final int aiRequestsToday;
  final double aiCostToday;
}

/// `overview.get`.
@immutable
class Overview {
  const Overview({
    required this.status,
    required this.cells,
    required this.signups,
    required this.plans,
    required this.attention,
    required this.latest,
  });

  factory Overview.fromJson(Json j) => Overview(
    status: PlanStatus.fromJson(_map(j['status'])),
    cells: OverviewCells.fromJson(_map(j['cells'])),
    signups: _list(_map(j['series'])['signups'], Point.fromJson),
    plans: _list(_map(j['series'])['plans'], Point.fromJson),
    attention: _list(j['attention'], Attention.fromJson),
    latest: _list(j['latest'], LogRow.fromJson),
  );

  final PlanStatus status;
  final OverviewCells cells;
  final List<Point> signups;
  final List<Point> plans;
  final List<Attention> attention;
  final List<LogRow> latest;
}

@immutable
class Funnel {
  const Funnel({
    required this.signedUp,
    required this.firstPlan,
    required this.usedAllFree,
    required this.subscribed,
  });

  factory Funnel.fromJson(Json j) => Funnel(
    signedUp: _i(j['signed_up']),
    firstPlan: _i(j['first_plan']),
    usedAllFree: _i(j['used_all_free']),
    subscribed: _in(j['subscribed']),
  );

  final int signedUp;
  final int firstPlan;
  final int usedAllFree;

  /// Null until the subscriptions mirror has data.
  final int? subscribed;
}

/// `analytics.get`.
@immutable
class Analytics {
  const Analytics({
    required this.signups,
    required this.plans,
    required this.failRate,
    required this.funnel,
    required this.diets,
    required this.goals,
    required this.households,
  });

  factory Analytics.fromJson(Json j) => Analytics(
    signups: _list(j['signups'], Point.fromJson),
    plans: _list(j['plans'], Point.fromJson),
    failRate: _list(j['fail_rate'], Point.fromJson),
    funnel: Funnel.fromJson(_map(j['funnel'])),
    diets: _list(_map(j['top'])['diets'], Bar.fromJson),
    goals: _list(_map(j['top'])['goals'], Bar.fromJson),
    households: _list(_map(j['top'])['households'], Bar.fromJson),
  );

  final List<Point> signups;
  final List<Point> plans;
  final List<Point> failRate;
  final Funnel funnel;
  final List<Bar> diets;
  final List<Bar> goals;
  final List<Bar> households;
}

@immutable
class ServiceState {
  const ServiceState({
    required this.name,
    required this.state,
    required this.note,
  });

  factory ServiceState.fromJson(Json j) => ServiceState(
    name: _s(j['name']),
    state: _s(j['state']),
    note: _s(j['note']),
  );

  final String name;

  /// `ok`, `warn` or `bad`.
  final String state;
  final String note;
}

@immutable
class PlanFailure {
  const PlanFailure({
    required this.at,
    required this.provider,
    required this.reasonKind,
    required this.reasonText,
    required this.userId,
    required this.email,
    required this.userGone,
    required this.wasFallback,
    required this.tries,
  });

  factory PlanFailure.fromJson(Json j) => PlanFailure(
    at: _t(j['at']),
    provider: _s(j['provider']),
    reasonKind: _s(j['reason_kind']),
    reasonText: _s(j['reason_text']),
    userId: _sn(j['user_id']),
    email: _sn(j['email']),
    userGone: _b(j['user_gone']),
    wasFallback: _b(j['was_fallback']),
    tries: _i(j['tries']),
  );

  final DateTime? at;
  final String provider;
  final String reasonKind;
  final String reasonText;
  final String? userId;

  /// Null when the account has been deleted.
  final String? email;
  final bool userGone;
  final bool wasFallback;

  /// How many provider tries this failed plan request made.
  final int tries;
}

@immutable
class FailureReason {
  const FailureReason({
    required this.kind,
    required this.label,
    required this.count,
  });

  factory FailureReason.fromJson(Json j) => FailureReason(
    kind: _s(j['kind']),
    label: _s(j['label']),
    count: _i(j['count']),
  );

  final String kind;
  final String label;
  final int count;
}

/// `health.get`.
@immutable
class Health {
  const Health({
    required this.status,
    required this.services,
    required this.failures,
    required this.reasons,
  });

  factory Health.fromJson(Json j) => Health(
    status: PlanStatus.fromJson(_map(j['status'])),
    services: _list(j['services'], ServiceState.fromJson),
    failures: _list(j['failures'], PlanFailure.fromJson),
    reasons: _list(j['reasons'], FailureReason.fromJson),
  );

  final PlanStatus status;
  final List<ServiceState> services;
  final List<PlanFailure> failures;
  final List<FailureReason> reasons;
}

/// One app user in `users.list`.
@immutable
class UserRow {
  const UserRow({
    required this.id,
    required this.email,
    required this.joinedAt,
    required this.isPro,
    required this.freeLeft,
    required this.plans,
    required this.lastActiveAt,
  });

  factory UserRow.fromJson(Json j) => UserRow(
    id: _s(j['id']),
    email: _s(j['email']),
    joinedAt: _t(j['joined_at']),
    isPro: _bn(j['is_pro']),
    freeLeft: _i(j['free_left']),
    plans: _i(j['plans']),
    lastActiveAt: _t(j['last_active_at']),
  );

  final String id;
  final String email;
  final DateTime? joinedAt;

  /// Null until the subscriptions mirror has data.
  final bool? isPro;
  final int freeLeft;
  final int plans;
  final DateTime? lastActiveAt;
}

@immutable
class PlanGrant {
  const PlanGrant({
    required this.amount,
    required this.by,
    required this.at,
    required this.reason,
  });

  factory PlanGrant.fromJson(Json j) => PlanGrant(
    amount: _i(j['amount']),
    by: _s(j['by']),
    at: _t(j['at']),
    reason: _s(j['reason']),
  );

  final int amount;
  final String by;
  final DateTime? at;
  final String reason;
}

@immutable
class PlanSummary {
  const PlanSummary({
    required this.id,
    required this.title,
    required this.createdAt,
  });

  factory PlanSummary.fromJson(Json j) => PlanSummary(
    id: _s(j['id']),
    title: _s(j['title']),
    createdAt: _t(j['created_at']),
  );

  final String id;
  final String title;
  final DateTime? createdAt;
}

/// `users.get`: a [UserRow] plus the detail page's extras.
@immutable
class UserDetail extends UserRow {
  const UserDetail({
    required super.id,
    required super.email,
    required super.joinedAt,
    required super.isPro,
    required super.freeLeft,
    required super.plans,
    required super.lastActiveAt,
    required this.signsInWith,
    required this.store,
    required this.renewsAt,
    required this.grants,
    required this.planList,
    required this.startFree,
  });

  factory UserDetail.fromJson(Json j) {
    final row = UserRow.fromJson(j);
    return UserDetail(
      id: row.id,
      email: row.email,
      joinedAt: row.joinedAt,
      isPro: row.isPro,
      freeLeft: row.freeLeft,
      plans: row.plans,
      lastActiveAt: row.lastActiveAt,
      signsInWith: _s(j['signs_in_with']),
      store: _sn(j['store']),
      renewsAt: _t(j['renews_at']),
      grants: _list(j['grants'], PlanGrant.fromJson),
      planList: _list(j['plan_list'], PlanSummary.fromJson),
      startFree: _i(j['start_free']),
    );
  }

  /// `apple` or `email`.
  final String signsInWith;

  /// `app_store`, `play` or null.
  final String? store;
  final DateTime? renewsAt;
  final List<PlanGrant> grants;
  final List<PlanSummary> planList;
  final int startFree;
}

@immutable
class AiModel {
  const AiModel({
    required this.id,
    required this.label,
    required this.costPerPlan,
  });

  factory AiModel.fromJson(Json j) => AiModel(
    id: _s(j['id']),
    label: _s(j['label']),
    costPerPlan: _dn(j['cost_per_plan']),
  );

  final String id;
  final String label;
  final double? costPerPlan;
}

@immutable
class ProviderKey {
  const ProviderKey({
    required this.last4,
    required this.updatedAt,
    required this.updatedBy,
  });

  factory ProviderKey.fromJson(Json j) => ProviderKey(
    last4: _s(j['last4']),
    updatedAt: _t(j['updated_at']),
    updatedBy: _s(j['updated_by']),
  );

  /// The only part of a saved key the console ever sees.
  final String last4;
  final DateTime? updatedAt;
  final String updatedBy;
}

@immutable
class ProviderTest {
  const ProviderTest({
    required this.ok,
    required this.at,
    required this.ms,
    required this.errorKind,
  });

  factory ProviderTest.fromJson(Json j) => ProviderTest(
    ok: _b(j['ok']),
    at: _t(j['at']),
    ms: _i(j['ms']),
    errorKind: _sn(j['error_kind']),
  );

  final bool ok;
  final DateTime? at;
  final int ms;

  /// `rejected`, `unreachable` or null.
  final String? errorKind;
}

/// The contract's `Provider` type. Named `AiProvider` here so it does not
/// collide with Riverpod's `Provider`.
@immutable
class AiProvider {
  const AiProvider({
    required this.id,
    required this.name,
    required this.maker,
    required this.model,
    required this.models,
    required this.isActive,
    required this.isFallback,
    required this.key,
    required this.accountId,
    required this.test,
    required this.usable,
  });

  factory AiProvider.fromJson(Json j) => AiProvider(
    id: _s(j['id']),
    name: _s(j['name']),
    maker: _s(j['maker']),
    model: _s(j['model']),
    models: _list(j['models'], AiModel.fromJson),
    isActive: _b(j['is_active']),
    isFallback: _b(j['is_fallback']),
    key: j['key'] is Map ? ProviderKey.fromJson(_map(j['key'])) : null,
    accountId: _sn(j['account_id']),
    test: j['test'] is Map ? ProviderTest.fromJson(_map(j['test'])) : null,
    usable: _b(j['usable']),
  );

  /// `claude`, `gemini`, `openai` or `cloudflare`.
  final String id;
  final String name;
  final String maker;
  final String model;
  final List<AiModel> models;
  final bool isActive;
  final bool isFallback;
  final ProviderKey? key;

  /// Cloudflare only; not secret.
  final String? accountId;
  final ProviderTest? test;

  /// Has a key and its last test passed.
  final bool usable;
}

@immutable
class MonthSpend {
  const MonthSpend({
    required this.spend,
    required this.warnAt,
    required this.projected,
    required this.byProvider,
  });

  factory MonthSpend.fromJson(Json j) => MonthSpend(
    spend: _d(j['spend']),
    warnAt: _d(j['warn_at']),
    projected: _d(j['projected']),
    byProvider: {
      for (final e
          in (j['by_provider'] is List ? j['by_provider']! as List : const []))
        _s(_map(e)['id']): _d(_map(e)['spend']),
    },
  );

  final double spend;
  final double warnAt;
  final double projected;

  /// Provider id to month-to-date spend.
  final Map<String, double> byProvider;
}

@immutable
class Neurons {
  const Neurons({
    required this.used,
    required this.limit,
    required this.resetsAt,
    required this.state,
  });

  factory Neurons.fromJson(Json j) => Neurons(
    used: _i(j['used']),
    limit: _i(j['limit']),
    resetsAt: _t(j['resets_at']),
    state: _s(j['state']),
  );

  final int used;
  final int limit;
  final DateTime? resetsAt;

  /// `normal`, `near` or `over`.
  final String state;
}

/// `providers.get`.
@immutable
class ProvidersState {
  const ProvidersState({
    required this.providers,
    required this.month,
    required this.neurons,
  });

  factory ProvidersState.fromJson(Json j) => ProvidersState(
    providers: _list(j['providers'], AiProvider.fromJson),
    month: MonthSpend.fromJson(_map(j['month'])),
    neurons: Neurons.fromJson(_map(j['neurons'])),
  );

  final List<AiProvider> providers;
  final MonthSpend month;
  final Neurons neurons;
}

/// `providers.usage`.
@immutable
class Usage {
  const Usage({
    required this.requests,
    required this.tokensIn,
    required this.tokensOut,
    required this.failed,
    required this.cost,
  });

  factory Usage.fromJson(Json j) => Usage(
    requests: _i(j['requests']),
    tokensIn: _i(j['tokens_in']),
    tokensOut: _i(j['tokens_out']),
    failed: _i(j['failed']),
    cost: _d(j['cost']),
  );

  final int requests;
  final int tokensIn;
  final int tokensOut;
  final int failed;
  final double cost;
}

/// One app setting. [value] is a bool, number or string depending on [key].
@immutable
class Setting {
  const Setting({
    required this.key,
    required this.value,
    required this.version,
    required this.updatedBy,
    required this.updatedAt,
    required this.editable,
  });

  factory Setting.fromJson(Json j) => Setting(
    key: _s(j['key']),
    value: j['value'],
    version: _i(j['version']),
    updatedBy: _sn(j['updated_by']),
    updatedAt: _t(j['updated_at']),
    editable: j['editable'] != false,
  );

  final String key;
  final Object? value;
  final int version;
  final String? updatedBy;
  final DateTime? updatedAt;

  /// False for server-side values shown for reference (`latestVersion`).
  final bool editable;
}

/// One entry of a 409 from `settings.save` (`details.conflicts`).
@immutable
class SettingConflict {
  const SettingConflict({
    required this.key,
    required this.theirs,
    required this.theirsBy,
    required this.version,
  });

  factory SettingConflict.fromJson(Json j) => SettingConflict(
    key: _s(j['key']),
    theirs: j['theirs'],
    theirsBy: _s(j['theirs_by']),
    version: _i(j['version']),
  );

  /// The conflicts carried by a `conflict` failure; empty for any other.
  static List<SettingConflict> of(ApiFailure failure) =>
      _list(failure.details?['conflicts'], SettingConflict.fromJson);

  final String key;
  final Object? theirs;
  final String theirsBy;
  final int version;
}

@immutable
class AdminRow {
  const AdminRow({
    required this.userId,
    required this.email,
    required this.name,
    required this.role,
    required this.status,
    required this.twoStep,
    required this.lastSignInAt,
    required this.invitedAt,
    required this.acceptedAt,
    required this.isMe,
  });

  factory AdminRow.fromJson(Json j) => AdminRow(
    userId: _s(j['user_id']),
    email: _s(j['email']),
    name: _s(j['name']),
    role: AdminRole.parse(j['role']),
    status: _s(j['status']),
    twoStep: _s(j['two_step']),
    lastSignInAt: _t(j['last_sign_in_at']),
    invitedAt: _t(j['invited_at']),
    acceptedAt: _t(j['accepted_at']),
    isMe: _b(j['is_me']),
  );

  final String userId;
  final String email;
  final String name;
  final AdminRole role;

  /// `invited`, `expired` or `active`.
  final String status;

  /// `on`, `pending` or `none`.
  final String twoStep;
  final DateTime? lastSignInAt;
  final DateTime? invitedAt;
  final DateTime? acceptedAt;
  final bool isMe;
}

/// One activity log entry.
@immutable
class LogRow {
  const LogRow({
    required this.id,
    required this.at,
    required this.who,
    required this.area,
    required this.summary,
    required this.before,
    required this.after,
  });

  factory LogRow.fromJson(Json j) => LogRow(
    id: _s(j['id']),
    at: _t(j['at']),
    who: _s(j['who']),
    area: _s(j['area']),
    summary: _s(j['summary']),
    before: j['before'],
    after: j['after'],
  );

  final String id;
  final DateTime? at;
  final String who;

  /// `Settings`, `AI provider`, `Users` or `Admins`.
  final String area;
  final String summary;
  final Object? before;
  final Object? after;
}

/// Decodes a JSON list of objects, for actions that return `T[]`
/// (`settings.get`, `admins.list`).
List<T> listOf<T>(Object? data, T Function(Json) of) => _list(data, of);

/// Decodes a JSON object, for actions that return one `T`.
T objectOf<T>(Object? data, T Function(Json) of) => of(_map(data));

/// The `codes` of `me.setup.complete` and `me.recovery.regenerate`.
List<String> codesOf(Object? data) => [
  for (final c
      in (_map(data)['codes'] is List
          ? _map(data)['codes']! as List
          : const []))
    _s(c),
];

/// A RevenueCat secret as the console sees it: never the secret itself.
@immutable
class SecretInfo {
  const SecretInfo({
    required this.source,
    required this.last4,
    required this.updatedAt,
    required this.updatedBy,
    required this.testOk,
    required this.testAt,
    required this.testError,
  });

  factory SecretInfo.fromJson(Json j) {
    final test = _map(j['test']);
    return SecretInfo(
      source: _sn(j['source']),
      last4: _s(j['last4']),
      updatedAt: _t(j['updated_at']),
      updatedBy: _sn(j['updated_by']),
      testOk: _bn(test['ok']),
      testAt: _t(test['at']),
      testError: _sn(test['error_kind']),
    );
  }

  /// `console` (saved here), `server` (set outside the console) or null.
  final String? source;
  final String last4;
  final DateTime? updatedAt;
  final String? updatedBy;
  final bool? testOk;
  final DateTime? testAt;

  /// `rejected`, `unreachable` or null.
  final String? testError;
}

/// A public app key. [value] null means the one built into the app.
@immutable
class AppKeyInfo {
  const AppKeyInfo({
    required this.value,
    required this.version,
    required this.updatedAt,
    required this.updatedBy,
  });

  factory AppKeyInfo.fromJson(Json j) => AppKeyInfo(
    value: _sn(j['value']),
    version: _i(j['version']),
    updatedAt: _t(j['updated_at']),
    updatedBy: _sn(j['updated_by']),
  );

  final String? value;
  final int version;
  final DateTime? updatedAt;
  final String? updatedBy;
}

/// The last webhook event RevenueCat delivered.
@immutable
class WebhookEvent {
  const WebhookEvent({
    required this.at,
    required this.type,
    required this.outcome,
  });

  factory WebhookEvent.fromJson(Json j) => WebhookEvent(
    at: _t(j['at']),
    type: _s(j['type']),
    outcome: _s(j['outcome']),
  );

  final DateTime? at;
  final String type;
  final String outcome;
}

/// `payments.get` and the answer of most payments actions.
@immutable
class PaymentsState {
  const PaymentsState({
    required this.secretKey,
    required this.webhook,
    required this.webhookUrl,
    required this.lastEvent,
    required this.google,
    required this.apple,
  });

  factory PaymentsState.fromJson(Json j) {
    final hook = _map(j['webhook']);
    final keys = _map(j['app_keys']);
    return PaymentsState(
      secretKey: SecretInfo.fromJson(_map(j['secret_key'])),
      webhook: SecretInfo.fromJson(hook),
      webhookUrl: _s(hook['url']),
      lastEvent: hook['last_event'] is Map
          ? WebhookEvent.fromJson(_map(hook['last_event']))
          : null,
      google: AppKeyInfo.fromJson(_map(keys['google'])),
      apple: AppKeyInfo.fromJson(_map(keys['apple'])),
    );
  }

  final SecretInfo secretKey;
  final SecretInfo webhook;
  final String webhookUrl;
  final WebhookEvent? lastEvent;
  final AppKeyInfo google;
  final AppKeyInfo apple;
}
