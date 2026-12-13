import 'dart:async';

import 'package:flutter/foundation.dart';

import 'admin_api.dart';
import 'models.dart';

/// Why an auth step failed, so each screen can use its own wording.
enum AuthFailureKind {
  /// Wrong email or password.
  wrongDetails,

  /// Supabase Auth refused for now: too many tries.
  rateLimited,

  /// The request never arrived.
  offline,

  /// A 6-digit code that is not right, or has expired.
  wrongCode,

  /// The new password was refused as too weak.
  weakPassword,

  /// The new password is the one already in use.
  samePassword,

  /// The session is no longer good (for example a reset link used twice).
  sessionGone,

  other,
}

@immutable
class AuthFailure implements Exception {
  const AuthFailure(this.kind);

  final AuthFailureKind kind;

  @override
  String toString() => 'AuthFailure(${kind.name})';
}

/// How this page load arrived.
enum LinkKind {
  /// An ordinary visit.
  none,

  /// From a password reset email: signed in, must set a new password.
  recovery,

  /// From an invite email: signed in, must add a name and a password.
  invite,

  /// From an email link that is old, used or broken.
  expired,
}

/// A new authenticator, waiting for its first code.
@immutable
class TotpEnrollment {
  const TotpEnrollment({
    required this.factorId,
    required this.uri,
    required this.secret,
  });

  final String factorId;

  /// The `otpauth://` address the QR code holds.
  final String uri;

  /// The same secret as text, for typing into the app by hand.
  final String secret;
}

/// Sign-in, passwords and the authenticator, behind one interface so the
/// console can run on Supabase Auth, on the in-memory fake (`FAKE_API`) or
/// on a test double.
///
/// Every method throws [AuthFailure] and nothing else.
abstract class AuthGateway {
  bool get signedIn;

  /// Changes when a different person signs in. Null when signed out.
  String? get userId;
  String? get email;

  /// The name saved on the login itself (set on the Welcome screen, before
  /// the person may call `me.update`).
  String? get metadataName;

  /// The person has a working authenticator.
  bool get hasVerifiedFactor;

  /// This session has passed two-step sign-in.
  bool get aal2;

  LinkKind get link;

  /// Forget the email link this visit arrived with.
  void clearLink();

  /// Fires after anything above may have changed.
  Stream<void> get changes;

  Future<void> signIn(String email, String password);

  /// [everywhere] also ends this person's sessions on other devices.
  Future<void> signOut({bool everywhere = false});

  /// Ends this person's other sessions and keeps this one.
  Future<void> signOutOthers();

  Future<void> sendPasswordReset(String email);

  /// Sets a new password for the signed-in person, and their [name] when
  /// given.
  Future<void> updatePassword(String password, {String? name});

  /// Checks [password] is the signed-in person's current one without
  /// disturbing this session.
  Future<void> checkPassword(String password);

  /// Starts a new authenticator. Unfinished earlier attempts are removed.
  Future<TotpEnrollment> enrollTotp();

  /// Checks a 6-digit code. With no [factorId] it is checked against the
  /// person's working authenticator; with one, against that (new) factor.
  /// On success the session is at `aal2`.
  Future<void> verifyTotp(String code, {String? factorId});

  /// Removes every authenticator except [keepFactorId].
  Future<void> removeOtherFactors(String keepFactorId);

  /// Re-reads the session from the server (after the server changed the
  /// person's authenticators).
  Future<void> refresh();
}

/// A one-line message shown above the sign-in form.
enum SignInNotice {
  idle,
  passwordChanged,
  signedOutEverywhere,
  leftConsole,
  recoveryUsed,

  /// The server refused the session as too old (its 12-hour limit).
  sessionEnded,
}

enum MeStatus { none, loading, ready, notAdmin, failed }

/// Who is signed in and how far through sign-in they are. The router
/// re-runs its redirect whenever this notifies.
class SessionController extends ChangeNotifier {
  /// With [startedStale], the browser held a session at start-up that had
  /// been left longer than the idle limit; it has been dropped, and the
  /// sign-in screen says why.
  SessionController(this.auth, this._api, {bool startedStale = false}) {
    if (startedStale && !auth.signedIn) notice = SignInNotice.idle;
    _sub = auth.changes.listen((_) => _sync());
    _sync();
  }

  final AuthGateway auth;
  final AdminApi _api;
  StreamSubscription<void>? _sub;
  String? _loadedFor;
  int _loadSeq = 0;
  Future<void>? _completing;
  bool _disposed = false;
  bool _ending = false;

  MeStatus meStatus = MeStatus.none;
  Me? me;

  /// Where to go once sign-in is complete: the page the person asked for,
  /// or was on when they were signed out for being idle.
  String? returnTo;

  SignInNotice? notice;

  /// True from a sign-out made in this tab until the next sign-in.
  bool signedOutHere = false;

  /// Recovery codes that have been issued and not yet acknowledged. While
  /// set, the person is held on the recovery codes screen.
  List<String>? pendingCodes;

  /// Set when set-up could not be finished on the server.
  bool setupFailed = false;

  /// Set after a recovery code was used, until set-up is done again.
  bool cameFromRecovery = false;

  /// How many recovery codes were left after the one just used, when known.
  int? recoveryLeftAfterUse;

