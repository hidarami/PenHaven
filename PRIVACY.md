# Privacy Policy — Cadmus

_Last updated: 2026-12-10 (Cadmus 1.1.0)_

Cadmus is local-first. Your journal lives on your device, and nothing is
sent anywhere unless a feature you use requires it. This document describes
what the code actually does.

## What stays on your device

Stored locally in an SQLite database (plus app preferences):

- Your stories, entries (including block content and images), tasks,
  themes, fonts, and settings.
- Your app-lock PIN and recovery code — only as salted SHA-256 hashes.
- The editor's version history of your entries.
- A backup you export yourself (JSON/PDF/TXT/share-card) goes wherever
  you save or share it.

Local data is never uploaded unless you sign in and use a cloud feature
(below). The app works fully offline.

## What leaves the device, and when

### Weather & atmosphere (optional location)

Atmosphere features fetch the current weather from
[Open-Meteo](https://open-meteo.com) and resolve a place name via
[OpenStreetMap Nominatim](https://nominatim.org). If you grant location
permission, your approximate coordinates are sent to those services for
that lookup. Decline location and the app falls back to time-of-day themes.

### Cloud account & Sanctuary (only if configured and you sign in)

Community features talk to a Cadmus Worker API on Cloudflare
(Workers + D1 + R2) — an instance deployed by you or your provider.
Nothing is sent to it unless the build was configured with
`CLOUDFLARE_API_URL` **and** you sign in.

When you sign in, the following is sent to and stored by that Worker:

- **Account:** your email address and a PBKDF2-SHA256 password hash
  (email/password), or your Google subject ID + email (Google sign-in;
  the ID token itself is verified and not stored). Sessions use a
  30-day JWT, stored on the device in app preferences.
- **Optional sync mirror:** stories, entries and tasks created while
  signed in may be mirrored to your account so you can restore them on
  another device.
- **What you publish:** entries and reflections you choose to publish
  (named or anonymous), comments, replies, claps ("appreciations") and
  view records tied to your account id, plus your display name, avatar
  image and share-card images (stored in R2).
- Turning Sanctuary off in Settings hides your published entries and
  reflections (`is_hidden`) without deleting them; deleting a published
  entry removes it from the service.

Cloudflare is the infrastructure processor for the Worker deployment.
Google is involved only if you use Google sign-in.

## What Cadmus does not do

- No ads, no advertising identifiers.
- No analytics or crash-reporting SDKs. The app contains no third-party
  trackers; `debugPrint` logging goes nowhere.
- No selling or sharing your data with data brokers.
- No account is required to write, read, lock, export or back up.

## Your controls

- Use the app entirely offline, or sign out at any time (sign-out clears
  the local session token; server-side rows remain until hidden/deleted
  as above).
- Export a full backup at any time (Menu → Backup & Export) and delete
  the app to erase local data.
- Questions or deletion requests: open an issue on the
  [GitHub repository](https://github.com/hidarami/CADMUS/issues).
