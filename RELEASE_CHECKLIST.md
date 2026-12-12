# Release Checklist

Run through this before publishing a new version of Cadmus.

CI (`.github/workflows/build-apk.yml`) enforces the first two items on every
push and pull request via a `verify` job. Run them locally too — they are the
cheapest possible bug filter.

## Code
- [ ] `flutter analyze` — no errors (skim the warnings too)
- [ ] `flutter test` — all tests pass
- [ ] Bump `version:` in `pubspec.yaml` (format `x.y.z+buildNumber`)
- [ ] Update `CHANGELOG.md` with the new version's notes

## Functionality smoke test
- [ ] Create a story, write an entry, add a header + inline image (verify
      the new gallery picker works end-to-end)
- [ ] Export an entry as PDF and TXT
- [ ] Set a PIN, lock the app, unlock with PIN, unlock with biometrics
- [ ] Change the PIN — confirm biometric unlock preference is preserved
- [ ] Forgot-PIN recovery flow works with the recovery code shown at setup
- [ ] Publish an entry to Sanctuary (anonymous + named), confirm it appears
      in the feed
- [ ] From a published entry, tap **Share** → **Share card** → confirm the
      native OS share sheet appears with app options (Messages, WhatsApp,
      Instagram, etc.)
- [ ] Toggle Sanctuary off/on in Settings, confirm published entries
      hide/reappear
- [ ] Confirm mercy-rule archiving on an old to-do
- [ ] Upgrade test: install over a previous build and confirm the app opens
      (DB migration runs; the removed `time_capsules` table is dropped)
- [ ] Backup & Export produces a JSON file, and restoring it succeeds

## Store readiness (Android)
- [ ] Signed release keystore configured via GitHub secrets
- [ ] App icon: run `python3 tool/generate_icons.py` (writes every platform
      size), or `dart run flutter_launcher_icons` for the Android/iOS sets
- [ ] **User-generated content:** the community needs a way to report a piece
      and to block an author before it ships to Google Play. This is not
      built yet.
- [ ] Privacy Policy URL ready for Play Console (host `PRIVACY.md`, e.g. via
      the GitHub Pages site)
- [ ] Screenshots captured for store listing (also referenced from `README.md`)
- [ ] Data Safety form completed in Play Console (no ads, no data sales;
      Cloudflare disclosed; no location or weather lookups)
- [ ] `LICENSE` present at the repo root

## Release
- [ ] Tag the release: `git tag vX.Y.Z && git push origin vX.Y.Z`
- [ ] Confirm GitHub Actions built and attached the APK to the new Release
- [ ] Update the download website (`docs/index.html`) version label if shown
- [ ] Announce 🎉

## Backend cutover (only when migrating providers)

See `MIGRATION_SUPABASE_TO_POCKETBASE.md`. Do not tag a release mid-cutover — run
the full cutover test matrix against the new backend first, and keep
`BACKEND=supabase` as the documented rollback.
