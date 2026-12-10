// Cadmus API — Cloudflare Worker (D1 + R2).
//
// Implements the contract in lib/services/backend_service.dart:
//   * email/password auth (PBKDF2-SHA256 hashes in D1, HS256 JWT bearer tokens)
//   * Google sign-in (ID token verified against Google's JWKS)
//   * local-content mirror (stories / entries / todos)
//   * Sanctuary (published entries, claps, comments, views, featured)
//   * write-backs / reflections + replies
//   * media uploads to R2 (avatars, share cards), served from /media/*
//
// Everything fails soft on the client: the app is offline-first and treats
// any non-2xx here as "offline", so endpoints return JSON errors rather than
// throwing HTML.

const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET,POST,PUT,PATCH,DELETE,OPTIONS",
  "access-control-allow-headers": "content-type,authorization",
};

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { "content-type": "application/json", ...CORS },
  });
}
const err = (msg, status = 400) => json({ error: msg }, status);
const nowIso = () => new Date().toISOString();
const newId = () => crypto.randomUUID();
const toBool = (v) => v === 1 || v === true;
const toInt = (v) => (v === true || v === 1 ? 1 : 0);

// ── Crypto helpers ────────────────────────────────────────────────────────────

const enc = new TextEncoder();
const dec = new TextDecoder();
const toHex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
const fromHex = (hex) => Uint8Array.from(hex.match(/.{1,2}/g).map((h) => parseInt(h, 16)));
const b64url = (buf) =>
  btoa(String.fromCharCode(...new Uint8Array(buf)))
    .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const fromB64url = (s) => {
  const b64 = s.replaceAll("-", "+").replaceAll("_", "/").padEnd(Math.ceil(s.length / 4) * 4, "=");
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
};

async function hashPassword(password) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const key = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt, iterations: 100000, hash: "SHA-256" }, key, 256);
  return `${toHex(salt)}:${toHex(bits)}`;
}

async function verifyPassword(password, stored) {
  if (!stored || !stored.includes(":")) return false;
  const [saltHex, hashHex] = stored.split(":");
  const key = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt: fromHex(saltHex), iterations: 100000, hash: "SHA-256" }, key, 256);
  return toHex(bits) === hashHex;
}

async function hmacKey(secret) {
  return crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);
}

async function signJwt(payload, secret) {
  const header = b64url(enc.encode(JSON.stringify({ alg: "HS256", typ: "JWT" })));
  const body = b64url(enc.encode(JSON.stringify(payload)));
  const sig = await crypto.subtle.sign("HMAC", await hmacKey(secret), enc.encode(`${header}.${body}`));
  return `${header}.${body}.${b64url(sig)}`;
}

async function verifyJwt(token, secret) {
  try {
    const [h, p, s] = token.split(".");
    if (!h || !p || !s) return null;
    const ok = await crypto.subtle.verify("HMAC", await hmacKey(secret), fromB64url(s), enc.encode(`${h}.${p}`));
    if (!ok) return null;
    const payload = JSON.parse(dec.decode(fromB64url(p)));
    if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) return null;
    return payload;
  } catch {
    return null;
  }
}

function issueToken(user, env) {
  const now = Math.floor(Date.now() / 1000);
  return signJwt({ sub: user.id, email: user.email, iat: now, exp: now + 30 * 24 * 3600 }, env.JWT_SECRET);
}

async function requireAuth(req, env) {
  const header = req.headers.get("authorization") || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!token) return null;
  const payload = await verifyJwt(token, env.JWT_SECRET);
  if (!payload) return null;
  return { id: payload.sub, email: payload.email };
}

