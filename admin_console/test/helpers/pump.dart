import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_admin/app/app.dart';
import 'package:vt_admin/app/router.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/admin_api.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/fake/fake_auth_gateway.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/data/session.dart';

/// A running console under test.
class Console {
  Console(this.container, this.auth, this.api);

  final ProviderContainer container;
  final FakeAuthGateway auth;
  final FakeAdminApi api;

  GoRouter get router => container.read(routerProvider);
  SessionController get session => container.read(sessionProvider);

  /// The path showing now.
  String get path => router.routerDelegate.currentConfiguration.uri.path;
}

/// A fully signed-in admin: `maya@…` is the Owner, `dana.…` an Admin,
/// `priya.…` a Viewer (see `DemoBackend`).
FakeAuthGateway signedInAs(String email) =>
    FakeAuthGateway(signedIn: true, email: email, aal2: true);

/// Pumps the whole console (router, shell, idle watcher) on fakes.
///
/// With no [api] the in-memory `DemoBackend` answers every action; pass
/// [handlers] to replace some of its answers. [at] is the first address.
Future<Console> pumpConsole(
  WidgetTester tester, {
  FakeAuthGateway? auth,
  FakeAdminApi? api,
  Map<String, FakeHandler> handlers = const {},
  String? at,
  Size size = const Size(1366, 900),
  Duration? idle,
  List<Override> overrides = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);

  final gateway = auth ?? FakeAuthGateway();
  final fakeApi = api ?? FakeAdminApi(DemoBackend(gateway).handlers);
  fakeApi.handlers.addAll(handlers);
  final container = ProviderContainer(
    overrides: [
      authGatewayProvider.overrideWithValue(gateway),
      adminApiProvider.overrideWithValue(fakeApi),
      if (idle != null) idleTimeoutProvider.overrideWithValue(idle),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  final console = Console(container, gateway, fakeApi);
  if (at != null) console.router.go(at);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ConsoleApp()),
  );
  await settle(tester);
  return console;
}

/// Pumps one widget in the console theme with the given providers, for
/// component tests.
Future<void> pumpAc(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1366, 900),
  AdminApi? api,
  AuthGateway? auth,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final gateway = auth ?? signedInAs('maya@example.com');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(gateway),
        adminApiProvider.overrideWithValue(
          api ??
              FakeAdminApi(
                gateway is FakeAuthGateway
                    ? DemoBackend(gateway).handlers
                    : const {},
              ),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: acRootNavigatorKey,
        theme: buildConsoleTheme(Brightness.light),
        home: Scaffold(body: child),
      ),
    ),
  );
  await settle(tester);
}

/// The editable part of the [AcTextField] or [AcCodeField] labelled
/// [label].
Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) =>
        (w is AcTextField && w.label == label) ||
        (w is AcCodeField && w.label == label),
  ),
  matching: find.byType(EditableText),
);

/// The [AcButton] labelled [label].
Finder button(String label) =>
    find.byWidgetPredicate((w) => w is AcButton && w.label == label);

/// Whether the [AcButton] labelled [label] can be pressed.
bool enabled(WidgetTester tester, String label) =>
    tester.widget<AcButton>(button(label)).onPressed != null;

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await settle(tester);
  await tester.tap(finder);
  await settle(tester);
}

/// Lets async work and short animations finish. Used instead of
/// `pumpAndSettle`, which never returns while a loading shimmer or spinner
/// is on screen.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
  await settle(tester);
}
