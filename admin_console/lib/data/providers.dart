import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/config.dart';
import '../platform/browser.dart' as browser;
import 'admin_api.dart';
import 'models.dart';
import 'session.dart';

/// Sign-in and the authenticator. Overridden at start-up (main.dart) with
/// the Supabase or the fake implementation, and in tests with a fake.
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => throw UnimplementedError('authGatewayProvider is not overridden'),
);

/// The server. Overridden at start-up, and in tests with `FakeAdminApi`:
///
/// ```dart
/// ProviderScope(overrides: [adminApiProvider.overrideWithValue(fakeApi)])
/// ```
final adminApiProvider = Provider<AdminApi>(
  (ref) => throw UnimplementedError('adminApiProvider is not overridden'),
);

/// Who is signed in and how far through sign-in they are.
final sessionProvider = ChangeNotifierProvider<SessionController>(
  (ref) => SessionController(
    ref.watch(authGatewayProvider),
    ref.watch(adminApiProvider),
    startedStale: ref.watch(startedStaleProvider),
  ),
);

/// True when the browser held a session at start-up that had been left
/// longer than the idle limit. It was dropped before anything used it
/// (main.dart); this only tells the sign-in screen to say so.
final startedStaleProvider = Provider<bool>((ref) => false);

/// The signed-in admin's own record.
final meProvider = Provider<AsyncValue<Me>>((ref) {
  final session = ref.watch(sessionProvider);
  final me = session.me;
  if (me != null) return AsyncValue.data(me);
  if (session.meStatus == MeStatus.failed) {
    return AsyncValue.error(
      const ApiFailure('server', "We couldn't load your account."),
      StackTrace.empty,
    );
  }
  return const AsyncValue.loading();
});

/// True for the Owner and Admins. A Viewer must see no enabled control
/// that changes anything.
final canWriteProvider = Provider<bool>(
  (ref) => ref.watch(meProvider).valueOrNull?.canWrite ?? false,
);

/// True for the Owner only (admin management, ownership transfer).
final isOwnerProvider = Provider<bool>(
  (ref) => ref.watch(meProvider).valueOrNull?.isOwner ?? false,
);

/// How long without pointer or keyboard activity before sign-out.
/// Overridable in tests.
final idleTimeoutProvider = Provider<Duration>(
  (ref) => ConsoleConfig.idleTimeout,
);

/// Dots on the side navigation. Keys are in-app routes (`/health`,
/// `/provider`, `/admins`, `/settings`); values are `'warn'` (needs
/// attention) or `'bad'` (has a problem). Pages set it from what they load:
///
/// ```dart
/// ref.read(navAttentionProvider.notifier).state = {'/health': 'bad'};
/// ```
final navAttentionProvider = StateProvider<Map<String, String>>(
  (ref) => const {},
);

/// Why the console is about to take the person away from a page.
enum LeaveReason { navigate, signOut }

/// Asked before leaving the current page. Return false to stay.
typedef LeaveGuard =
    Future<bool> Function(BuildContext context, LeaveReason reason);

/// A page with unsaved changes (App settings) registers a guard here; the
/// shell asks it before navigating away or signing out. Clear it (null)
/// when there is nothing to lose and when the page goes away.
final leaveGuardProvider = StateProvider<LeaveGuard?>((ref) => null);

/// The email typed on the last signed-out screen, carried to the next one
/// (sign-in to "Reset your password" to "Check your inbox").
final gateEmailProvider = StateProvider<String>((ref) => '');

/// Light or dark. Starts from the saved choice, else follows the system.
final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>(
  (ref) => ThemeModeController(),
);

class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController() : super(_read());

  static const _key = 'vt-admin-theme';

  static ThemeMode _read() => switch (browser.storageRead(_key)) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => ThemeMode.system,
  };

  /// Switches to the opposite of what is showing now, and remembers it.
  void toggle(Brightness showing) {
    state = showing == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
    browser.storageWrite(_key, state.name);
  }
}
