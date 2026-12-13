import 'models.dart';
import 'session.dart';

/// What to tell the person after a request failed. [what] is the plain
/// sentence for the action, for example "We couldn't delete the account."
///
/// The rule this encodes: never say "Nothing was changed" unless the
/// request is known not to have run. A request that was sent and then
/// lost, or that took too long, may well have gone through.
///
/// - never sent (the browser was offline): "[what] Nothing was changed.
///   You're offline. Reconnect and try again."
/// - sent, no answer (connection dropped, or it timed out): for a write,
///   "[what] … we can't tell whether it went through. Reload to check
///   before you try again."; for a read ([write] false), a plain
///   connection message.
/// - code `server`: the server's own message, as it is. The server uses it
///   to say exactly what was and was not done.
/// - too many tries: says so.
/// - anything else: "[what] Something went wrong. Try again."
String failureText(Object error, String what, {bool write = true}) {
  const unknown =
      "we can't tell whether it went through. Reload to check before you "
      'try again.';
  if (error is ApiFailure) {
    if (error.notSent) {
      return "$what Nothing was changed. You're offline. Reconnect and try "
          'again.';
    }
    if (error.code == 'timeout') {
      return write
          ? '$what VitalTable is taking too long to answer, so $unknown'
          : '$what VitalTable is taking too long to answer. Try again.';
    }
    if (error.isOffline) {
      return write
          ? "$what We lost the connection to VitalTable, so $unknown"
          : "$what We couldn't reach VitalTable. Check your connection and "
                'try again.';
    }
    if (error.code == 'server' && error.message.trim().isNotEmpty) {
      return error.message.trim();
    }
    if (error.code == 'rate_limited') {
      return '$what Too many tries. Wait a few minutes and try again.';
    }
  }
  if (error is AuthFailure) {
    if (error.kind == AuthFailureKind.offline) {
      return write
          ? "$what We lost the connection to VitalTable, so $unknown"
          : "$what We couldn't reach VitalTable. Check your connection and "
                'try again.';
    }
    if (error.kind == AuthFailureKind.rateLimited) {
      return '$what Too many tries. Wait a few minutes and try again.';
    }
  }
  return '$what Something went wrong. Try again.';
}

/// True when a failed write may have been carried out, wholly or in part,
/// so the honest next step is to reload and look, not to send it again:
/// a timeout, a connection lost after sending, or a server failure marked
/// `details.partial`.
bool failureNeedsReload(Object error) {
  if (error is ApiFailure) {
    if (error.notSent) return false;
    return error.code == 'timeout' || error.isOffline || error.partial;
  }
  return error is AuthFailure && error.kind == AuthFailureKind.offline;
}
