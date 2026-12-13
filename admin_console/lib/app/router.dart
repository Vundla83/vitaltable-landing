import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../components/components.dart';
import '../data/providers.dart';
import '../data/session.dart';
import '../features/account/account_page.dart';
import '../features/activity/activity_page.dart';
import '../features/admins/admins_page.dart';
import '../features/analytics/analytics_page.dart';
import '../features/auth/code_screen.dart';
import '../features/auth/forgot_screens.dart';
import '../features/auth/link_expired_screen.dart';
import '../features/auth/no_access_screen.dart';
import '../features/auth/recovery_screen.dart';
import '../features/auth/set_password_screen.dart';
import '../features/auth/setup_screens.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/health/health_page.dart';
import '../features/not_found/not_found_page.dart';
import '../features/overview/overview_page.dart';
import '../features/payments/payments_page.dart';
import '../features/provider/provider_page.dart';
import '../features/settings/settings_page.dart';
import '../features/users/user_detail_page.dart';
import '../features/users/users_page.dart';
import 'shell.dart';

/// Every route the console has.
abstract final class Routes {
  static const signIn = '/sign-in';
  static const code = '/code';
  static const recovery = '/recovery';
  static const forgot = '/forgot';
  static const forgotSent = '/forgot/sent';
  static const setPassword = '/set-password';
  static const welcome = '/welcome';
  static const linkExpired = '/link-expired';
  static const setup = '/setup';
  static const setupCodes = '/setup/codes';
  static const noAccess = '/no-access';

  static const overview = '/overview';
  static const analytics = '/analytics';
  static const health = '/health';
  static const users = '/users';
  static const provider = '/provider';
  static const payments = '/payments';
  static const settings = '/settings';
  static const admins = '/admins';
  static const activity = '/activity';
  static const account = '/account';

  /// Where a signed-in admin lands by default.
  static const home = overview;

  /// The signed-out and sign-in-in-progress screens. Anything else is a
  /// console page (or "page not found" inside the console).
  static const gates = {
    signIn,
    code,
    recovery,
    forgot,
    forgotSent,
    setPassword,
    welcome,
    linkExpired,
    setup,
    setupCodes,
    noAccess,
  };

  static bool isGate(String path) => gates.contains(path) || path == '/';
}

/// What the redirect needs to know. A plain value so the whole matrix can
/// be tested without widgets.
@immutable
class Gate {
  const Gate({
    this.signedIn = false,
    this.meStatus = MeStatus.none,
    this.invited = false,
    this.twoStepOff = false,
    this.hasFactor = false,
    this.aal2 = false,
    this.link = LinkKind.none,
    this.codesPending = false,
  });

  factory Gate.of(SessionController s) => Gate(
    signedIn: s.signedIn,
    meStatus: s.meStatus,
    invited: !(s.me?.isActive ?? true),
    twoStepOff: !(s.me?.twoStepOn ?? true),
    hasFactor: s.hasFactor,
    aal2: s.aal2,
    link: s.link,
    codesPending: s.pendingCodes != null,
  );

  final bool signedIn;
  final MeStatus meStatus;

  /// The admin record is still `invited`: set-up has not been completed.
  final bool invited;

  /// The server says two-step is not on for this admin (never finished,
  /// reset by the owner, or a recovery code was used). It refuses every
  /// console action until set-up is done, whatever this session passed
  /// earlier.
  final bool twoStepOff;
  final bool hasFactor;
  final bool aal2;
  final LinkKind link;
  final bool codesPending;
}

/// Where [path] must be redirected to for a person in state [g], or null
/// to stay. [home] is where a fully signed-in admin goes from a signed-out
/// screen: the page they asked for, else Overview.
///
/// In order:
/// 1. arrived by a dead email link: "This link no longer works";
/// 2. no session: sign-in (the forgot-password screens stay reachable);
/// 3. admin record still loading or failed to load: stay (the app shows a
///    full-screen wait or retry over whatever is underneath);
/// 4. signed in but not an admin: no access;
/// 5. arrived by a reset or invite link: set a password first;
/// 6. recovery codes waiting to be saved, or an authenticator confirmed
///    but set-up not finished on the server: codes (which finishes it);
/// 7. no authenticator, or the server says two-step is off: set-up;
/// 8. authenticator but this session has not passed two-step: code (or
///    the recovery code screen);
/// 9. fully signed in: any console page; signed-out screens go [home].
String? redirectFor(Gate g, String path, {String home = Routes.home}) {
  String? to(String target) => path == target ? null : target;

  if (g.link == LinkKind.expired) return to(Routes.linkExpired);

  if (!g.signedIn) {
    const open = {
      Routes.signIn,
      Routes.forgot,
      Routes.forgotSent,
      Routes.linkExpired,
    };
    if (open.contains(path)) return null;
    if (path == Routes.setPassword || path == Routes.welcome) {
      return Routes.linkExpired;
    }
    return Routes.signIn;
  }

  switch (g.meStatus) {
    case MeStatus.none || MeStatus.loading || MeStatus.failed:
      return null;
    case MeStatus.notAdmin:
      return to(Routes.noAccess);
    case MeStatus.ready:
      break;
  }

  if (g.link == LinkKind.recovery) return to(Routes.setPassword);
  if (g.link == LinkKind.invite) return to(Routes.welcome);
  if (g.codesPending ||
      (g.aal2 && g.hasFactor && (g.invited || g.twoStepOff))) {
    return to(Routes.setupCodes);
  }
  if (!g.hasFactor || (g.aal2 && g.twoStepOff)) return to(Routes.setup);
  if (!g.aal2) {
    return path == Routes.code || path == Routes.recovery ? null : Routes.code;
  }
  return Routes.isGate(path) ? home : null;
}

