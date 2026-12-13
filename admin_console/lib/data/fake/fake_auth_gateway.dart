import 'dart:async';

import '../session.dart';

/// An in-memory [AuthGateway] for tests and the `FAKE_API` build. No
/// network, nothing persisted.
///
/// Any email and password signs in. Special inputs, mirroring the mockup:
///
/// - password `wrong`, `locked` or `offline`: the matching sign-in failure;
/// - code `000000`: a wrong code; `111111`: too many wrong codes;
/// - current password `wrong` (Change password): not the current password.
///
/// An email starting `new.` or `sam.` has no authenticator yet, so it goes
/// through set-up. Tests can also set the state directly through the
/// constructor, or make the next call fail with [failNext].
class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({
    bool signedIn = false,
    String email = 'maya@example.com',
    bool hasFactor = true,
    bool aal2 = false,
    LinkKind link = LinkKind.none,
    this.metadataName,
  }) : _signedIn = signedIn,
       _email = email,
       _hasFactor = hasFactor,
       _aal2 = signedIn && aal2,
       _link = link;

  /// Where a visit to the demo starts, from the page address: `/welcome`
  /// and `/set-password` behave as if an email link had been followed.
  factory FakeAuthGateway.demo(String path) => switch (path) {
    '/welcome' => FakeAuthGateway(
      signedIn: true,
      email: 'sam.whitfield@example.com',
      hasFactor: false,
      link: LinkKind.invite,
    ),
    '/set-password' => FakeAuthGateway(signedIn: true, link: LinkKind.recovery),
    _ => FakeAuthGateway(),
  };

  static const secret = 'JBSWY3DPEHPK3PXPK4TUMQ2A';

  final _changes = StreamController<void>.broadcast(sync: true);
  bool _signedIn;
  String _email;
  bool _hasFactor;
  bool _aal2;
  LinkKind _link;
  int _factorSeq = 0;
  bool _serverSignedOut = false;

  /// Whether each email has an authenticator, once that differs from the
  /// default for its prefix.
  final Map<String, bool> _factors = {};

  /// The next call to any method throws this instead of working.
  AuthFailureKind? failNext;

  /// Method names in the order they were called, with their main argument.
  final List<String> calls = [];

  @override
  String? metadataName;

  @override
  bool get signedIn => _signedIn;

  @override
  String? get userId => _signedIn ? 'user:$_email' : null;

  @override
  String? get email => _signedIn ? _email : null;

  @override
  bool get hasVerifiedFactor => _signedIn && _hasFactor;

  @override
  bool get aal2 => _signedIn && _aal2;

  @override
  LinkKind get link => _link;

  @override
  void clearLink() => _link = LinkKind.none;

  @override
  Stream<void> get changes => _changes.stream;

  /// What the server does when a recovery code is used or two-step is
  /// reset: the authenticator is gone, until the person sets one up again.
  /// With [signOut] the sessions go too, as Supabase does when a factor is
  /// removed; that is seen at the next [refresh] or [signOut].
  void dropFactor({bool signOut = false}) {
    _hasFactor = false;
    _factors[_email] = false;
    if (signOut) _serverSignedOut = true;
  }

  void _enter(String call) {
    calls.add(call);
    final fail = failNext;
    if (fail != null) {
      failNext = null;
      throw AuthFailure(fail);
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    _enter('signIn ${email.trim()}');
    switch (password.trim().toLowerCase()) {
      case 'wrong':
        throw const AuthFailure(AuthFailureKind.wrongDetails);
      case 'locked':
        throw const AuthFailure(AuthFailureKind.rateLimited);
      case 'offline':
        throw const AuthFailure(AuthFailureKind.offline);
    }
    _email = email.trim().toLowerCase();
    _signedIn = true;
    _aal2 = false;
    _hasFactor =
        _factors[_email] ??
        !(_email.startsWith('new.') || _email.startsWith('sam.'));
    _serverSignedOut = false;
    metadataName = null;
    _changes.add(null);
  }

  @override
  Future<void> signOut({bool everywhere = false}) async {
    _enter(everywhere ? 'signOut everywhere' : 'signOut');
    _signedIn = false;
    _aal2 = false;
    _link = LinkKind.none;
    _changes.add(null);
  }

  @override
  Future<void> signOutOthers() async => _enter('signOutOthers');

  @override
  Future<void> sendPasswordReset(String email) async =>
      _enter('sendPasswordReset ${email.trim()}');

  @override
  Future<void> updatePassword(String password, {String? name}) async {
    _enter('updatePassword');
    if (name != null) metadataName = name;
  }

  @override
  Future<void> checkPassword(String password) async {
    _enter('checkPassword');
    if (password.trim().toLowerCase() == 'wrong') {
      throw const AuthFailure(AuthFailureKind.wrongDetails);
    }
  }

  @override
  Future<TotpEnrollment> enrollTotp() async {
    _enter('enrollTotp');
    final label = Uri.encodeComponent('VitalTable admin:$_email');
    return TotpEnrollment(
      factorId: 'factor-${++_factorSeq}',
      uri: 'otpauth://totp/$label?secret=$secret&issuer=VitalTable%20admin',
      secret: secret,
    );
  }

  @override
  Future<void> verifyTotp(String code, {String? factorId}) async {
    _enter('verifyTotp ${factorId ?? 'current'}');
    if (code == '000000') throw const AuthFailure(AuthFailureKind.wrongCode);
    if (code == '111111') throw const AuthFailure(AuthFailureKind.rateLimited);
    if (factorId != null) {
      _hasFactor = true;
      _factors[_email] = true;
    }
    _aal2 = true;
    _changes.add(null);
  }

  @override
  Future<void> removeOtherFactors(String keepFactorId) async =>
      _enter('removeOtherFactors $keepFactorId');

  @override
  Future<void> refresh() async {
    _enter('refresh');
    if (_serverSignedOut) {
      _serverSignedOut = false;
      _signedIn = false;
      _aal2 = false;
    }
    _changes.add(null);
  }
}
