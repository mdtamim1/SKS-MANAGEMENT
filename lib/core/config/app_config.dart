/// Public, non-secret runtime configuration for SKS MANAGEMENT.
/// Override via `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`.
abstract final class AppConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://pbltpitciznkiyzlxxll.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_DS8E66bsqDfEePGFzpZmjg_96FzSzfi',
  );
}
