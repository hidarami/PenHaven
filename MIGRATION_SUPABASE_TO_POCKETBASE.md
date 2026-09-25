# Migrating PenHaven off Supabase → PocketBase

## Why

The Supabase free tier pauses projects after ~7 days of inactivity and caps you
at **2 active projects**. Once both slots are used the project cannot be resumed
without upgrading to Pro ($25/mo). That is an unacceptable dependency for a
quiet writing app that may see no traffic for weeks.

PocketBase removes that failure mode entirely: one self-hosted binary with
SQLite, it never pauses, and there is no project cap.

## Status of this migration

**Done (in this repository):**

* `lib/config/env.dart` — dart-define-first configuration layer with a
  `BACKEND` selector (`supabase` | `pocketbase`).
* `lib/services/backend_service.dart` — the full adapter contract (auth, journal
  mirror, Sanctuary, reflections, images).
* `lib/services/backend.dart` — the single seam every screen should call.
  Today it always resolves to `SupabaseService`; the PocketBase branch is added
  in step 4 below and no other file needs to change.
* `.env` is no longer bundled as a Flutter asset. Release builds receive
  configuration through `--dart-define` (see `.github/workflows/build-apk.yml`).
* `backend/pocketbase/collections.json` — all 11 collections with fields and API
  rules, ready to import.
* `backend/pocketbase/README.md` — hosting, rules and hook notes.

**Remaining (needs a running PocketBase instance):**

1. Provision PocketBase and import `collections.json`.
2. Add the `pocketbase` pub package and implement `PocketBaseService`.
3. Move the share/OG endpoint off the Supabase Edge Function.
4. Flip `Backend.instance` and run the cutover test matrix.

## Prerequisites

* A PocketBase instance with a persistent volume for `pb_data/`.
* The `pocketbase` Dart package added to `pubspec.yaml`.
* A Cloudflare Pages (or equivalent) project for the share endpoint.

## Step 1 — Provision the backend

Follow `backend/pocketbase/README.md`. Verify before touching the app:

```
GET  /api/health
POST /api/collections/users/auth-with-password
GET  /api/collections/published_entries/records
```

`published_entries` must return rows to an unauthenticated client (public feed)
but reject writes without a token.

## Step 2 — Table mapping

`time_capsules` is **gone** — dropped in app schema v8. Do not recreate it.

| Supabase (`DATABASE_SCHEMA.md`) | PocketBase collection | Notes |
|---|---|---|
| `auth.users` | `users` (built in) | PocketBase's own auth collection |
| `stories` | `stories` | owner-only rules |
| `entries` | `entries` | `story` relation, cascade delete |
| `todos` | `todos` | owner-only rules |
| `published_entries` | `published_entries` | public read, owner write |
| `community_claps` | `community_claps` | unique index on (entry, user) |
| `community_comments` | `community_comments` | replaces `increment_comment_count` |
| `write_backs` | `write_backs` | private + public reflections |
| `reflection_replies` | `reflection_replies` | replaces `increment_reply_count` |
| `reflection_claps` | `reflection_claps` | composite key → unique index |
| `community_views` | `community_views` | composite key → unique index |
| `featured_entries` | `featured_entries` | server-managed only |
| `time_capsules` | — | **REMOVED** |

### Column naming

The SQLite models already emit snake_case (`user_id`, `created_at`,
`header_image`, `profile_image_url`, ...) while PocketBase uses camelCase field
names. Do the translation **inside `PocketBaseService`** — one private
`_toPb()` / `_fromPb()` pair per entity. Do **not** change the models: the local
SQLite schema, `BackupService` and `restore` all depend on the current keys.

### Timestamps

Supabase used `created_at timestamp with time zone DEFAULT now()`. PocketBase
provides `created` / `updated` automatically. Keep the app's own
`clientCreatedAt` / `clientUpdatedAt` text fields for the journal mirror so that
"last written" ordering survives an import from a local backup.

## Step 3 — Move the share / OG endpoint

`supabase/functions/share/index.ts` did two things:

1. Served Open Graph meta tags to crawlers so shared links unfurl.
2. Redirected humans to `penhaven://community/entry/<id>`.

Replace it with a Cloudflare Pages Function (`functions/share.ts`) that:

* keeps the same bot user-agent sniffing list,
* reads the single entry from PocketBase's REST API
  (`/api/collections/published_entries/records/<id>`) instead of PostgREST,
* falls back to a hosted page when the app is not installed.

The `penhaven://` scheme is already registered in
`android/app/src/main/AndroidManifest.xml`, so only the host changes.

## Step 4 — Implement `PocketBaseService`

Add the package, then create `lib/services/pocketbase_service.dart`:

```yaml
dependencies:
  pocketbase: ^0.22.0
```

It must `implements BackendService` (see `lib/services/backend_service.dart`)
and follow the same fail-soft rules as `SupabaseService`: never throw for
network or credential problems, return `[]` / `false` / `null` and
`debugPrint` instead.

### Method mapping

