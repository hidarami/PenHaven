# 🌙 Cadmus

**A private journal for your words — offline first, atmosphere included.**

[![Flutter](https://img.shields.io/badge/Flutter-3.41.9-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Platform](https://img.shields.io/badge/Platform-Android%20%C2%B7%20iOS%20%C2%B7%20Web%20%C2%B7%20Desktop-lightgrey)](#download)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Backend](https://img.shields.io/badge/Backend-Cloudflare%20Workers%20%2B%20D1%20%2B%20R2-F38020?logo=cloudflare&logoColor=white)](CLOUDFLARE_SETUP.md)

[Download](#download) · [Features](#features) · [Getting started](#getting-started) · [Cloud backend](#cloud-backend) · [Privacy](#privacy)

---

## About

Cadmus (formerly PenHaven) is a writing and journaling app. Everything lives
on your device by default: stories, entries, tasks, themes and locks work
completely offline with no account and no network. An optional community
space — the **Sanctuary** — lets you publish entries and reflections for
other writers to read and respond to. It runs on a Cloudflare Worker that
you deploy yourself (see [CLOUDFLARE_SETUP.md](CLOUDFLARE_SETUP.md)); without
one, the app simply runs local-only.

> **Note on older documents:** `vision.md`, `product.md`,
> `information_architecture.md`, `design_system.md`, `THEME.md` and
> `OBSERVABILITY.md` are kept for project history. They describe earlier
> plans (including a retired Supabase/PocketBase backend) and may not match
> the current app. This README, the in-app texts and `PRIVACY.md` describe
> what the code actually does as of 1.1.0.

## Features

### ✍️ Writing

- **Stories & entries** — organise writing into stories; entries support
  header images (16:9, 4:3, 3:1, full-bleed), soft-delete with restore from
  trash, and full-text search across your journal.
- **Block editor** — text, headings, quotes, checklists, bullet lists, code
  blocks, dividers, single images, image grids, YouTube and tweet embeds,
  with inline bold / italic / underline / strikethrough / highlight / links.
- **Version history** — every save in the editor stores a version; restore
  any earlier version from the history screen.
- **Reading fonts** — pick your reading font from a library of Google Fonts
  (serif, sans and display faces) in Settings → Appearance.
- **Time tracking** — the editor quietly logs how long you spent per entry.
- **Export** — PDF, plain text, designed share-card images, full JSON
  backup export and restore (Menu → Backup & Export).

### 🌗 Atmosphere & themes

- **Dynamic atmosphere** — the background, lighting and painters shift with
  the real time of day and live weather (Open-Meteo, no API key; location
  resolved via OpenStreetMap reverse geocoding): golden afternoons,
  midnight ink, rain, snow, fog, starfields and dust motes.
- **21 manual themes** — or pin one yourself in Settings → Themes; the
  weather/time painters still layer on top.
- **Comfort tint** — while you write, a warmer palette can take over
  (driven by the editor state), with gentle milestone celebrations.
- **Minimalist mode** — a calmer editor: simpler toolbar, no cover art,
  Sanctuary tab hidden. Switchable any time in Settings; content is never
  deleted by switching.

### ✅ Tasks

- Tasks with optional deadlines and local notification reminders (renaming
  a task updates its reminder; completing or archiving cancels it).
- **Mercy auto-archive** — on every load, unfinished tasks quietly archive
  themselves: **48 hours** after creation, or **24 hours** after their
  deadline. Completed tasks are never auto-archived. Archived tasks can be
  restored or permanently deleted from the archive sheet.
- Completing a task fades it out over ~3 seconds, then archives it.

### 🔒 Privacy & security

- **Offline-first** — SQLite on-device is the source of truth. Cloud
  features are entirely optional and off until you sign in.
- **App lock** — PIN (stored as a salted SHA-256 hash, never plaintext),
  biometric unlock where available, a recovery code, and automatic locking
  after 5 minutes in the background.
- **No ads, no trackers, no analytics SDKs** in the app. See
  [PRIVACY.md](PRIVACY.md) for exactly what leaves the device and when.

### 🕊️ The Sanctuary (optional community)

Requires internet, a configured Cadmus Worker backend, and sign-in
(email/password or Google). Signed-out users see an explanation screen
instead of a feed.

- Publish entries **named or anonymous**, browsable by category.
- Clap entries and reflections, comment, and track unique views per entry.
- **Write-backs / reflections** — respond to someone else's entry (or to a
  reflection) privately or publicly, with reply threads. Received
  write-backs land in your Library.
- Profiles with display name, avatar, banner and bio; public (non-anonymous)
  entries by user; a rotating featured entry.
- Turning Sanctuary off in Settings hides all of your published entries and
  reflections without deleting them; turning it back on restores them.

### Navigation

Bottom bar: **Home · Library · Sanctuary · Profile** with a centre button
for a new entry (create a story first if you don't have one yet). Reading
an entry opens the reader; **long-press** to edit, **swipe right** to go
back — most screens close the same way.

## Tech stack

| Layer | Choice |
| --- | --- |
| Framework | Flutter 3.41.9 / Dart |
| Local storage | SQLite via `sqflite` (source of truth) |
| State | `provider` |
| Cloud backend | Cloudflare Worker + D1 (SQLite) + R2 — see `cloudflare/` |
| Auth | Worker-issued JWT; email/password (PBKDF2) or Google ID token |
| Weather | Open-Meteo (no key) + OpenStreetMap reverse geocoding |
| Notifications | `flutter_local_notifications` (task deadlines) |

Project layout: `lib/atmosphere/` (painters & overlays), `lib/config/`
(env), `lib/data/` (SQLite DAOs + backup), `lib/models/`, `lib/providers/`,
`lib/screens/` (by feature area), `lib/services/` (backend adapters, lock,
notifications, export), `lib/theme/`, `lib/widgets/`.

## Getting started

Prerequisites: [Flutter SDK](https://docs.flutter.dev/get-started/install)
3.41.9 (the version CI uses).

```bash
git clone https://github.com/hidarami/CADMUS.git
cd CADMUS
flutter pub get
flutter run          # fully offline/local mode — no setup needed
```

### Configuration

Everything cloud-related is optional. To enable the Sanctuary, deploy the
Worker (5 minutes, see [CLOUDFLARE_SETUP.md](CLOUDFLARE_SETUP.md)) and pass
its URL at build time:

```bash
flutter run --dart-define=CLOUDFLARE_API_URL=https://cadmus-api.<you>.workers.dev
```

Configuration resolution lives in `lib/config/env.dart`: `--dart-define`
wins, then a local `.env` asset (`flutter_dotenv`) if you bundle one. Copy
`.env.example` to `.env` for local development. Release CI injects the same
values as `--dart-define` from repository secrets, so no credentials file
is ever written to the runner or bundled into the APK.

| Variable | Purpose |
| --- | --- |
| `CLOUDFLARE_API_URL` | Base URL of your Cadmus Worker |
| `GOOGLE_WEB_CLIENT_ID` | Enables Google sign-in (app + Worker verification) |
| `BACKEND` | Adapter selector (only `cloudflare` is implemented) |

## Testing & analysis

```bash
flutter analyze   # must report no issues
flutter test      # 23 unit tests, no device or network required
```

CI runs both in a `verify` job before building anything. Tests cover model
serialisation, markdown previews, and sparse/corrupt stored-data handling.
Mercy auto-archiving lives in the SQLite DAO (`TodoDao.archiveExpired()`),
so it is exercised against a real database rather than unit tests.

## Building for release

### Android (what CI does)

Pushing a `v*` tag builds a signed release APK with GitHub Actions
(`.github/workflows/build-apk.yml`) and publishes it to GitHub Releases as
`Cadmus-v<version>-android.apk`.
Required repository secrets: the release keystore fields
(`RELEASE_KEYSTORE_BASE64`, `RELEASE_STORE_PASSWORD`, `RELEASE_KEY_PASSWORD`,
`RELEASE_KEY_ALIAS`) plus optional `CLOUDFLARE_API_URL` and
`GOOGLE_WEB_CLIENT_ID`.

Locally:

```bash
flutter build apk --release \
  --dart-define=CLOUDFLARE_API_URL=https://cadmus-api.<you>.workers.dev
```

(Android release signing reads `android/key.properties` if present; without
it the release build is unsigned. The app id is `com.cadmus.app`.)

### iOS

```bash
flutter build ipa --release
```

(Requires an Apple Developer account and Xcode signing configuration.)

## Cloud backend

The Sanctuary and optional sync run on a single Cloudflare Worker backed by
D1 (data) and R2 (avatars/share cards). Full setup, schema and endpoint
reference: [CLOUDFLARE_SETUP.md](CLOUDFLARE_SETUP.md) and
[`cloudflare/`](cloudflare/). The Dart side is one file,
`lib/services/cloudflare_service.dart`, implementing
`lib/services/backend_service.dart`; every method fails soft when offline
or unconfigured, per the offline-first contract.

## Download

📥 **[Download the latest release](https://github.com/hidarami/CADMUS/releases/latest)**

The download page in `docs/` is deployable for free with GitHub Pages
(Settings → Pages → `main` branch, `/docs` folder):
https://hidarami.github.io/CADMUS/

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Privacy

Cadmus is local-first: by default nothing leaves your device except weather
lookups. Cloud features only send data when you sign in and use them.
See [PRIVACY.md](PRIVACY.md).

## License

Distributed under the MIT License. See `LICENSE` for details.
