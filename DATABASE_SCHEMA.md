# Database schema

Cadmus has two databases. This file summarises both; the executable sources
of truth are the linked files.

## 1. Cloud — Cloudflare D1 (`cloudflare/schema.sql`)

The Worker API's database. Apply/sync with
`wrangler d1 execute cadmus-db --remote --file=cloudflare/schema.sql`
(see [CLOUDFLARE_SETUP.md](CLOUDFLARE_SETUP.md)). Booleans are stored as
`INTEGER 0/1`; the Worker converts them to JSON booleans. Timestamps are
ISO-8601 UTC text. IDs are UUIDs generated client- or server-side.

| Table | Purpose |
| --- | --- |
| `users` | Accounts: email, PBKDF2 password hash (nullable for Google-only), `google_sub` |
| `stories` | Cloud mirror of local stories (`user_id`, `isDeleted` soft-delete) |
| `entries` | Cloud mirror of local entries, incl. `blocks_json` block-editor payload |
| `published_entries` | Community feed rows (named/anonymous, category, clap/comment counters, `is_hidden`) |
| `community_claps` | PK `(entry_id, user_id)` — one clap per user per entry |
| `community_comments` | Comments on published entries |
| `write_backs` | Reflections/write-backs: origin entry, optional inspiration reflection, private/public |
| `reflection_replies` | Reply threads on reflections |
| `reflection_claps` | PK `(reflection_id, user_id)` |
| `community_views` | PK `(entry_id, user_id)` — unique views |
| `featured_entries` | Rotating featured entry with `featured_until` expiry |

There are no SQL foreign keys in D1; ownership and visibility are enforced
by the Worker's queries (every write is scoped by the authenticated
`user_id`). Media (avatars, share cards) lives in R2, not D1.

## 2. Local — SQLite on device (`lib/data/database_helper.dart`)

The offline source of truth: stories (shown as **collections**), entries
(shown as **pieces**) and entry versions. Current schema version is **10**.

Migration history worth knowing:

- **v8** removed `time_capsules`.
- **v9** removed `todos` (tasks were removed from the app).
- **v10** made `entries.storyId` nullable, so a piece can exist without a
  collection (`ON DELETE SET NULL`). SQLite can't change a column in place,
  so the table is rebuilt. Because `entry_versions` cascades from `entries`,
  the migration copies version history aside first and restores it after.

Older backups restore normally. Tables the app no longer has (`todos`,
`time_capsules`) are ignored on restore.

On the Cloudflare mirror, `entries.storyId` is `NOT NULL`, so a loose piece
is stored with `storyId = ''` and mapped back to `null` by the app.

Removing a collection keeps its pieces: they become loose pieces.

## History

Cadmus 1.0.x used Supabase (Postgres + Auth + Storage). 1.1.0 migrated the
backend to Cloudflare Workers + D1 + R2 behind the same
`BackendService` contract — see `CLOUDFLARE_SETUP.md`. The earlier
PocketBase migration file was removed with that backend.