// Google ID-token verification against Google's public JWKS (RS256).
let googleCertsCache = null;
async function verifyGoogleIdToken(idToken) {
  const parts = (idToken || "").split(".");
  if (parts.length !== 3) return null;
  const [h, p, s] = parts;
  let header, payload;
  try {
    header = JSON.parse(dec.decode(fromB64url(h)));
    payload = JSON.parse(dec.decode(fromB64url(p)));
  } catch { return null; }
  if (!googleCertsCache || googleCertsCache.expires < Date.now()) {
    const res = await fetch("https://www.googleapis.com/oauth2/v3/certs");
    const body = await res.json();
    const cc = res.headers.get("cache-control") || "";
    const maxAge = (cc.match(/max-age=(\d+)/) || [])[1];
    googleCertsCache = { keys: body.keys || [], expires: Date.now() + (maxAge ? +maxAge * 1000 : 3600000) };
  }
  const jwk = googleCertsCache.keys.find((k) => k.kid === header.kid);
  if (!jwk) return null;
  const key = await crypto.subtle.importKey(
    "jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify(
    "RSASSA-PKCS1-v1_5", key, fromB64url(s), enc.encode(`${h}.${p}`));
  if (!ok) return null;
  if (payload.iss !== "https://accounts.google.com" && payload.iss !== "accounts.google.com") return null;
  if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) return null;
  return payload;
}

// ── Row shaping (D1 INTEGER 0/1 -> JSON booleans where the client casts) ──────

const pubRow = (r) => r && { ...r, is_anonymous: toBool(r.is_anonymous), is_hidden: toBool(r.is_hidden) };
const wbRow = (r) => r && {
  ...r,
  is_private: toBool(r.is_private),
  is_anonymous: toBool(r.is_anonymous),
  is_hidden: toBool(r.is_hidden),
};
const commentRow = (r) => r && { ...r, is_anonymous: toBool(r.is_anonymous) };

// Generic upsert from a whitelist of columns. `skipOnConflict` columns keep
// their stored values on update (counters, created_at).
async function upsert(db, table, cols, row, skipOnConflict = []) {
  const updates = cols
    .filter((c) => c !== "id" && !skipOnConflict.includes(c))
    .map((c) => `${c}=excluded.${c}`)
    .join(", ");
  const sql = `INSERT INTO ${table} (${cols.join(",")}) VALUES (${cols.map(() => "?").join(",")})
    ON CONFLICT(id) DO UPDATE SET ${updates}`;
  await db.prepare(sql).bind(...cols.map((c) => row[c] ?? null)).run();
}
const pick = (obj, cols) => Object.fromEntries(cols.map((c) => [c, obj?.[c] ?? null]));

// Columns per table, in insert order. Mirror tables use the Dart toMap() keys.
const STORY_COLS = ["id", "user_id", "title", "description", "createdAt", "updatedAt", "isLocked", "isDeleted", "themeLock", "coverImage"];
const ENTRY_COLS = ["id", "user_id", "storyId", "title", "content", "createdAt", "updatedAt", "timeSpentSeconds", "moodColor", "headerImage", "headerImageRatio", "images", "isDeleted", "blocks_json", "textAlignment"];
const TODO_COLS = ["id", "user_id", "title", "isCompleted", "createdAt", "deadline", "isArchived", "completedAt"];
const PUBLISHED_COLS = ["id", "user_id", "title", "content", "blocks_json", "is_anonymous", "display_name", "clap_count", "comment_count", "created_at", "updated_at", "header_image", "header_image_ratio", "category", "profile_image_url", "is_hidden"];
const WRITEBACK_COLS = ["id", "origin_entry_id", "inspiration_id", "user_id", "origin_author_id", "title", "content", "blocks_json", "is_private", "is_anonymous", "display_name", "header_image", "header_image_ratio", "category", "clap_count", "reply_count", "created_at", "origin_title", "origin_author", "origin_excerpt", "origin_header_image", "inspiration_author", "inspiration_title", "profile_image_url", "is_hidden"];

