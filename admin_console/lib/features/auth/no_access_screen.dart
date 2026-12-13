import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

/// Signed in, but the account is not on the list of admins.
class NoAccessScreen extends ConsumerWidget {
  const NoAccessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.vt;
    final session = ref.watch(sessionProvider);
    final body = VtText.body.copyWith(color: c.muted);
    return GateScaffold(
      title: 'No access',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AcStateBlock(
            icon: Icons.lock_outline,
            large: true,
            padded: false,
            title: "You don't have access to the console",
          ),
          const SizedBox(height: VtSpace.x2),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: "You're signed in as "),
                TextSpan(
                  text: session.email ?? '',
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
                const TextSpan(
                  text:
                      ". That account can use the VitalTable app, but it "
                      "isn't on the list of admins.",
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: body,
          ),
          const SizedBox(height: VtSpace.x2),
          Text(
            'If you should have access, ask the owner to invite this email '
            'address.',
            textAlign: TextAlign.center,
            style: body,
          ),
          const SizedBox(height: VtSpace.x6),
          AcButton(
            label: 'Sign in with a different account',
            expand: true,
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
    );
  }
}
