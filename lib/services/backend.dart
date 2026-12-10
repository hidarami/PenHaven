import 'backend_service.dart';
import 'cloudflare_service.dart';

/// Single access point for every cloud-backed feature.
///
/// Screens and providers talk to [BackendService] implementations directly
/// (today: [CloudflareService], a Cloudflare Worker + D1 + R2 backend — see
/// `cloudflare/` and CLOUDFLARE_SETUP.md). This seam is retained so a future
/// adapter can be swapped in one place without touching a screen.
///
/// The app is offline-first: [BackendService] is always safe to call even when
/// no backend is configured or the device is offline.
class Backend {
  Backend._();

  /// The active adapter: Cadmus runs on Cloudflare.
  static BackendService get instance => CloudflareService.instance;
}