function publishedFromWriteback(wb, userId) {
  return {
    id: wb.id, user_id: userId, title: wb.title ?? "", content: wb.content ?? "",
    blocks_json: wb.blocks_json ?? null,
    is_anonymous: wb.is_anonymous ?? 0,
    display_name: wb.display_name ?? null,
    clap_count: 0, comment_count: 0,
    created_at: wb.created_at ?? nowIso(), updated_at: nowIso(),
    header_image: wb.header_image ?? null,
    header_image_ratio: wb.header_image_ratio ?? null,
    category: wb.category ?? null,
    profile_image_url: wb.profile_image_url ?? null,
    is_hidden: wb.is_hidden ?? 0,
  };
}

// ── Request handler ───────────────────────────────────────────────────────────

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const path = url.pathname;
    const seg = path.split("/").filter(Boolean);
    const method = req.method;
    const db = env.DB;

    if (method === "OPTIONS") return new Response(null, { headers: CORS });

    try {
      // ── Health ──
      if (path === "/health" && method === "GET") return json({ ok: true, service: "cadmus-api" });

      // ── Media (public reads from R2) ──
      if (seg[0] === "media" && method === "GET") {
        const key = decodeURIComponent(seg.slice(1).join("/"));
        const obj = await env.BUCKET.get(key);
        if (!obj) return err("Not found", 404);
        return new Response(obj.body, {
          headers: {
            "content-type": obj.httpMetadata?.contentType || "application/octet-stream",
            "cache-control": "public, max-age=86400",
            ...CORS,
          },
        });
      }

      // ── Auth ──
      if (path === "/auth/signup" && method === "POST") {
        const { email, password } = await req.json().catch(() => ({}));
        if (!email || !password || password.length < 6) return err("Email and a password of at least 6 characters are required.");
        const existing = await db.prepare("SELECT id FROM users WHERE email = ?").bind(email.toLowerCase()).first();
        if (existing) return err("An account with this email already exists.", 409);
        const user = { id: newId(), email: email.toLowerCase() };
        await db.prepare("INSERT INTO users (id, email, password_hash, created_at) VALUES (?, ?, ?, ?)")
          .bind(user.id, user.email, await hashPassword(password), nowIso()).run();
        return json({ token: await issueToken(user, env), user });
      }

      if (path === "/auth/signin" && method === "POST") {
        const { email, password } = await req.json().catch(() => ({}));
        const user = await db.prepare("SELECT * FROM users WHERE email = ?").bind((email || "").toLowerCase()).first();
        if (!user || !(await verifyPassword(password || "", user.password_hash))) {
          return err("Invalid email or password.", 401);
        }
        return json({ token: await issueToken(user, env), user: { id: user.id, email: user.email } });
      }

      if (path === "/auth/google" && method === "POST") {
        if (!env.GOOGLE_WEB_CLIENT_ID) return err("Google sign-in is not configured on the server.", 503);
        const { idToken } = await req.json().catch(() => ({}));
        const payload = await verifyGoogleIdToken(idToken);
        if (!payload) return err("Could not verify the Google ID token.", 401);
        if (payload.aud !== env.GOOGLE_WEB_CLIENT_ID) return err("Google ID token audience mismatch.", 401);
        let user = await db.prepare("SELECT * FROM users WHERE google_sub = ?").bind(payload.sub).first()
          || await db.prepare("SELECT * FROM users WHERE email = ?").bind(payload.email.toLowerCase()).first();
        if (!user) {
          user = { id: newId(), email: payload.email.toLowerCase(), google_sub: payload.sub, display_name: payload.name || null };
          await db.prepare("INSERT INTO users (id, email, google_sub, display_name, created_at) VALUES (?, ?, ?, ?, ?)")
            .bind(user.id, user.email, user.google_sub, user.display_name, nowIso()).run();
        } else if (!user.google_sub) {
          await db.prepare("UPDATE users SET google_sub = ? WHERE id = ?").bind(payload.sub, user.id).run();
        }
        return json({ token: await issueToken(user, env), user: { id: user.id, email: user.email } });
      }

      // ── Authenticated routes below ──
      const auth = await requireAuth(req, env);
      const routes = [
        // Local-content mirror
        ["PUT", "stories", "auth"], ["DELETE", "stories/:id", "auth"], ["GET", "stories", "auth"],
        ["PUT", "entries", "auth"], ["GET", "entries", "auth"],
        ["PUT", "todos", "auth"], ["PATCH", "todos/:id/archive", "auth"],
        // Sanctuary
        ["POST", "published", "auth"], ["GET", "published", "public"], ["GET", "published/mine", "auth"],
        ["GET", "published/user/:id", "public"], ["GET", "published/:id", "public"],
        ["DELETE", "published/:id", "auth"], ["POST", "published/visibility", "auth"],
        ["POST", "published/:id/clap", "auth"], ["DELETE", "published/:id/clap", "auth"],
        ["GET", "claps/mine", "auth"],
        ["GET", "published/:id/comments", "public"], ["POST", "published/:id/comments", "auth"],
        ["DELETE", "comments/:id", "auth"],
        ["POST", "published/:id/view", "auth"], ["GET", "views/total", "public"],
        ["GET", "featured", "public"], ["POST", "featured", "auth"],
        // Write-backs / reflections
        ["POST", "writebacks", "auth"], ["PATCH", "writebacks/:id", "auth"], ["DELETE", "writebacks/:id", "auth"],
        ["POST", "writebacks/:id/publish", "auth"],
        ["GET", "writebacks", "public"], ["GET", "writebacks/mine", "auth"],
        ["GET", "writebacks/received", "auth"], ["GET", "writebacks/:id", "public"],
        ["POST", "reflections/:id/clap", "auth"], ["DELETE", "reflections/:id/clap", "auth"],
        ["GET", "reflection-claps/mine", "auth"],
        ["GET", "reflections/:id/replies", "public"], ["POST", "reflections/:id/replies", "auth"],
        // Media + profile
        ["POST", "media/avatar", "auth"], ["POST", "media/share-card", "auth"],
        ["POST", "profile/backfill", "auth"],
      ];
      const match = (pattern) => {
        const ps = pattern.split("/");
        if (ps.length !== seg.length) return null;
        const params = {};
        for (let i = 0; i < ps.length; i++) {
          if (ps[i].startsWith(":")) params[ps[i].slice(1)] = decodeURIComponent(seg[i]);
          else if (ps[i] !== seg[i]) return null;
        }
        return params;
      };
      let route = null, params = null;
      for (const [m, pattern, access] of routes) {
        if (m !== method) continue;
        const p = match(pattern);
        if (p) { route = pattern; params = p; break; }
      }
      if (!route) return err("Not found", 404);
      const needsAuth = routes.find((r) => r[0] === method && r[1] === route)[2] === "auth";
      if (needsAuth && !auth) return err("Not authenticated", 401);
      const uid = auth?.id;
      const key = `${method} ${route}`;

      // ── Mirror: stories ──
      if (key === "PUT stories") {
        const body = await req.json();
        await upsert(db, "stories", STORY_COLS, { ...pick(body, STORY_COLS), user_id: uid });
        return json({ ok: true });
      }
      if (key === "DELETE stories/:id") {
        await db.prepare("UPDATE stories SET isDeleted = 1 WHERE id = ? AND user_id = ?").bind(params.id, uid).run();
        return json({ ok: true });
      }
      if (key === "GET stories") {
        const { results } = await db.prepare("SELECT * FROM stories WHERE user_id = ? AND isDeleted = 0 ORDER BY updatedAt DESC").bind(uid).all();
        return json(results);
      }

      // ── Mirror: entries ──
      if (key === "PUT entries") {
        const body = await req.json();
        if (body.blocksJson !== undefined && body.blocks_json === undefined) body.blocks_json = body.blocksJson;
        await upsert(db, "entries", ENTRY_COLS, { ...pick(body, ENTRY_COLS), user_id: uid });
        return json({ ok: true });
      }
      if (key === "GET entries") {
        const storyId = url.searchParams.get("storyId") || "";
        const { results } = await db.prepare("SELECT * FROM entries WHERE user_id = ? AND storyId = ? AND isDeleted = 0 ORDER BY createdAt DESC").bind(uid, storyId).all();
        return json(results);
      }

      // ── Mirror: todos ──
      if (key === "PUT todos") {
        const body = await req.json();
        await upsert(db, "todos", TODO_COLS, { ...pick(body, TODO_COLS), user_id: uid });
        return json({ ok: true });
      }
      if (key === "PATCH todos/:id/archive") {
        await db.prepare("UPDATE todos SET isArchived = 1 WHERE id = ? AND user_id = ?").bind(params.id, uid).run();
        return json({ ok: true });
      }

      // ── Sanctuary: published entries ──
      if (key === "POST published") {
        const body = await req.json();
        const row = {
          ...pick(body, PUBLISHED_COLS),
          user_id: uid,
          is_anonymous: toInt(body.is_anonymous),
          clap_count: body.clap_count ?? 0,
          comment_count: body.comment_count ?? 0,
          created_at: body.created_at || nowIso(),
          updated_at: nowIso(),
          is_hidden: toInt(body.is_hidden),
        };
        await upsert(db, "published_entries", PUBLISHED_COLS, row, ["clap_count", "comment_count", "created_at", "is_hidden"]);
        return json({ ok: true });
      }
      if (key === "GET published") {
        const page = Math.max(0, parseInt(url.searchParams.get("page") || "0", 10));
        const limit = Math.min(100, Math.max(1, parseInt(url.searchParams.get("limit") || "20", 10)));
        const { results } = await db.prepare("SELECT * FROM published_entries WHERE is_hidden = 0 ORDER BY created_at DESC LIMIT ? OFFSET ?")
          .bind(limit, page * limit).all();
        return json(results.map(pubRow));
      }
      if (key === "GET published/mine") {
        const { results } = await db.prepare("SELECT * FROM published_entries WHERE user_id = ? ORDER BY created_at DESC").bind(uid).all();
        return json(results.map(pubRow));
      }
      if (key === "GET published/user/:id") {
        const limit = Math.min(100, Math.max(1, parseInt(url.searchParams.get("limit") || "12", 10)));
        const { results } = await db.prepare("SELECT * FROM published_entries WHERE user_id = ? AND is_anonymous = 0 ORDER BY created_at DESC LIMIT ?")
          .bind(params.id, limit).all();
        return json(results.map(pubRow));
      }
      if (key === "GET published/:id") {
        const row = await db.prepare("SELECT * FROM published_entries WHERE id = ?").bind(params.id).first();
        if (!row) return err("Not found", 404);
        return json(pubRow(row));
      }
      if (key === "DELETE published/:id") {
        await db.prepare("DELETE FROM published_entries WHERE id = ? AND user_id = ?").bind(params.id, uid).run();
        return json({ ok: true });
      }
      if (key === "POST published/visibility") {
        const { visible } = await req.json().catch(() => ({}));
        const hidden = visible ? 0 : 1;
        await db.prepare("UPDATE published_entries SET is_hidden = ? WHERE user_id = ?").bind(hidden, uid).run();
        await db.prepare("UPDATE write_backs SET is_hidden = ? WHERE user_id = ?").bind(hidden, uid).run();
        return json({ ok: true });
      }

      // ── Claps ──
      if (key === "POST published/:id/clap") {
        const r = await db.prepare("INSERT OR IGNORE INTO community_claps (entry_id, user_id, created_at) VALUES (?, ?, ?)")
          .bind(params.id, uid, nowIso()).run();
        if (r.meta.changes > 0) {
          await db.prepare("UPDATE published_entries SET clap_count = clap_count + 1 WHERE id = ?").bind(params.id).run();
        }
        return json({ ok: true });
      }
      if (key === "DELETE published/:id/clap") {
        const r = await db.prepare("DELETE FROM community_claps WHERE entry_id = ? AND user_id = ?").bind(params.id, uid).run();
        if (r.meta.changes > 0) {
          await db.prepare("UPDATE published_entries SET clap_count = MAX(clap_count - 1, 0) WHERE id = ?").bind(params.id).run();
        }
        return json({ ok: true });
      }
      if (key === "GET claps/mine") {
        const ids = (url.searchParams.get("ids") || "").split(",").filter(Boolean);
        if (!ids.length) return json({ ids: [] });
        const marks = ids.map(() => "?").join(",");
        const { results } = await db.prepare(`SELECT entry_id FROM community_claps WHERE user_id = ? AND entry_id IN (${marks})`)
          .bind(uid, ...ids).all();
        return json({ ids: results.map((r) => r.entry_id) });
      }
      if (key === "POST reflections/:id/clap") {
        const r = await db.prepare("INSERT OR IGNORE INTO reflection_claps (reflection_id, user_id, created_at) VALUES (?, ?, ?)")
          .bind(params.id, uid, nowIso()).run();
        if (r.meta.changes > 0) {
          await db.prepare("UPDATE write_backs SET clap_count = clap_count + 1 WHERE id = ?").bind(params.id).run();
        }
        return json({ ok: true });
      }
      if (key === "DELETE reflections/:id/clap") {
        const r = await db.prepare("DELETE FROM reflection_claps WHERE reflection_id = ? AND user_id = ?").bind(params.id, uid).run();
        if (r.meta.changes > 0) {
          await db.prepare("UPDATE write_backs SET clap_count = MAX(clap_count - 1, 0) WHERE id = ?").bind(params.id).run();
        }
        return json({ ok: true });
      }
      if (key === "GET reflection-claps/mine") {
        const ids = (url.searchParams.get("ids") || "").split(",").filter(Boolean);
        if (!ids.length) return json({ ids: [] });
        const marks = ids.map(() => "?").join(",");
        const { results } = await db.prepare(`SELECT reflection_id FROM reflection_claps WHERE user_id = ? AND reflection_id IN (${marks})`)
          .bind(uid, ...ids).all();
        return json({ ids: results.map((r) => r.reflection_id) });
      }

      // ── Comments ──
      if (key === "GET published/:id/comments") {
        const { results } = await db.prepare("SELECT * FROM community_comments WHERE entry_id = ? ORDER BY created_at ASC").bind(params.id).all();
        return json(results.map(commentRow));
      }
      if (key === "POST published/:id/comments") {
        const body = await req.json().catch(() => ({}));
        const row = {
          id: newId(), entry_id: params.id, user_id: uid,
          display_name: body.is_anonymous ? null : (body.display_name ?? null),
          body: body.body ?? "", is_anonymous: toInt(body.is_anonymous),
          created_at: nowIso(),
          profile_image_url: body.is_anonymous ? null : (body.profile_image_url ?? null),
        };
        await db.prepare(`INSERT INTO community_comments (${Object.keys(row).join(",")}) VALUES (${Object.keys(row).map(() => "?").join(",")})`)
          .bind(...Object.values(row)).run();
        await db.prepare("UPDATE published_entries SET comment_count = comment_count + 1 WHERE id = ?").bind(params.id).run();
        return json({ ok: true });
      }
      if (key === "DELETE comments/:id") {
        await db.prepare("DELETE FROM community_comments WHERE id = ? AND user_id = ?").bind(params.id, uid).run();
        return json({ ok: true });
      }

      // ── Views + featured ──
      if (key === "POST published/:id/view") {
        await db.prepare("INSERT OR IGNORE INTO community_views (entry_id, user_id, viewed_at) VALUES (?, ?, ?)")
          .bind(params.id, uid, nowIso()).run();
        return json({ ok: true });
      }
      if (key === "GET views/total") {
        const userId = url.searchParams.get("userId") || "";
        const row = await db.prepare(
          "SELECT COUNT(*) AS total FROM community_views v JOIN published_entries p ON p.id = v.entry_id WHERE p.user_id = ?")
          .bind(userId).first();
        return json({ total: row?.total ?? 0 });
      }
      if (key === "GET featured") {
        const row = await db.prepare("SELECT * FROM featured_entries WHERE featured_until > ? ORDER BY created_at DESC LIMIT 1")
          .bind(nowIso()).first();
        return json(row || null);
      }
      if (key === "POST featured") {
        const body = await req.json().catch(() => ({}));
        const until = new Date(Date.now() + (body.durationSeconds ?? 86400) * 1000).toISOString();
        await db.prepare("INSERT INTO featured_entries (entry_id, featured_until, created_at) VALUES (?, ?, ?)")
          .bind(body.entryId, until, nowIso()).run();
        return json({ ok: true });
      }

      // ── Write-backs / reflections ──
      if (key === "POST writebacks") {
        const body = await req.json();
        const row = {
          ...pick(body, WRITEBACK_COLS),
          user_id: uid,
          is_private: body.is_private === undefined ? 1 : toInt(body.is_private),
          is_anonymous: toInt(body.is_anonymous),
          is_hidden: toInt(body.is_hidden),
          clap_count: body.clap_count ?? 0,
          reply_count: body.reply_count ?? 0,
          created_at: body.created_at || nowIso(),
        };
        await upsert(db, "write_backs", WRITEBACK_COLS, row, ["clap_count", "reply_count", "created_at"]);
        if (!toBool(row.is_private)) {
          await upsert(db, "published_entries", PUBLISHED_COLS, publishedFromWriteback(row, uid), ["clap_count", "comment_count", "created_at", "is_hidden"]);
        }
        return json({ ok: true });
      }
      if (key === "PATCH writebacks/:id") {
        const body = await req.json().catch(() => ({}));
        const allowed = WRITEBACK_COLS.filter((c) => c !== "id" && c !== "user_id" && c in body);
        if (allowed.length) {
          const sets = allowed.map((c) => `${c} = ?`).join(", ");
          await db.prepare(`UPDATE write_backs SET ${sets} WHERE id = ? AND user_id = ?`)
            .bind(...allowed.map((c) => (["is_private", "is_anonymous", "is_hidden"].includes(c) ? toInt(body[c]) : body[c])), params.id, uid).run();
        }
        return json({ ok: true });
      }
      if (key === "DELETE writebacks/:id") {
        await db.prepare("DELETE FROM write_backs WHERE id = ? AND user_id = ?").bind(params.id, uid).run();
        return json({ ok: true });
      }
      if (key === "POST writebacks/:id/publish") {
        await db.prepare("UPDATE write_backs SET is_private = 0 WHERE id = ? AND user_id = ?").bind(params.id, uid).run();
        const wb = await db.prepare("SELECT * FROM write_backs WHERE id = ? AND user_id = ?").bind(params.id, uid).first();
        if (wb) {
          await upsert(db, "published_entries", PUBLISHED_COLS, publishedFromWriteback(wb, uid), ["clap_count", "comment_count", "created_at", "is_hidden"]);
        }
        return json({ ok: true });
      }
      if (key === "GET writebacks") {
        const originId = url.searchParams.get("originEntryId") || "";
        const { results } = await db.prepare("SELECT * FROM write_backs WHERE origin_entry_id = ? AND is_private = 0 AND is_hidden = 0 ORDER BY created_at DESC")
          .bind(originId).all();
        return json(results.map(wbRow));
      }
      if (key === "GET writebacks/mine") {
        const { results } = await db.prepare("SELECT * FROM write_backs WHERE user_id = ? ORDER BY created_at DESC").bind(uid).all();
        return json(results.map(wbRow));
      }
      if (key === "GET writebacks/received") {
        const entries = await db.prepare("SELECT id FROM published_entries WHERE user_id = ?").bind(uid).all();
        const mine = await db.prepare("SELECT id FROM write_backs WHERE user_id = ?").bind(uid).all();
        const entryIds = entries.results.map((r) => r.id);
        const wbIds = mine.results.map((r) => r.id);
        const out = [], seen = new Set();
        const collect = async (sql, bindVals, reason) => {
          const { results } = await db.prepare(sql).bind(...bindVals).all();
          for (const r of results) {
            if (!seen.has(r.id)) { seen.add(r.id); out.push({ ...wbRow(r), _received_reason: reason }); }
          }
        };
        if (entryIds.length) {
          await collect(`SELECT * FROM write_backs WHERE origin_entry_id IN (${entryIds.map(() => "?").join(",")}) ORDER BY created_at DESC`, entryIds, "entry");
        }
        if (wbIds.length) {
          await collect(`SELECT * FROM write_backs WHERE inspiration_id IN (${wbIds.map(() => "?").join(",")}) ORDER BY created_at DESC`, wbIds, "reflection");
        }
        out.sort((a, b) => (a.created_at < b.created_at ? 1 : -1));
        return json(out);
      }
      if (key === "GET writebacks/:id") {
        const row = await db.prepare("SELECT * FROM write_backs WHERE id = ?").bind(params.id).first();
        if (!row) return err("Not found", 404);
        if (toBool(row.is_private) && row.user_id !== uid) return err("Not found", 404);
        return json(wbRow(row));
      }

      // ── Reflection replies ──
      if (key === "GET reflections/:id/replies") {
        const { results } = await db.prepare("SELECT * FROM reflection_replies WHERE reflection_id = ? ORDER BY created_at ASC").bind(params.id).all();
        return json(results.map(commentRow));
      }
      if (key === "POST reflections/:id/replies") {
        const body = await req.json().catch(() => ({}));
        const row = {
          id: newId(), reflection_id: params.id, user_id: uid,
          body: body.body ?? "", is_anonymous: toInt(body.is_anonymous),
          display_name: body.is_anonymous ? null : (body.display_name ?? null),
          created_at: nowIso(),
          profile_image_url: body.is_anonymous ? null : (body.profile_image_url ?? null),
        };
        await db.prepare(`INSERT INTO reflection_replies (${Object.keys(row).join(",")}) VALUES (${Object.keys(row).map(() => "?").join(",")})`)
          .bind(...Object.values(row)).run();
        await db.prepare("UPDATE write_backs SET reply_count = reply_count + 1 WHERE id = ?").bind(params.id).run();
        return json({ ok: true });
      }

      // ── Media uploads + profile backfill ──
      if (key === "POST media/avatar") {
        const bytes = await req.arrayBuffer();
        const key = `avatars/${uid}.png`;
        await env.BUCKET.put(key, bytes, { httpMetadata: { contentType: "image/png" } });
        return json({ url: `${url.origin}/media/${key}` });
      }
      if (key === "POST media/share-card") {
        const entryId = url.searchParams.get("entryId") || "share";
        const bytes = await req.arrayBuffer();
        const key = `share-cards/${entryId}_${Date.now()}.png`;
        await env.BUCKET.put(key, bytes, { httpMetadata: { contentType: "image/png" } });
        return json({ url: `${url.origin}/media/${key}` });
      }
      if (key === "POST profile/backfill") {
        const { url: avatarUrl } = await req.json().catch(() => ({}));
        if (avatarUrl) {
          for (const table of ["published_entries", "write_backs", "community_comments", "reflection_replies"]) {
            await db.prepare(`UPDATE ${table} SET profile_image_url = ? WHERE user_id = ? AND is_anonymous = 0`)
              .bind(avatarUrl, uid).run();
          }
        }
        return json({ ok: true });
      }

      return err("Not found", 404);
    } catch (e) {
      return err(`Server error: ${e.message}`, 500);
    }
  },
};
