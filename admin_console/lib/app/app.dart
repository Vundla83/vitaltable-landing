import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../components/components.dart';
import '../data/providers.dart';
import '../data/session.dart';
import 'idle.dart';
import 'router.dart';

/// The shared theme, with tooltips tuned for mouse use.
ThemeData buildConsoleTheme(Brightness brightness) {
  final base = buildVtTheme(brightness);
  final c = brightness == Brightness.dark ? VtColors.dark : VtColors.light;
  return base.copyWith(
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: c.ink,
        borderRadius: BorderRadius.circular(VtRadius.s),
      ),
      textStyle: VtText.caption.copyWith(color: c.canvas),
    ),
  );
}

class ConsoleApp extends ConsumerWidget {
  const ConsoleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'VitalTable admin',
      debugShowCheckedModeBanner: false,
      theme: buildConsoleTheme(Brightness.light),
      darkTheme: buildConsoleTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) =>
          IdleWatcher(child: _Starting(child: child ?? const SizedBox())),
    );
  }
}

/// Covers the page while the signed-in person's admin record is being
/// fetched, and offers a retry when that fails. The address is left alone
/// so a reload lands on the same page.
class _Starting extends ConsumerWidget {
  const _Starting({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final c = context.vt;
    final waiting =
        session.signedIn &&
        (session.meStatus == MeStatus.loading ||
            session.meStatus == MeStatus.none);
    final failed = session.signedIn && session.meStatus == MeStatus.failed;
    if (!waiting && !failed) return child;

    return Scaffold(
      backgroundColor: c.canvas,
      body: Center(
        child: failed
            ? AcStateBlock(
                icon: Icons.refresh,
                error: true,
                large: true,
                title: "We couldn't reach VitalTable",
                text:
                    'Check your internet connection and try again. You are '
                    'still signed in.',
                action: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    AcButton(
                      label: 'Try again',
                      icon: Icons.refresh,
                      onPressed: session.reloadMe,
                    ),
                    AcButton(
                      label: 'Sign out',
                      kind: AcButtonKind.secondary,
                      onPressed: () async {
                        try {
                          await session.signOut();
                        } on AuthFailure {
                          // Signed out on this device all the same.
                        }
                      },
                    ),
                  ],
                ),
              )
            : Semantics(
                label: 'Loading',
                liveRegion: true,
                child: CircularProgressIndicator(color: c.brand),
              ),
      ),
    );
  }
}
