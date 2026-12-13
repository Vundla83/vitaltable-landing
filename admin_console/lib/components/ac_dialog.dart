import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vt_design/vt_design.dart';

import '../data/failure_copy.dart';
import 'ac_controls.dart';

/// Thrown from a dialog's `onOk` to show [message] inside the dialog and
/// keep it open with everything the person typed. With [retry] the
/// confirm button becomes "Try again".
class AcDialogError implements Exception {
  const AcDialogError(this.message, {this.retry = false});

  final String message;
  final bool retry;
}

/// What a dialog's body can do to the dialog around it.
class AcDialogHandle extends ChangeNotifier {
  AcDialogHandle._(this._okEnabled);

  String? _error;
  bool _retry = false;
  bool _busy = false;
  bool _okEnabled;
  VoidCallback? _submit;

  String? get error => _error;
  bool get busy => _busy;
  bool get okEnabled => _okEnabled;

  /// Enables or disables the confirm button (a "I've saved these codes"
  /// tick, a typed confirmation).
  set okEnabled(bool value) {
    if (_okEnabled == value) return;
    _okEnabled = value;
    notifyListeners();
  }

  /// Shows a validation message under the body, or clears it with null.
  void setError(String? message) {
    _error = message;
    _retry = false;
    notifyListeners();
  }

  /// Presses the confirm button (wire to a field's `onSubmitted`).
  void submit() => _submit?.call();

  void _set({String? error, bool retry = false, required bool busy}) {
    _error = error;
    _retry = retry;
    _busy = busy;
    notifyListeners();
  }
}

/// Shows the console's dialog: a title, a body you build, an in-place
/// error line, and Cancel / confirm buttons.
///
/// ```dart
/// final ok = await showAcDialog<bool>(
///   context,
///   title: 'Leave the console?',
///   okLabel: 'Leave the console',
///   cancelLabel: 'Stay',
///   danger: true,
///   failureMessage: "We couldn't remove your access.",
///   builder: (context, dialog) => const Text('Your access ends straight away…'),
///   onOk: (dialog) async {
///     await api.call('me.leave');
///     return true;                      // closes the dialog with `true`
///   },
/// );
/// ```
///
/// What [onOk] does decides what happens next:
///
/// - returns a value: the dialog closes and `showAcDialog` completes with it;
/// - returns null: the dialog stays open (call `dialog.setError('…')` first
///   to say why, for validation);
/// - throws [AcDialogError]: its message is shown in the dialog;
/// - throws anything else (an `ApiFailure`, say): the dialog shows
///   `failureText(error, failureMessage)` and keeps what the person typed.
///   That text never claims "nothing was changed" unless the request is
///   known not to have been sent, and for code `server` it is the server's
///   own message. The confirm button then becomes "Try again", or, when
///   the request may have gone through or was only partly done (a timeout,
///   a lost connection, `details.partial`), "Reload", which closes the
///   dialog and calls [onReload] so the page can show the true state. With
///   no [onReload] that button reads "Close".
///
/// While [onOk] runs the confirm button shows a spinner and the dialog
/// cannot be dismissed. Cancel, Escape or a click outside completes with
/// null. Set [showCancel] false and [okEnabled] false for a dialog that
/// must be acknowledged (new recovery codes).
Future<T?> showAcDialog<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext context, AcDialogHandle dialog) builder,
  required String okLabel,
  required Future<T?> Function(AcDialogHandle dialog) onOk,
  String cancelLabel = 'Cancel',
  bool danger = false,
  bool showCancel = true,
  bool okEnabled = true,
  String failureMessage = "We couldn't save that.",
  VoidCallback? onReload,
}) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: context.vt.scrim,
    transitionDuration: VtMotion.of(context, VtMotion.state),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: VtMotion.curve);
      final fade = FadeTransition(opacity: curved, child: child);
      if (reduced) return fade;
      return ScaleTransition(
        scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
        child: fade,
      );
    },
    pageBuilder: (dialogContext, _, _) => _AcDialog<T>(
      title: title,
      builder: builder,
      okLabel: okLabel,
      cancelLabel: cancelLabel,
      danger: danger,
      showCancel: showCancel,
      okEnabled: okEnabled,
      onOk: onOk,
      failureMessage: failureMessage,
      onReload: onReload,
    ),
  );
}

class _AcDialog<T> extends StatefulWidget {
  const _AcDialog({
    required this.title,
    required this.builder,
    required this.okLabel,
    required this.cancelLabel,
    required this.danger,
    required this.showCancel,
    required this.okEnabled,
    required this.onOk,
    required this.failureMessage,
    required this.onReload,
  });

  final String title;
  final Widget Function(BuildContext, AcDialogHandle) builder;
  final String okLabel;
  final String cancelLabel;
  final bool danger;
  final bool showCancel;
  final bool okEnabled;
  final Future<T?> Function(AcDialogHandle) onOk;
  final String failureMessage;
  final VoidCallback? onReload;

