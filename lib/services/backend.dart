import '../config/env.dart';
import 'backend_service.dart';
import 'supabase_service.dart';

/// Single access point for every cloud-backed feature.
///
/// Screens and providers depend on this seam — never on a concrete adapter —
/// so swapping providers becomes a configuration change (`BACKEND=...`) rather
/// than a refactor. See [BackendService] for the contract, and
/// `MIGRATION_SUPABASE_TO_POCKETBASE.md` for the adapter checklist.
///
/// The app is offline-first: [BackendService] is always safe to call even when
/// no backend is configured or the device is offline.
class Backend {
  Backend._();

  /// The adapter selected by [Env.backend].
  ///
  /// Today only Supabase is implemented, so this always resolves to
  /// [SupabaseService]. When the PocketBase adapter lands it is added here as a
  /// `case 'pocketbase'` branch and no other file needs to change.
  static BackendService get instance => SupabaseService.instance;
}
