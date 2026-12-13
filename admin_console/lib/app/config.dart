/// Console-wide configuration. These are public client identifiers (they
/// ship inside every build); every secret lives on the server.
abstract final class ConsoleConfig {
  /// The same Supabase project as the phone app (lib/app/config.dart).
  static const supabaseUrl = 'https://ivtfundakquepcdrrpza.supabase.co';

  /// The project's publishable key.
  static const supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml2dGZ1bmRha3F1ZXBjZHJycHphIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjcxNDg4MDQsImV4cCI6MjA4MjcyNDgwNH0.n8BnmtBlndx2jO8vuj0LyT6xZzLZQydlyKAddRwFJOM';

  /// Build with `--dart-define=FAKE_API=true` to run the whole console on
  /// an in-memory backend with example data and no network (lib/data/fake).
  static const fakeApi = bool.fromEnvironment('FAKE_API');

  /// The one server function behind every console action.
  static const adminFunction = 'admin-api';

  /// Sign out after this long with no pointer or keyboard activity.
  static const idleTimeout = Duration(minutes: 30);

  /// What an authenticator app shows as the account's issuer.
  static const totpIssuer = 'VitalTable admin';

  static const minPasswordLength = 12;
}
