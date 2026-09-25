# Changelog

All notable changes to PenHaven are documented here.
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