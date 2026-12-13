import 'package:flutter/material.dart';

import '../tokens.dart';
import 'vt_button.dart';

/// Shows a bottom sheet with the grab handle, rounded top and sheet padding
/// already applied; [builder] supplies only the content. Scrolls when the
/// content is taller than 92% of the screen and lifts above the keyboard.
/// With [scrolls] false the content scrolls itself, to keep buttons in view.
Future<T?> showVtSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scrolls = true,
}) {
  final c = context.vt;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.surface,
    barrierColor: c.scrim,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(VtRadius.l)),
    ),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: AnimationStyle(
      duration: VtMotion.of(context, VtMotion.screen),
      reverseDuration: VtMotion.of(context, VtMotion.state),
      curve: VtMotion.curve,
    ),
    builder: (sheetContext) {
      final media = MediaQuery.of(sheetContext);
      final line = sheetContext.vt.lineStrong;
      final padding = EdgeInsets.fromLTRB(
        VtSpace.gutter,
        VtSpace.x2,
        VtSpace.gutter,
        VtSpace.x4 + media.padding.bottom,
      );
      final body = builder(sheetContext);
      final content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(
                top: VtSpace.x1,
                bottom: VtSpace.x3,
              ),
              decoration: BoxDecoration(
                color: line.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          scrolls ? body : Flexible(child: body),
        ],
      );
      return Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
          child: scrolls
              ? SingleChildScrollView(padding: padding, child: content)
              : Padding(padding: padding, child: content),
        ),
      );
    },
  );
}

/// Shows a confirm dialog with stacked full-width buttons. Completes with
/// true when confirmed, false when cancelled or dismissed.
Future<bool> showVtDialog(
  BuildContext context, {
  required String title,
  String? body,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: context.vt.scrim,
    transitionDuration: VtMotion.of(context, VtMotion.state),
    transitionBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(parent: animation, curve: VtMotion.curve);
      final fade = FadeTransition(opacity: curved, child: child);
      if (reduced) return fade;
      return ScaleTransition(
        scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
        child: fade,
      );
    },
    pageBuilder: (dialogContext, _, _) {
      final c = dialogContext.vt;
      return SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: title,
                child: Material(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(VtRadius.l),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      VtSpace.x5,
                      VtSpace.x6,
                      VtSpace.x5,
                      VtSpace.x4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: VtText.titleM.copyWith(color: c.ink),
                          ),
                        ),
                        if (body != null && body.isNotEmpty) ...[
                          const SizedBox(height: VtSpace.x2),
                          Text(
                            body,
                            style: VtText.body.copyWith(color: c.muted),
                          ),
                        ],
                        const SizedBox(height: VtSpace.x5),
                        VtButton(
                          label: confirmLabel,
                          kind: destructive
                              ? VtButtonKind.destructive
                              : VtButtonKind.primary,
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                        ),
                        const SizedBox(height: VtSpace.x2),
                        VtButton(
                          label: cancelLabel,
                          kind: VtButtonKind.secondary,
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}

/// Shows a floating snackbar, replacing any that is already showing. It
/// goes away after [duration] even when it has an action. The returned
/// controller's `closed` future tells how it went away.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showVtSnackbar(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final c = context.vt;
  final hasAction = actionLabel != null && onAction != null;
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        elevation: 6,
        duration: duration,
        persist: false,
        margin: const EdgeInsets.fromLTRB(
          VtSpace.x4,
          0,
          VtSpace.x4,
          VtSpace.x4,
        ),
        padding: EdgeInsetsDirectional.only(
          start: VtSpace.x4,
          end: hasAction ? 6 : VtSpace.x4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: VtSpace.x2),
              child: Text(
                message,
                style: VtText.body.copyWith(
                  color: c.canvas,
                  fontWeight: FontWeight.w500,
                  fontVariations: const [FontVariation('wght', 500)],
                ),
              ),
            ),
          ),
        ),
        action: hasAction
            ? SnackBarAction(
                label: actionLabel,
                // The bar is light in dark mode, where the accent is too pale.
                textColor: Theme.of(context).brightness == Brightness.dark
                    ? c.canvas
                    : c.accent,
                onPressed: onAction,
              )
            : null,
    ),
  );
}
