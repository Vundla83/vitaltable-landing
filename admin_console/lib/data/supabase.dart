import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/config.dart';
import '../platform/browser.dart' as browser;
import 'session.dart';

/// Reads what an email link put in the page address.
///
/// Supabase sends people back with either a session
/// (`#access_token=…&type=recovery|invite`) or a problem
/// (`#error=access_denied&error_code=otp_expired`). Public for tests.
@visibleForTesting
({LinkKind kind, bool hasSession}) readAuthLink(Uri uri) {
  final params = {
    ...uri.queryParameters,
    if (uri.fragment.contains('='))
      ...Uri.splitQueryString(uri.fragment.replaceFirst(RegExp(r'^/?\??'), '')),
  };
  if (params.containsKey('error') ||
      params.containsKey('error_code') ||
      params.containsKey('error_description')) {
    return (kind: LinkKind.expired, hasSession: false);
  }
  if (!params.containsKey('access_token')) {
    return (kind: LinkKind.none, hasSession: false);
  }
  final kind = switch (params['type']) {
    'recovery' => LinkKind.recovery,
    'invite' || 'signup' => LinkKind.invite,
    _ => LinkKind.none,
  };
  return (kind: kind, hasSession: true);
}

/// Connects to Supabase and takes in any session an email link carried.
///
/// The implicit flow is used on purpose: invite links are created on the
/// server and cannot carry a PKCE challenge, and a reset link must work in
/// whichever browser the email is opened in.
///
/// With [dropStoredSession], a session the browser kept from an earlier
/// visit is deleted before Supabase reads it, so it is never restored or
/// sent anywhere. The result's `dropped` says whether there was one.
Future<({SupabaseAuthGateway auth, bool dropped})> initSupabaseAuth({
  bool dropStoredSession = false,
}) async {
  final arrived = browser.pageUri();
  final link = readAuthLink(arrived);

  final storage = SessionStorage(
    SharedPreferencesLocalStorage(
      // The key supabase_flutter uses by default.
      persistSessionKey:
          'sb-${Uri.parse(ConsoleConfig.supabaseUrl).host.split('.').first}'
          '-auth-token',
    ),
    dropStored: dropStoredSession,
  );
  await Supabase.initialize(
    url: ConsoleConfig.supabaseUrl,
    publishableKey: ConsoleConfig.supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.implicit,
      // Handled here, so a bad link becomes a screen instead of a log line.
      detectSessionInUri: false,
      localStorage: storage,
    ),
  );
  final client = Supabase.instance.client;

  var kind = link.kind;
  if (link.hasSession) {
    try {
      await client.auth.getSessionFromUrl(arrived);
    } catch (_) {
      kind = LinkKind.expired;
    }
  }
  if (kind != LinkKind.none) {
    // Take the tokens out of the address bar and the browser history.
    browser.replaceAddress(arrived.path);
  }
  return (
    auth: SupabaseAuthGateway(client, link: kind),
    dropped: storage.dropped,
  );
}

/// The browser's copy of the session, with one addition: when asked to
/// [dropStored], whatever was kept from an earlier visit is removed the
/// moment Supabase opens the storage, before it can be read.
class SessionStorage extends LocalStorage {
  SessionStorage(this._inner, {required this.dropStored});

  final LocalStorage _inner;
  final bool dropStored;

  /// True once a kept session has been removed.
  bool dropped = false;

  @override
  Future<void> initialize() async {
    await _inner.initialize();
    if (!dropStored) return;
    try {
      if (await _inner.hasAccessToken()) {
        await _inner.removePersistedSession();
        dropped = true;
      }
    } catch (_) {
      // Storage that cannot be read holds no session to restore.
    }
  }

  @override
  Future<bool> hasAccessToken() => _inner.hasAccessToken();

  @override
  Future<String?> accessToken() => _inner.accessToken();

  @override
  Future<void> removePersistedSession() => _inner.removePersistedSession();

  @override
  Future<void> persistSession(String persistSessionString) =>
      _inner.persistSession(persistSessionString);
}