  @override
  State<_AcDialog<T>> createState() => _AcDialogState<T>();
}

class _AcDialogState<T> extends State<_AcDialog<T>> {
  late final AcDialogHandle _handle = AcDialogHandle._(widget.okEnabled)
    .._submit = _ok;
  bool _reload = false;

  @override
  void dispose() {
    _handle.dispose();
    super.dispose();
  }

  Future<void> _ok() async {
    if (_handle.busy || !_handle.okEnabled) return;
    _handle._set(busy: true);
    try {
      final result = await widget.onOk(_handle);
      if (!mounted) return;
      if (result != null) {
        Navigator.of(context).pop(result);
        return;
      }
      _handle._set(error: _handle.error, busy: false);
    } on AcDialogError catch (e) {
      if (mounted) _handle._set(error: e.message, retry: e.retry, busy: false);
    } catch (e) {
      if (mounted) {
        // Sent and maybe carried out, wholly or partly: sending it again
        // blind could do it twice or fail for a new reason. Offer a
        // reload instead.
        _reload = failureNeedsReload(e);
        _handle._set(
          error: failureText(e, widget.failureMessage),
          retry: !_reload,
          busy: false,
        );
      }
    }
  }

  void _closeAndReload() {
    Navigator.of(context).pop();
    widget.onReload?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    return ListenableBuilder(
      listenable: _handle,
      builder: (context, _) {
        final error = _handle.error;
        final ok = _reload
            ? AcButton(
                label: widget.onReload == null ? 'Close' : 'Reload',
                icon: widget.onReload == null ? null : Icons.refresh,
                expand: stacked,
                onPressed: _closeAndReload,
              )
            : AcButton(
                label: _handle._retry ? 'Try again' : widget.okLabel,
                kind: widget.danger
                    ? AcButtonKind.danger
                    : AcButtonKind.primary,
                loading: _handle.busy,
                expand: stacked,
                onPressed: _handle.okEnabled ? _ok : null,
              );
        final cancel = AcButton(
          label: widget.cancelLabel,
          kind: AcButtonKind.secondary,
          expand: stacked,
          onPressed: _handle.busy ? null : () => Navigator.of(context).pop(),
        );
        final showCancel = widget.showCancel && !_reload;
        final canClose = !_handle.busy && (widget.showCancel || _reload);
        return PopScope(
          canPop: canClose,
          // Escape closes the dialog whenever Cancel would.
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () {
                if (canClose) Navigator.of(context).pop();
              },
            },
            child: FocusScope(
              autofocus: true,
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Semantics(
                        scopesRoute: true,
                        namesRoute: true,
                        explicitChildNodes: true,
                        label: widget.title,
                        child: Material(
                          color: c.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(VtRadius.l),
                            side: BorderSide(color: c.line),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: SingleChildScrollView(
                            padding: stacked
                                ? const EdgeInsets.fromLTRB(20, 22, 20, 16)
                                : const EdgeInsets.fromLTRB(28, 28, 28, 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    widget.title,
                                    style: VtText.titleM.copyWith(color: c.ink),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                DefaultTextStyle.merge(
                                  style: VtText.body.copyWith(color: c.muted),
                                  child: widget.builder(context, _handle),
                                ),
                                if (error != null && error.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  AcErrorText(error),
                                ],
                                const SizedBox(height: VtSpace.x6),
                                if (stacked) ...[
                                  ok,
                                  if (showCancel) ...[
                                    const SizedBox(height: VtSpace.x2),
                                    cancel,
                                  ],
                                ] else
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [if (showCancel) cancel, ok],
                                  ),
                              ],
                            ),
                          ),
                        ),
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
  }
}

/// The router's navigator. Its context sits below the theme and the
/// snackbar host, so anything can be shown from it without a widget's own
/// context (for example straight after a redirect).
final acRootNavigatorKey = GlobalKey<NavigatorState>();

/// Shows a snackbar from anywhere: centred along the bottom edge and at
/// most 560 wide, as in the mockup. With an action it stays for 8
/// seconds, otherwise 5. [lift] raises it clear of something pinned to the
/// bottom (the save bar).
void showAcSnack(
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  double lift = 0,
}) {
  final context = acRootNavigatorKey.currentContext;
  if (context == null) return;
  final c = context.vt;
  final hasAction = actionLabel != null && onAction != null;
  final screen = MediaQuery.sizeOf(context).width;
  final side = screen > 560 + 2 * VtSpace.x4 ? (screen - 560) / 2 : VtSpace.x4;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        elevation: 6,
        duration: Duration(seconds: hasAction ? 8 : 5),
        persist: false,
        margin: EdgeInsets.fromLTRB(side, 0, side, VtSpace.x4 + lift),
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
                textColor: c.accent,
                onPressed: onAction,
              )
            : null,
      ),
    );
}
