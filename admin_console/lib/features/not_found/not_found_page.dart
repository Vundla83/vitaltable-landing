import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../components/components.dart';

/// Any address the console does not have, shown inside the console.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AcPage(
      title: 'Page not found',
      hideTitle: true,
      child: AcPageState.empty(
        icon: Icons.search,
        title: "We can't find that page",
        text:
            'The address may be mistyped, or the page may have been moved. '
            'Nothing is wrong with your account.',
        action: AcButton(
          label: 'Go to Overview',
          onPressed: () => context.go(Routes.overview),
        ),
      ),
    );
  }
}
