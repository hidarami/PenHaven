# PenHaven on PocketBase

Self-hosted backend for the Sanctuary. Chosen over Supabase because the free
tier has no project cap, needs no "resume after inactivity" dance, and costs
nothing on a small VPS or Fly.io.

## Why PocketBase

| | Supabase free | PocketBase self-hosted |
|---|---|---|
| Projects paused after inactivity | Yes (7 days) | No |
| Concurrent project limit | 2 | Unlimited |
| Cost at this scale | $0 until it pauses, then $25/mo Pro | $0 – $4/mo |
| Ops burden | None | One binary + a volume |

## Hosting

Minimum viable deployment is one small instance with a persistent volume:

* **Fly.io** — `fly launch`, attach a volume at `/pb/pb_data`.
* **Hetzner / DigitalOcean** — $4 droplet running the binary under systemd,
  `pb_data/` on disk.
* **Railway / Render** — deploy the official image, mount a volume for
  `/pb/pb_data`. **A volume is mandatory** — without it every deploy wipes the
  community.

Back up `pb_data/` on a schedule. It contains the SQLite database *and* uploaded
images.

## Importing the schema

`collections.json` in this folder defines every collection, field and API rule.

1. Open the PocketBase admin UI (`/_/`).
2. **Settings → Import collections**.
3. Paste `collections.json` and confirm.

Or recreate by hand using the file as the field-by-field reference.

> `time_capsules` is intentionally absent — the feature was removed in app
> schema v8 (`lib/data/database_helper.dart`).

## API rules, not RLS

Supabase Row Level Security is replaced by PocketBase's per-collection API
rules. The mapping in use:

| Intent | Rule |
|---|---|
| Owner-only read/write (journal mirror) | `user = @request.auth.id` |
| Public feed, owner can see their hidden rows | `isHidden = false \|\| user = @request.auth.id` |
| Public reads, authenticated writes | `listRule: ""`, `createRule: user = @request.auth.id` |
| Server-managed only (featured) | `null` |

Uniqueness that Supabase enforced with composite primary keys is enforced here
with explicit indexes, e.g. one clap per user per entry:

```
CREATE UNIQUE INDEX idx_clap_unique ON community_claps (entry, user)
```

## What replaces the Supabase Edge Function

`supabase/functions/share/index.ts` produced Open Graph tags for link previews
and redirected humans into the `penhaven://` deep link. Moving to PocketBase
means that endpoint must live somewhere else — a Cloudflare Pages Function or
any static host with a rewrite rule. See `MIGRATION_SUPABASE_TO_POCKETBASE.md`.

## Counter fields

Supabase used `increment_comment_count` / `increment_reply_count` RPCs.
In PocketBase, do this in a collection hook (`pb_hooks/*.pb.js`) or bump the
denormalised counter from the client after a successful insert.

## Auth

PocketBase ships its own users collection and supports OAuth2 providers
(Google, Apple, GitHub, Discord, ...). Map the existing sign-in methods in
`lib/services/supabase_service.dart` onto:

* email/password → `authWithPassword`
* Google → `authWithOAuth2` (keeps the native account chooser via
  `google_sign_in`, then exchanges the code)
* Apple / Facebook / GitHub / Discord / Twitter → `authWithOAuth2`
