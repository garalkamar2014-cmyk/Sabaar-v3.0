// Sabaar backend: runs free on Cloudflare Workers.
//  1) /ai/chat and /ai/transcribe  -> your Groq key stays here, never inside the app. Each signed-in user gets a daily allowance.
//  2) /share/:token (PUT, DELETE) and /c/:token (GET) -> the live client page.
//
// Bindings and settings (see SETUP.md):
//   KV namespace   SABAAR            (storage)
//   Secret         GROQ_API_KEY      (your key from console.groq.com)
//   Variable       GOOGLE_CLIENT_ID  (the WEB client id from Google Cloud)
//   Variable       DAILY_LIMIT       (optional, AI requests per user per day, default 40)

const GROQ = 'https://api.groq.com/openai/v1';
const MODELS = ['openai/gpt-oss-120b', 'openai/gpt-oss-20b', 'whisper-large-v3', 'whisper-large-v3-turbo'];
const TOKEN_RE = /^[a-z0-9]{20,48}$/;
const MAX_HTML = 250 * 1024;

const json = (o, status = 200) =>
  new Response(JSON.stringify(o), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });

async function sha256(text) {
  const b = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
}

const seen = new Map(); // id token -> { user, exp } kept for a few minutes inside one worker instance

async function authUser(req, env) {
  const h = req.headers.get('authorization') || '';
  const tok = h.startsWith('Bearer ') ? h.slice(7).trim() : '';
  if (!tok) return null;
  const hit = seen.get(tok);
  if (hit && hit.exp > Date.now()) return hit.user;
  const r = await fetch('https://oauth2.googleapis.com/tokeninfo?id_token=' + encodeURIComponent(tok));
  if (!r.ok) return null;
  const j = await r.json();
  if (env.GOOGLE_CLIENT_ID && j.aud !== env.GOOGLE_CLIENT_ID) return null;
  if (!j.sub || Number(j.exp) * 1000 < Date.now()) return null;
  const user = { sub: j.sub, email: j.email || '', name: j.name || '' };
  seen.set(tok, { user, exp: Math.min(Number(j.exp) * 1000, Date.now() + 5 * 60 * 1000) });
  if (seen.size > 500) seen.clear();
  return user;
}

async function useAllowance(env, user) {
  const limit = Number(env.DAILY_LIMIT || 40);
  const day = new Date().toISOString().slice(0, 10);
  const key = `q:${user.sub}:${day}`;
  const used = Number((await env.SABAAR.get(key)) || 0);
  if (used >= limit) return { ok: false, limit };
  await env.SABAAR.put(key, String(used + 1), { expirationTtl: 60 * 60 * 30 });
  return { ok: true, left: limit - used - 1, limit };
}

async function aiChat(req, env, user) {
  const a = await useAllowance(env, user);
  if (!a.ok) return json({ error: 'daily_limit', limit: a.limit }, 429);
  let body;
  try {
    body = await req.json();
  } catch (_) {
    return json({ error: 'bad_json' }, 400);
  }
  if (!MODELS.includes(body.model)) body.model = MODELS[0];
  body.max_completion_tokens = Math.min(Number(body.max_completion_tokens || 2500), 5000);
  delete body.max_tokens;
  body.stream = false;
  const r = await fetch(GROQ + '/chat/completions', {
    method: 'POST',
    headers: { authorization: 'Bearer ' + env.GROQ_API_KEY, 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
  return new Response(r.body, { status: r.status, headers: { 'content-type': 'application/json; charset=utf-8', 'x-left': String(a.left) } });
}

async function aiTranscribe(req, env, user) {
  const a = await useAllowance(env, user);
  if (!a.ok) return json({ error: 'daily_limit', limit: a.limit }, 429);
  const ct = req.headers.get('content-type') || '';
  if (!ct.startsWith('multipart/form-data')) return json({ error: 'bad_type' }, 400);
  const len = Number(req.headers.get('content-length') || 0);
  if (len > 8 * 1024 * 1024) return json({ error: 'too_big' }, 413);
  const r = await fetch(GROQ + '/audio/transcriptions', {
    method: 'POST',
    headers: { authorization: 'Bearer ' + env.GROQ_API_KEY, 'content-type': ct },
    body: req.body,
  });
  return new Response(r.body, { status: r.status, headers: { 'content-type': 'application/json; charset=utf-8', 'x-left': String(a.left) } });
}

async function shareWrite(req, env, user, token) {
  if (!TOKEN_RE.test(token)) return json({ error: 'bad_token' }, 400);
  const key = req.headers.get('x-edit-key') || '';
  if (key.length < 16) return json({ error: 'bad_key' }, 400);
  const kh = await sha256(key);
  const old = await env.SABAAR.get('p:' + token, 'json');
  if (old && old.kh !== kh) return json({ error: 'forbidden' }, 403);
  if (req.method === 'DELETE') {
    await env.SABAAR.delete('p:' + token);
    return json({ ok: true });
  }
  const html = await req.text();
  if (html.length > MAX_HTML) return json({ error: 'too_big' }, 413);
  if (!old) {
    // a user can keep at most 30 live pages
    const idxKey = 'u:' + user.sub;
    const idx = (await env.SABAAR.get(idxKey, 'json')) || [];
    if (idx.length >= 30) return json({ error: 'too_many' }, 429);
    idx.push(token);
    await env.SABAAR.put(idxKey, JSON.stringify(idx));
  }
  await env.SABAAR.put('p:' + token, JSON.stringify({ kh, html, at: Date.now() }));
  return json({ ok: true });
}

function pageNotFound() {
  return new Response(
    '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><body style="font-family:system-ui;background:#0e0e10;color:#f2f2f0;display:grid;place-items:center;height:100vh;margin:0"><p style="opacity:.7">This page is not available any more.</p>',
    { status: 404, headers: { 'content-type': 'text/html; charset=utf-8' } },
  );
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const path = url.pathname;

    if (req.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET,POST,PUT,DELETE' } });
    }

    // the live client page
    if (req.method === 'GET' && path.startsWith('/c/')) {
      const token = path.slice(3);
      if (!TOKEN_RE.test(token)) return pageNotFound();
      const rec = await env.SABAAR.get('p:' + token, 'json');
      if (!rec) return pageNotFound();
      return new Response(rec.html, {
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'cache-control': 'no-store',
          'x-robots-tag': 'noindex, nofollow',
          'x-frame-options': 'DENY',
          'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; img-src data: https:; base-uri 'none'; form-action 'none'",
        },
      });
    }

    if (path === '/' || path === '/health') return json({ ok: true, app: 'sabaar' });

    const user = await authUser(req, env);
    if (!user) return json({ error: 'unauthorized' }, 401);

    if (req.method === 'POST' && path === '/ai/chat') return aiChat(req, env, user);
    if (req.method === 'POST' && path === '/ai/transcribe') return aiTranscribe(req, env, user);
    if ((req.method === 'PUT' || req.method === 'DELETE') && path.startsWith('/share/')) return shareWrite(req, env, user, path.slice(7));
    if (req.method === 'GET' && path === '/me') {
      const day = new Date().toISOString().slice(0, 10);
      const used = Number((await env.SABAAR.get(`q:${user.sub}:${day}`)) || 0);
      const limit = Number(env.DAILY_LIMIT || 40);
      return json({ email: user.email, used, limit });
    }
    return json({ error: 'not_found' }, 404);
  },
};
