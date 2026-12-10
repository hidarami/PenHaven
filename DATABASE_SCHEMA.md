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
| `todos` | Cloud mirror of local tasks |
| `published_entries` | Sanctuary feed rows (named/anonymous, category, clap/comment counters, `is_hidden`) |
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

The offline source of truth: stories, entries, entry versions, todos.
Current schema version is **8** (`time_capsules` was removed in v8 and is
intentionally absent; older backups restore normally and skip it).

Mercy auto-archiving is a local-DB behaviour, enforced by
`TodoDao.archiveExpired()` (`lib/data/todo_dao.dart`) on every todo load:
unfinished tasks archive after 48h from creation, or 24h past deadline;
completed/archived tasks are excluded, and pending deadline notifications
for auto-archived tasks are cancelled.

## History

Cadmus 1.0.x used Supabase (Postgres + Auth + Storage). 1.1.0 migrated the
backend to Cloudflare Workers + D1 + R2 behind the same
`BackendService` contract — see `CLOUDFLARE_SETUP.md`. The earlier
PocketBase migration file was removed with that backend.
