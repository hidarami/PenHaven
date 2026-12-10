# Changelog

All notable changes to Cadmus are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- `lib/config/env.dart` — central configuration layer. `--dart-define` values
  take precedence over the optional `.env` asset, so release builds carry no
  credentials file.
- `lib/services/backend_service.dart` and `lib/services/backend.dart` — a
  backend adapter contract plus a single seam, so the cloud provider can be
  swapped without touching any screen.
- `backend/pocketbase/` — PocketBase collection definitions (11 collections with
  fields and API rules) and hosting notes, plus a full migration guide at
  `MIGRATION_SUPABASE_TO_POCKETBASE.md`.
- `LICENSE` (MIT), matching the badge already in the README.
- Real test suite: `test/models_test.dart`, 21 tests covering model
  serialisation, markdown previews and the mercy-rule archiving thresholds.
  Replaces the default Flutter counter template.
- CI now runs a `verify` job (`flutter analyze` + `flutter test`) before
  building, and pull requests no longer produce APKs.

### Changed
- Release builds receive `SUPABASE_URL`, `SUPABASE_ANON_KEY` and
  `GOOGLE_WEB_CLIENT_ID` through `--dart-define`; CI no longer writes a `.env`
  file to the runner.
- `.env` is no longer bundled as a Flutter asset. Local development uses
  `flutter run --dart-define-from-file=.env`.
- `authorLabel` on `PublishedEntry` and `CommunityComment` now trims
  whitespace, so a whitespace-only display name can no longer render as a blank
  byline.

### Removed
- **Time Capsules**, removed in full: the `TimeCapsule` model, `CapsuleDao`, the
  local `time_capsules` table, the `upsertCapsule` cloud write, the "capsule
  ready" notification and the "on this day" resurfacing helper. Local DB schema
  goes 7 → 8 and drops the orphaned table on upgrade; older backups restore
  normally and simply skip it. `DATABASE_SCHEMA.md` and the help docs no longer
  mention it.

---

## [1.1.0] — 2026-12-10

### Changed
- **Renamed PenHaven → Cadmus** across the app (Dart package `cadmus`,
  Android application id `com.cadmus.app`, iOS/macOS/Windows/web names)
  and the GitHub repository. Installing 1.1.0 over 1.0.x is a fresh
  install (new app id) — export a backup first if you need your data.
- **Backend migrated Supabase → Cloudflare.** Auth, sync mirror, Sanctuary
  and media now run on a Cloudflare Worker with D1 + R2 (`cloudflare/`),
  behind the same `BackendService` contract. Email/password accounts
  (PBKDF2-SHA256) and Google sign-in (ID token verified by the Worker) are
  supported; other social providers return a graceful unavailable message.
  The app remains fully offline-first and works with no backend configured.
  See `CLOUDFLARE_SETUP.md`.
- **Docs rewritten to match the code.** README, the download page
  (`docs/index.html`), Privacy Policy, database schema doc, onboarding,
  nav-tutorial and Settings → About texts now describe implemented
  behaviour only. Legacy philosophy documents (vision/product/etc.) are
  kept for history and flagged as outdated in the README.

### Fixed
- Share-card links no longer build through the retired Supabase Edge
  Function; the hosted R2 image URL is shared directly.
- Nav tutorial claimed double-tap opens the editor in the reader; only
  long-press does. Text corrected.
- "Backend not configured" Sanctuary screen pointed at Supabase settings;
  now names `CLOUDFLARE_API_URL`.

### Removed
- Supabase backend (`supabase_flutter`,
  `lib/services/supabase_service.dart`, `supabase/functions/`), the
  unimplemented PocketBase placeholder (`backend/`, its migration doc),
  and the Deno config for edge functions.
- Dead code: `PremiumService` stub (never called; no paywall exists) and
  `Todo.shouldAutoArchive` (superseded by `TodoDao.archiveExpired()`, the
  live mercy auto-archive path). Test count 25 → 23.

---

## [1.0.1] — 2026-12-10

### Fixed
- **Compile error**: removed the dead `_NavBtn` widget in
  `reflection_viewer.dart`, which referenced an undefined `ImageFilter` and
  was never used — the app's only analyzer error.
- **Analyzer hygiene**: 616 issues → 0. Deprecated `Color.withOpacity`
  migrated to `withValues(alpha:)` (467 sites), `Color.value` → `toARGB32()`,
  Supabase `anonKey` → `publishableKey`; `dart fix` applied const,
  super-parameter and `@override` cleanups. All 9 warnings (unused
  locals/imports/elements) resolved.
- **Async context safety**: 17 `use_build_context_synchronously` sites now
  guard with the correct context's `mounted` check or capture `Navigator`
  before popping. This includes the write-back sheet, which pushed the
  editor using an already-popped sheet's context (and whose post-editor
  refresh could never run).
- **`return` in `finally`** (lock screen biometric unlock) restructured.
- **Model robustness**: `Story`, `Entry` and `Todo` `fromMap` no longer throw
  on sparse or corrupt stored rows (missing fields, boolean flags, invalid
  dates, corrupt images JSON) — backups and legacy rows load with sane
  defaults instead of crashing.
- **`Entry.isSameDayAs`** ignored the year (day+month only); it now compares
  the full calendar day. Added `isSameMonthDayAs` for anniversary checks.
- 14 silent `catch (_) {}` blocks now log via `debugPrint`; `AuthService`
  switched from `print` to `debugPrint`.
- **Version drift**: `android/app/build.gradle.kts` hardcoded
  `versionCode 1` / `versionName "1.0.0"`; it now reads
  `flutter.versionCode`/`flutter.versionName` from `pubspec.yaml` (1.0.1+2).

### Removed
- Tracked `node_modules/` (164 files). `sharp` is a dev-only icon tool;
  `node_modules/` is now gitignored and regenerated by `npm install`.

### Added
- Regression tests for anniversary semantics and sparse/corrupt model
  parsing. Suite grows 21 → 25 tests, all passing.

---

## [1.0.0] — 2026-07-27

### Fixed
- **Share sheet**: the Sanctuary share sheet's "Share card" button now
  correctly hands off to the OS share sheet before dismissing itself —
  previously the sheet closed before the share dialog could appear, so no
  app picker ever showed up.
- **Security**: PINs and recovery codes are now stored as salted SHA-256
  hashes instead of a reversible encoding.
- **App Lock**: changing your PIN no longer silently disables biometric
  unlock if you had it enabled.
- Milestone celebration banner now displays for the intended 3.5 seconds
  (was truncated to 3s by an integer-division typo).

### Changed
- Replaced `image_picker` with `wechat_assets_picker` for gallery image
  selection across the whole app (header images, inline images, story
  covers, profile photo, banner). The picker is now themed to match the
  app's accent color for a more integrated feel.
- Recovery code generation now uses a cryptographically secure random
  source instead of a timestamp-derived value.

### Added
- GitHub Actions workflow now publishes signed release APKs to GitHub
  Releases automatically on version tags.
- README, Privacy Policy, and Contributing guide for public release.
- Simple static download website (`docs/index.html`), deployable for free
  via GitHub Pages.

---

## [0.x] — Pre-release

Initial development of the core writing experience, atmosphere system,
Sanctuary community features, and app lock.