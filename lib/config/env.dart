import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central access to build-time configuration.
///
/// Resolution order:
///   1. `--dart-define` values — used by CI and release builds so that no
///      credentials file is ever bundled or committed.
///   2. The bundled `.env` asset — convenience for local development only.
///
/// Nothing here is required for the app to run. Cadmus is offline-first and
/// every cloud/community feature degrades gracefully when unconfigured.
///
/// See `lib/services/backend.dart` for the adapter that consumes [backend].
class Env {
  Env._();

  // ── Compile-time defines ──────────────────────────────────────────────────
  static const String _defCloudflareApiUrl =
      String.fromEnvironment('CLOUDFLARE_API_URL');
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

  // ── Cloudflare Worker API ─────────────────────────────────────────────────
  /// Base URL of the deployed Cadmus Worker (Workers + D1 + R2), e.g.
  /// `https://cadmus-api.<account>.workers.dev`. Empty = offline-only mode.
  static String get cloudflareApiUrl =>
      _read('CLOUDFLARE_API_URL', _defCloudflareApiUrl);

  // ── OAuth ─────────────────────────────────────────────────────────────────
  /// Google OAuth web client id. Required so google_sign_in can request an
  /// ID token that the Worker can verify, and so the Worker can check the
  /// token's audience. Leave unset to disable Google sign-in.
  static String get googleWebClientId =>
      _read('GOOGLE_WEB_CLIENT_ID', _defGoogleWebClientId);

  // ── Backend selection ─────────────────────────────────────────────────────
  /// Active backend adapter. Only `cloudflare` is implemented; the value is
  /// retained so the seam in `lib/services/backend.dart` stays explicit.
  static String get backend {
    final value = _read('BACKEND', _defBackend);
    return value.isEmpty ? 'cloudflare' : value.toLowerCase();
  }

  /// Human-readable backend name for Settings → About diagnostics.
  static String get backendLabel => 'Cloudflare';

  /// True when the active backend has enough configuration to reach the cloud.
  static bool get hasCloudCredentials => cloudflareApiUrl.isNotEmpty;
}