/// [AuthGateway] on Supabase Auth, with its built-in authenticator (TOTP)
/// support.
class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._client, {LinkKind link = LinkKind.none})
    : _link = link;

  final SupabaseClient _client;
  LinkKind _link;

  GoTrueClient get _auth => _client.auth;

  @override
  bool get signedIn => _auth.currentSession != null;

  @override
  String? get userId => _auth.currentUser?.id;

  @override
  String? get email => _auth.currentUser?.email;

  @override
  String? get metadataName {
    final name = _auth.currentUser?.userMetadata?['name'];
    return name is String ? name : null;
  }

  List<Factor> get _factors => _auth.currentUser?.factors ?? const [];

  Factor? get _verifiedTotp {
    for (final f in _factors) {
      if (f.factorType == FactorType.totp &&
          f.status == FactorStatus.verified) {
        return f;
      }
    }
    return null;
  }

  @override
  bool get hasVerifiedFactor => _verifiedTotp != null;

  @override
  bool get aal2 =>
      signedIn &&
      _auth.mfa.getAuthenticatorAssuranceLevel().currentLevel ==
          AuthenticatorAssuranceLevels.aal2;

  @override
  LinkKind get link => _link;

  @override
  void clearLink() => _link = LinkKind.none;

  @override
  Stream<void> get changes => _auth.onAuthStateChange
      .map<void>((_) {})
      // A failed background token refresh is not a change of state.
      .handleError((Object _) {});

  @override
  Future<void> signIn(String email, String password) => _guard(
    () => _auth.signInWithPassword(email: email.trim(), password: password),
  );

  @override
  Future<void> signOut({bool everywhere = false}) => _guard(
    () => _auth.signOut(
      scope: everywhere ? SignOutScope.global : SignOutScope.local,
    ),
  );

  @override
  Future<void> signOutOthers() =>
      _guard(() => _auth.signOut(scope: SignOutScope.others));

  @override
  Future<void> sendPasswordReset(String email) => _guard(
    () => _auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: '${browser.pageOrigin()}/set-password',
    ),
  );

  @override
  Future<void> updatePassword(String password, {String? name}) => _guard(
    () => _auth.updateUser(
      UserAttributes(
        password: password,
        data: name == null ? null : {'name': name},
      ),
    ),
  );

  /// Asks the token endpoint directly, so this browser's session (and its
  /// two-step level) is left alone. The throwaway session is ended at once.
  @override
  Future<void> checkPassword(String password) => _guard(() async {
    final base = '${ConsoleConfig.supabaseUrl}/auth/v1';
    final headers = {
      'apikey': ConsoleConfig.supabaseAnonKey,
      'Content-Type': 'application/json',
    };
    final res = await http
        .post(
          Uri.parse('$base/token?grant_type=password'),
          headers: headers,
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 429) {
      throw const AuthFailure(AuthFailureKind.rateLimited);
    }
    if (res.statusCode != 200) {
      throw const AuthFailure(AuthFailureKind.wrongDetails);
    }
    final token = (jsonDecode(res.body) as Map)['access_token'];
    if (token is String) {
      try {
        await http
            .post(
              Uri.parse('$base/logout?scope=local'),
              headers: {...headers, 'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 20));
      } catch (_) {
        // The extra session simply expires.
      }
    }
  });

  @override
  Future<TotpEnrollment> enrollTotp() => _guard(() async {
    for (final f in _factors) {
      if (f.status != FactorStatus.verified) {
        try {
          await _auth.mfa.unenroll(f.id);
        } catch (_) {
          // An unfinished factor that will not go does no harm.
        }
      }
    }
    final res = await _auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: ConsoleConfig.totpIssuer,
      // Names must be unique per person; a move to a new phone enrols a
      // second factor before the first is removed.
      friendlyName: 'Authenticator ${DateTime.now().millisecondsSinceEpoch}',
    );
    final totp = res.totp;
    if (totp == null) throw const AuthFailure(AuthFailureKind.other);
    return TotpEnrollment(factorId: res.id, uri: totp.uri, secret: totp.secret);
  });

  @override
  Future<void> verifyTotp(String code, {String? factorId}) => _guard(() async {
    final id = factorId ?? _verifiedTotp?.id;
    if (id == null) throw const AuthFailure(AuthFailureKind.other);
    await _auth.mfa.challengeAndVerify(factorId: id, code: code);
  });

  @override
  Future<void> removeOtherFactors(String keepFactorId) => _guard(() async {
    for (final f in _factors) {
      if (f.id != keepFactorId) await _auth.mfa.unenroll(f.id);
    }
    await _auth.refreshSession();
  });

  @override
  Future<void> refresh() => _guard(() => _auth.refreshSession());

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure(kindFor(e));
    }
  }

  /// Turns a Supabase Auth error into the console's kinds. Public for tests.
  @visibleForTesting
  static AuthFailureKind kindFor(Object error) {
    if (error is AuthRetryableFetchException ||
        error is http.ClientException ||
        error is TimeoutException) {
      return AuthFailureKind.offline;
    }
    if (error is AuthWeakPasswordException) return AuthFailureKind.weakPassword;
    if (error is AuthSessionMissingException) {
      return AuthFailureKind.sessionGone;
    }
    if (error is AuthException) {
      switch (error.code) {
        case 'invalid_credentials':
          return AuthFailureKind.wrongDetails;
        case 'over_request_rate_limit':
        case 'over_email_send_rate_limit':
          return AuthFailureKind.rateLimited;
        case 'mfa_verification_failed':
        case 'mfa_challenge_expired':
        case 'otp_expired':
          return AuthFailureKind.wrongCode;
        case 'weak_password':
          return AuthFailureKind.weakPassword;
        case 'same_password':
          return AuthFailureKind.samePassword;
        case 'session_not_found':
        case 'session_expired':
        case 'bad_jwt':
        case 'no_authorization':
          return AuthFailureKind.sessionGone;
      }
      if (error.statusCode == '429') return AuthFailureKind.rateLimited;
      if (error.message.toLowerCase().contains('invalid login credentials')) {
        return AuthFailureKind.wrongDetails;
      }
    }
    debugPrint('Unmapped auth error: ${error.runtimeType}');
    return AuthFailureKind.other;
  }
}
