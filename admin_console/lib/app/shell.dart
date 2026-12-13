import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../components/components.dart';
import '../data/providers.dart';
import '../data/session.dart';
import 'nav.dart';

/// False until the console has shown its first page in this visit.
final _shellShownProvider = StateProvider<bool>((ref) => false);

/// Wires the signed-in admin, the theme, the attention dots and the
/// unsaved-changes guard into [AcNavShell].
class ConsoleShell extends ConsumerWidget {
  const ConsoleShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final me = session.me;
    // The redirect is about to move anyone who is not fully signed in;
    // until it has, no console page may build (and call the server).
    if (me == null || !me.isActive || !session.aal2) {
      return Scaffold(backgroundColor: context.vt.canvas);
    }

    Future<bool> mayLeave(LeaveReason reason) async {
      final guard = ref.read(leaveGuardProvider);
      if (guard == null) return true;
      return guard(context, reason);
    }

    // On arrival the first Tab stop is "Skip to content"; after moving
    // between pages, focus starts on the new page.
    final arrived = !ref.read(_shellShownProvider);
    if (arrived) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          ref.read(_shellShownProvider.notifier).state = true;
        }
      });
    }

    return AcNavShell(
      location: location,
      focusPageOnOpen: !arrived,
      groups: consoleNav,
      attention: ref.watch(navAttentionProvider),
      userName: me.displayName,
      roleLabel: me.role.label,
      darkShowing: Theme.of(context).brightness == Brightness.dark,
      // The router asks the unsaved-changes guard on the way out of a
      // page (see `page` in router.dart), so it is not asked here too.
      onNavigate: (route) {
        if (route != location) context.go(route);
      },
      onToggleTheme: () => ref
          .read(themeModeProvider.notifier)
          .toggle(Theme.of(context).brightness),
      onSignOut: () async {
        if (!await mayLeave(LeaveReason.signOut)) return;
        try {
          await ref.read(sessionProvider).signOut();
        } on AuthFailure {
          // Signed out on this device all the same.
        }
      },
      child: child,
    );
  }
}
