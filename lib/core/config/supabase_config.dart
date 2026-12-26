/// Supabase connection settings.
///
/// The URL and anon (publishable) key are safe to ship in the app:
/// they only identify the project, and Row Level Security decides
/// what each signed-in user may read or write. The service-role
/// key must NEVER be put here or anywhere in the app.
///
/// Values can be overridden at build time:
/// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
abstract final class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xhmiblqhkhlxmztxqccy.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_4rM3e_xENwiSuszpurozYQ_89K4j1F4',
  );

  /// True once a real project URL and anon key are provided.
  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  /// Set by main() after Supabase.initialize completes. Guards
  /// against touching Supabase.instance before initialization
  /// (for example in widget tests with mock repositories).
  static bool initialized = false;
}