| `BackendService` member | Supabase today | PocketBase equivalent |
|---|---|---|
| `isConfigured` | `isSupabaseConfigured` | `Env.pocketBaseUrl.isNotEmpty` |
| `signInWithEmail` / `signUpWithEmail` | `auth.signInWithPassword` / `signUp` | `collection('users').authWithPassword` / `.create` |
| `signInWithGoogle` | `auth.signInWithIdToken` | `collection('users').authWithOAuth2Code('google', ...)` |
| `signInWithApple/Facebook/GitHub/Discord/Twitter` | `auth.signInWithOAuth` | `authWithOAuth2Code(<provider>, ...)` |
| `signOut` | `auth.signOut` | `authStore.clear()` |
| `upsertStory` / `upsertEntry` / `upsertTodo` | `.from(t).upsert(map)` | `.collection(t).update(id, body)` else `.create(body)` |
| `archiveTodo` | `.from('todos').update(...)` | `.collection('todos').update(id, {...})` |
| `publishEntry` | `.from('published_entries').upsert` | same via `collection('published_entries')` |
| `getPublishedEntries` | `.select().eq().order().range()` | `.getList(page + 1, limit, filter: 'isHidden = false', sort: '-created')` |
| `getMyPublishedEntries` | `.eq('user_id', userId)` | `filter: 'user = "<userId>"'` |
| `getPublicEntriesByUser` | `.eq('user_id').eq('is_anonymous', false)` | `filter: 'user = "<id>" && isAnonymous = false'` |
| `clapEntry` / `removeClap` | insert / delete row | `.collection('community_claps').create/delete` |
| `getClappedEntryIds` | `.in_('entry_id', ids)` | `filter: 'user = "<id>" && entry ?~ "<a,b,c>"'` |
| `addCommunityComment` | insert + `increment_comment_count` RPC | insert + hook or client counter bump |
| `recordView` / `getTotalUniqueViewsByUser` | insert / count | `.create` (unique index dedupes) + `.getList(filter: 'entry.user = ...')` totalItems |
| `uploadProfileImage` / `uploadShareCard` | `storage.from().upload()` | `FormData` file upload on the record |
| `backfillProfileImageUrl` | update where `user_id` | `.getFullList(filter: 'user = "<id>"')` + update each |
| `submitWriteBack` / `updateWriteBack` / `publishWriteBack` | `write_backs` upsert | same collection, `isPrivate` flag |
| `getReflectionsForEntry` | `.eq('origin_entry_id').eq('is_private', false)` | `filter: 'originEntry = "<id>" && isPrivate = false'` |
| `clapReflection` / `removereflectionClap` | `reflection_claps` | same |
| `addReflectionReply` | insert + `increment_reply_count` RPC | insert + hook |
| `getActiveFeatured` | `featured_entries` + decay | `filter: 'featuredUntil > "<now>"'` |
| `setFeaturedEntry` | insert row | server-managed; no client rule |

Two Supabase features have **no direct equivalent** and need PocketBase hooks in
`pb_hooks/`:

* `increment_comment_count` / `increment_reply_count` RPCs
* server-side clock (`DEFAULT now()`) — use PocketBase's automatic `created`

## Step 5 — Flip the switch

`lib/services/backend.dart`:

```dart
static BackendService get instance => Env.backend == 'pocketbase'
    ? PocketBaseService.instance
    : SupabaseService.instance;
```

Then route call sites. Every screen currently calls `SupabaseService.instance.`
directly — replace with `Backend.instance.` and swap the import from
`services/supabase_service.dart` to `services/backend.dart`. This is the whole
point of the seam: no screen needs any other change.

`main.dart` keeps its direct `SupabaseService.initialize()` call only while
Supabase remains a supported adapter.

## Step 6 — Data migration

1. Export from Supabase (SQL editor → CSV, or the REST API) for each table.
2. Import into PocketBase with one `POST /api/collections/<c>/records` per row,
   remapping `user_id` → the PocketBase user id for the same email, and
   converting snake_case → camelCase.
3. Re-upload images: Supabase Storage paths are not portable, so re-fetch each
   `header_image` / `profile_image_url` and `POST` it to PocketBase.
4. Verify counts match per collection before switching `BACKEND`.

Local SQLite is unaffected: it is the source of truth and never waits for the
cloud. A user who never signs in notices nothing.

## Cutover test matrix

Run against the PocketBase instance before flipping `BACKEND`:

- [ ] Sign up + sign in with email, then sign in with Google
- [ ] Create story → entry → todo; verify rows appear in the collections
- [ ] Publish an entry anonymously **and** named; confirm both render in the feed
- [ ] Appreciate, un-appreciate, comment, delete comment
- [ ] Write back privately, publish it, reply to a reflection
- [ ] Upload an avatar; confirm `backfillProfileImageUrl` updates old rows
- [ ] Toggle Sanctuary off → entries disappear from the feed (not deleted)
- [ ] Share a link; confirm the OG preview unfurls and the deep link opens
- [ ] Airplane mode: app still boots, journal still readable/writable
- [ ] `PUBLIC` client cannot write to `published_entries` (rules check)

## Rollback

Set `BACKEND=supabase` and redeploy — the Supabase adapter stays in the tree
until the PocketBase instance has run clean for a full release cycle. Keep
`supabase/functions/share/` in git even after cutover so the old links keep
resolving.