Page<void> _page(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, child: child);

/// The console's router. Its redirect re-runs whenever the session changes.
final routerProvider = Provider<GoRouter>((ref) {
  // The notifier itself: the router listens to it, so this provider must
  // not rebuild (and lose its place) on every change.
  final session = ref.watch(sessionProvider.notifier);

  late final GoRouter router;

  GoRoute gate(String path, Widget Function(GoRouterState) build) => GoRoute(
    path: path,
    pageBuilder: (_, state) => _page(state, build(state)),
  );
  // Console pages are wrapped in the shell one by one rather than nested
  // in a ShellRoute. A ShellRoute puts the page in its own focus scope,
  // and the Tab key cannot cross from the page to the navigation.
  //
  // onExit runs for every way of leaving a page, the browser's Back and
  // Forward buttons included, so the unsaved-changes guard lives here and
  // not on the navigation buttons.
  GoRoute page(String path, Widget Function(GoRouterState) build) => GoRoute(
    path: path,
    onExit: (context, state) async {
      final guard = ref.read(leaveGuardProvider);
      // Nothing to lose, or already signed out (the sign-out button has
      // asked, and an idle or server sign-out cannot be refused).
      if (guard == null || !session.signedIn) return true;
      final leave = await guard(context, LeaveReason.navigate);
      if (!leave) {
        // The browser has already changed the address for Back/Forward;
        // put this page's address back.
        final here = state.uri.toString();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          router.routeInformationProvider.go(here);
        });
      }
      return leave;
    },
    pageBuilder: (_, state) => _page(
      state,
      ConsoleShell(location: state.uri.path, child: build(state)),
    ),
  );

  router = GoRouter(
    navigatorKey: acRootNavigatorKey,
    initialLocation: Routes.home,
    refreshListenable: session,
    redirect: (context, state) {
      final path = state.uri.path;
      final g = Gate.of(session);
      // Remember where a signed-out person was trying to go (but not the
      // page they have just chosen to sign out from).
      if (!g.signedIn && !session.signedOutHere && !Routes.isGate(path)) {
        session.returnTo = state.uri.toString();
      }
      // Signing out from a password screen goes to sign-in, not to "this
      // link no longer works".
      if (!g.signedIn &&
          session.signedOutHere &&
          (path == Routes.setPassword || path == Routes.welcome)) {
        return Routes.signIn;
      }
      final target = redirectFor(
        g,
        path,
        home: session.returnTo ?? Routes.home,
      );
      // Once they are in, the remembered page has done its job.
      if (g.signedIn && g.aal2 && target == null && !Routes.isGate(path)) {
        session.returnTo = null;
      }
      return target;
    },
    routes: [
      gate(Routes.signIn, (_) => const SignInScreen()),
      gate(Routes.code, (_) => const CodeScreen()),
      gate(Routes.recovery, (_) => const RecoveryScreen()),
      gate(Routes.forgot, (_) => const ForgotScreen()),
      gate(Routes.forgotSent, (_) => const ForgotSentScreen()),
      gate(Routes.setPassword, (_) => const SetPasswordScreen(invite: false)),
      gate(Routes.welcome, (_) => const SetPasswordScreen(invite: true)),
      gate(Routes.linkExpired, (_) => const LinkExpiredScreen()),
      gate(Routes.setup, (_) => const SetupScreen()),
      gate(Routes.setupCodes, (_) => const SetupCodesScreen()),
      gate(Routes.noAccess, (_) => const NoAccessScreen()),
      page(Routes.overview, (_) => const OverviewPage()),
      page(Routes.analytics, (_) => const AnalyticsPage()),
      page(Routes.health, (_) => const HealthPage()),
      page(Routes.users, (_) => const UsersPage()),
      page(
        '${Routes.users}/:id',
        (s) => UserDetailPage(userId: s.pathParameters['id']!),
      ),
      page(Routes.provider, (_) => const ProviderPage()),
      page(Routes.payments, (_) => const PaymentsPage()),
      page(
        Routes.settings,
        (s) => SettingsPage(section: s.uri.queryParameters['section']),
      ),
      page(Routes.admins, (_) => const AdminsPage()),
      page(Routes.activity, (_) => const ActivityPage()),
      page(Routes.account, (_) => const AccountPage()),
      // Anything else, inside the console.
      page('/:rest(.*)', (_) => const NotFoundPage()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
