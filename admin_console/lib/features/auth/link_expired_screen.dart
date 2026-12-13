import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/providers.dart';
import 'gate_scaffold.dart';

/// Shown when an email link is old, already used or broken.
class LinkExpiredScreen extends ConsumerWidget {
  const LinkExpiredScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.vt;
    void leave(String route) {
      ref.read(sessionProvider).clearLink();
      context.go(route);
    }

    return GateScaffold(
      title: 'This link no longer works',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AcStateBlock(
            icon: Icons.schedule,
            error: true,
            large: true,
            padded: false,
            title: 'This link no longer works',
            text:
                'Links to set a password can be used once. Reset links stop '
                'working after 1 hour, and invites after 24 hours.',
          ),
          const SizedBox(height: VtSpace.x6),
          AcButton(
            label: 'Send me a new reset link',
            expand: true,
            onPressed: () => leave(Routes.forgot),
          ),
          const SizedBox(height: VtSpace.x4),
          Text(
            'Were you invited and never set a password? Ask the owner to '
            'send a new invite from the Admins page.',
            textAlign: TextAlign.center,
            style: VtText.body.copyWith(color: c.muted),
          ),
          const SizedBox(height: VtSpace.x2),
          AcButton(
            label: 'Back to sign in',
            kind: AcButtonKind.text,
            expand: true,
            onPressed: () => leave(Routes.signIn),
          ),
        ],
      ),
    );
  }
}
