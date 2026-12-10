# Cloudflare setup — Cadmus backend

Cadmus's optional cloud features (accounts, Sanctuary, sync mirror, media)
run on a single Cloudflare **Worker** backed by **D1** (data) and **R2**
(avatars + share cards). The Dart client is
`lib/services/cloudflare_service.dart`; the Worker is `cloudflare/src/index.js`.
Everything is documented from the code as of 1.1.0 — the previous
Supabase/PocketBase backends are retired.

## Prerequisites

- A Cloudflare account (free tier is enough)
- Node.js, for Wrangler: `npx wrangler …` works without a local install

## 1. Log in

```powershell
npx wrangler login
```

Approve the OAuth prompt in your browser.

## 2. Create D1 + R2

```powershell
cd cloudflare
npx wrangler d1 create cadmus-db
npx wrangler r2 bucket create cadmus-media
```

Wrangler prints a `database_id` for the new D1 database — paste it into
`cloudflare/wrangler.toml` (replace `PLACEHOLDER_D1_ID`).

## 3. Apply the schema

```powershell
npx wrangler d1 execute cadmus-db --remote --file=schema.sql
```

This creates all tables in `schema.sql` (users, stories/entries/todos
mirror, published entries, claps, comments, write-backs, replies, views,
featured).

## 4. Secrets

```powershell
# JWT signing secret (generate a fresh random value; rotating it logs everyone out)
python -c "import secrets; print(secrets.token_hex(32))" | npx wrangler secret put JWT_SECRET

# Optional: enables Google sign-in verification on the Worker.
# Must be the same web client id the app is built with.
npx wrangler secret put GOOGLE_WEB_CLIENT_ID
```

Passwords are hashed server-side with PBKDF2-SHA256 (100k iterations);
sessions are HS256 JWTs valid for 30 days.

## 5. Deploy

```powershell
npx wrangler deploy
```

Wrangler prints a URL like `https://cadmus-api.<your-subdomain>.workers.dev`.
Smoke-test it:

```powershell
curl https://cadmus-api.<your-subdomain>.workers.dev/health
# {"ok":true,"service":"cadmus-api"}
```

## 6. Point the app at it

```bash
flutter run --dart-define=CLOUDFLARE_API_URL=https://cadmus-api.<you>.workers.dev
# optional, for Google sign-in:
#   --dart-define=GOOGLE_WEB_CLIENT_ID=<your-web-client-id>
```

For CI release builds, add a repository secret `CLOUDFLARE_API_URL`
(and `GOOGLE_WEB_CLIENT_ID` if used); `.github/workflows/build-apk.yml`
already forwards both as `--dart-define`.

Local development: `npx wrangler dev` serves the Worker on
`http://localhost:8787`. From the Android emulator use
`http://10.0.2.2:8787`; from a real device, deploy (or use a tunnel).

## Google sign-in (optional)

1. In Google Cloud Console, create an **OAuth 2.0 Web application** client
   → its client ID is the `GOOGLE_WEB_CLIENT_ID` (app build flag + Worker
   secret, same value).
2. Create an **Android OAuth client** with package `com.cadmus.app` and the
   SHA-1 fingerprint of your signing certificate (release keystore for
   store builds, debug keystore for local builds — mismatch shows a
   "not configured for this build" message in-app).
3. The Worker verifies the Google ID token against Google's JWKS and
   checks the audience against `GOOGLE_WEB_CLIENT_ID`.

Apple/Facebook/GitHub/Discord/Twitter buttons in the auth sheet return a
graceful "not available yet" message — only email/password and Google are
implemented on the Worker.

## API summary

All paths are relative to the Worker base URL. Reads marked public need no
token; everything else needs `Authorization: Bearer <JWT>`.

| Area | Endpoints |
| --- | --- |
| Health | `GET /health` |
| Auth | `POST /auth/signup`, `POST /auth/signin`, `POST /auth/google` |
| Mirror | `PUT/GET /stories`, `DELETE /stories/:id`, `PUT/GET /entries`, `PUT /todos`, `PATCH /todos/:id/archive` |
| Sanctuary | `POST /published`, `GET /published`, `GET /published/mine`, `GET /published/user/:id`, `GET/DELETE /published/:id`, `POST /published/visibility` |
| Claps | `POST/DELETE /published/:id/clap`, `GET /claps/mine`, `POST/DELETE /reflections/:id/clap`, `GET /reflection-claps/mine` |
| Comments | `GET/POST /published/:id/comments`, `DELETE /comments/:id` |
| Views/featured | `POST /published/:id/view`, `GET /views/total`, `GET/POST /featured` |
| Reflections | `POST /writebacks`, `PATCH/DELETE /writebacks/:id`, `POST /writebacks/:id/publish`, `GET /writebacks`, `GET /writebacks/mine`, `GET /writebacks/received`, `GET /writebacks/:id`, `GET/POST /reflections/:id/replies` |
| Media | `POST /media/avatar`, `POST /media/share-card`, `GET /media/*` (R2), `POST /profile/backfill` |

The app never hard-fails when this API is unreachable or unconfigured —
see the contract in `lib/services/backend_service.dart`.
