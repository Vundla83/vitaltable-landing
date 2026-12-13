import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/config.dart';
import 'app/idle.dart';
import 'data/admin_api.dart';
import 'data/fake/demo_backend.dart';
import 'data/fake/fake_admin_api.dart';
import 'data/fake/fake_auth_gateway.dart';
import 'data/providers.dart';
import 'data/session.dart';
import 'data/supabase.dart';
import 'platform/browser.dart' as browser;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Plain paths (/users), not #/users, so email links can land on a page.
  usePathUrlStrategy();
  // Build the accessibility tree from the start: this is a keyboard and
  // screen-reader tool as much as a mouse one.
  SemanticsBinding.instance.ensureSemantics();

  final AuthGateway auth;
  final AdminApi api;
  var startedStale = false;
  if (ConsoleConfig.fakeApi) {
    final fake = FakeAuthGateway.demo(browser.pageUri().path);
    auth = fake;
    api = FakeAdminApi(DemoBackend(fake).handlers);
  } else {
    // The idle limit must hold across a closed tab: if the console has
    // gone unused for longer than the limit, a session the browser kept is
    // deleted before anything reads it.
    final supabase = await initSupabaseAuth(
      dropStoredSession: storedSessionIsStale(
        BrowserActivityStore(),
        clock.now(),
        ConsoleConfig.idleTimeout,
      ),
    );
    auth = supabase.auth;
    startedStale = supabase.dropped;
    api = HttpAdminApi(Supabase.instance.client);
  }

  runApp(
    ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(auth),
        adminApiProvider.overrideWithValue(api),
        startedStaleProvider.overrideWithValue(startedStale),
      ],
      child: const ConsoleApp(),
    ),
  );
}
