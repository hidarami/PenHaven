import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central access to build-time configuration.
///
/// Resolution order:
///   1. `--dart-define` values — used by CI and release builds so that no
///      credentials file is ever bundled or committed.
///   2. The bundled `.env` asset — convenience for local development only.
///
/// Nothing here is required for the app to run. PenHaven is offline-first and
/// every cloud/community feature degrades gracefully when unconfigured.
///
/// See `lib/services/backend.dart` for the adapter that consumes [backend].
class Env {
  Env._();

  // ── Compile-time defines ──────────────────────────────────────────────────
  static const String _defSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _defSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _defGoogleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const String _defBackend = String.fromEnvironment('BACKEND');

  /// Reads [key], preferring the compile-time [defineValue].
  static String _read(String key, String defineValue) {
    if (defineValue.isNotEmpty) return defineValue;
    try {
      return dotenv.env[key] ?? '';
    } catch (_) {
      // dotenv was never loaded (no .env asset in this build). Supported.
      return '';
    }
  }

  // ── Supabase ──────────────────────────────────────────────────────────────
  static String get supabaseUrl => _read('SUPABASE_URL', _defSupabaseUrl);
  static String get supabaseAnonKey =>
      _read('SUPABASE_ANON_KEY', _defSupabaseAnonKey);

  // ── OAuth ─────────────────────────────────────────────────────────────────
  static String get googleWebClientId =>
      _read('GOOGLE_WEB_CLIENT_ID', _defGoogleWebClientId);

  // ── Backend selection ─────────────────────────────────────────────────────
  /// Active backend adapter: `supabase` (default) or `pocketbase`.
  static String get backend {
    final value = _read('BACKEND', _defBackend);
    return value.isEmpty ? 'supabase' : value.toLowerCase();
  }

  /// Human-readable backend name for Settings → About diagnostics.
  static String get backendLabel => backend == 'pocketbase' ? 'PocketBase' : 'Supabase';

  /// True when the active backend has enough configuration to reach the cloud.
  static bool get hasCloudCredentials =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
