/// Supabase credentials.
///
/// Either pass them at run time:
///   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
/// or paste them as the default values below.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Fallback map centre (Connaught Place, New Delhi) when GPS is unavailable.
  static const defaultLat = 28.6315;
  static const defaultLng = 77.2167;
}