  bool get signedIn => auth.signedIn;
  String? get email => auth.email;
  bool get hasFactor => auth.hasVerifiedFactor;
  bool get aal2 => auth.aal2;
  LinkKind get link => auth.link;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _sync() {
    if (!auth.signedIn) {
      _loadedFor = null;
      _loadSeq++;
      me = null;
      meStatus = MeStatus.none;
      pendingCodes = null;
      setupFailed = false;
      _notify();
      return;
    }
    if (_loadedFor != auth.userId) {
      unawaited(reloadMe());
    } else {
      _notify();
    }
  }

  /// Fetches the admin record again. Safe to call at any time.
  Future<void> reloadMe() async {
    final seq = ++_loadSeq;
    if (_loadedFor != auth.userId) me = null;
    _loadedFor = auth.userId;
    if (me == null) {
      meStatus = MeStatus.loading;
      _notify();
    }
    try {
      final data = await _api.call<Json>('me.get');
      if (seq != _loadSeq) return;
      me = Me.fromJson(data);
      meStatus = MeStatus.ready;
    } on ApiFailure catch (e) {
      if (seq != _loadSeq) return;
      if (e.code == 'not_admin') {
        me = null;
        meStatus = MeStatus.notAdmin;
      } else if (me == null) {
        meStatus = MeStatus.failed;
      }
    }
    _notify();
  }

  /// Replaces the admin record with one a write action returned.
  void setMe(Me value) {
    me = value;
    meStatus = MeStatus.ready;
    _notify();
  }

  Future<void> signIn(String email, String password) async {
    await auth.signIn(email, password);
    notice = null;
    signedOutHere = false;
  }

  /// With [keepPlace] the page showing now is remembered and reopened
  /// after the next sign-in (the person did not choose to leave it).
  Future<void> signOut({
    SignInNotice? notice,
    String? returnTo,
    bool everywhere = false,
    bool keepPlace = false,
  }) async {
    this.notice = notice;
    this.returnTo = returnTo;
    signedOutHere = !keepPlace;
    auth.clearLink();
    try {
      await auth.signOut(everywhere: everywhere);
    } finally {
      _sync();
    }
  }

  void clearLink() {
    auth.clearLink();
    _notify();
  }

  /// Uses one recovery code. The server removes the person's authenticator
  /// and, with it, every session they have, so they are sent back to
  /// sign-in; after the password they go straight into set-up.
  Future<void> useRecoveryCode(String code) async {
    final before = me?.recoveryLeft;
    await _api.call<Object?>('me.recovery.use', {'code': code});
    cameFromRecovery = true;
    recoveryLeftAfterUse = before == null || before < 1 ? null : before - 1;
    try {
      await signOut(notice: SignInNotice.recoveryUsed);
    } on AuthFailure {
      // The server has already ended the session.
    }
  }

  /// Call when a console request fails with `mfa_required` or
  /// `unauthenticated`, passing the failure as [cause].
  ///
  /// `unauthenticated` means the server will not accept this sign-in any
  /// more (it ends one that is over 12 hours old, whatever the browser
  /// thinks). Refreshing would not help and would only be refused again,
  /// so the session is ended here: the person lands on sign-in with a
  /// notice, and comes back to the same page afterwards.
  ///
  /// Otherwise (two-step was reset, or no cause given) the session and the
  /// admin record are re-read so the router can send the person to the
  /// right step.
  Future<void> recheck([ApiFailure? cause]) async {
    if (cause?.code == 'unauthenticated') {
      if (!auth.signedIn || _ending) return;
      _ending = true;
      try {
        await signOut(notice: SignInNotice.sessionEnded, keepPlace: true);
      } on AuthFailure {
        // Signed out on this device all the same.
      } finally {
        _ending = false;
      }
      return;
    }
    try {
      await auth.refresh();
    } on AuthFailure {
      // Fall through: the admin record decides.
    }
    if (auth.signedIn) {
      await reloadMe();
    } else {
      _sync();
    }
  }

  /// Confirms a new authenticator's first code, then finishes set-up.
  Future<void> confirmEnrollment(String factorId, String code) async {
    await auth.verifyTotp(code, factorId: factorId);
    try {
      await auth.removeOtherFactors(factorId);
    } on AuthFailure {
      // The new authenticator works; a leftover old one is harmless.
    }
    await completeSetup();
  }

  /// Tells the server two-step is on. The first time, it answers with the
  /// recovery codes; they are held in [pendingCodes] until acknowledged.
  /// Concurrent calls share one request.
  Future<void> completeSetup() =>
      _completing ??= _completeSetup().whenComplete(() => _completing = null);

  Future<void> _completeSetup() async {
    setupFailed = false;
    try {
      final data = await _api.call<Object?>('me.setup.complete');
      final codes = codesOf(data);
      if (codes.isNotEmpty) pendingCodes = codes;
      cameFromRecovery = false;
      final name = auth.metadataName?.trim() ?? '';
      if (name.isNotEmpty && (me?.name.trim().isEmpty ?? true)) {
        try {
          await _api.call<Object?>('me.update', {'name': name});
        } on ApiFailure {
          // The name can be set later in My account.
        }
      }
      await reloadMe();
    } on ApiFailure {
      setupFailed = true;
      _notify();
    }
  }

  /// The person has ticked "I've saved these codes".
  void acknowledgeCodes() {
    pendingCodes = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
