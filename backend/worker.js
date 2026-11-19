// MicroSlide server for Cloudflare Workers (free, always on, HTTPS, no PC needed).
//
//  1) AI analysis      POST /analyze          (APP_TOKEN optional; rate-limited per IP)
//  2) Online library   PUT    /slides/<id>    upload   (needs UPLOAD_PASSWORD)
//                      GET    /slides/<id>    download (open to anyone with the app)
//                      DELETE /slides/<id>    remove   (needs UPLOAD_PASSWORD)
//
// Setup (Cloudflare dashboard):
//  - Paste this file into your Worker and Deploy.
//  - Settings -> Variables and Secrets (type Secret):
//        GEMINI_API_KEY, APP_TOKEN, UPLOAD_PASSWORD
//  - Storage & databases -> KV -> Create namespace "slides", then on the Worker:
//        Settings -> Bindings -> Add -> KV namespace -> Variable name: SLIDES
//  - Deploy again.

const DEFAULT_MODEL = 'gemini-3.1-flash-lite';

const MAX_IMAGE_B64 = 6_000_000; // ~4.5 MB of image per slide (library)
const MAX_AI_IMAGE_B64 = 1_500_000; // ~1.1 MB per AI analysis (the app sends far less)

// Image IDs created by the app: MS- + 5 + 5 random characters from a 31-symbol
// alphabet (no 0/O, 1/I/L). Uploads must use this format, so every ID in the
// library comes from the app's generator and cannot be a hand-typed duplicate.
const ID_FORMAT = /^MS-[2-9A-HJKMNP-Z]{5}-[2-9A-HJKMNP-Z]{5}$/;
const MAX_BODY_BYTES = 8 * 1024 * 1024;
const META_FIELDS = [
  'system_name',
  'organ_name',
  'structure',
  'description',
  'diagnosis',
  'lecture',
  'magnification',
];

const SYSTEM = `You are a histology and pathology teaching assistant inside a study app for medical students and residents.
You are shown one microscope slide photo. Identify the tissue and structures and suggest the most likely diagnosis if it is a pathology slide.
You are a study aid, not a diagnostic device: be honest about uncertainty, and lower the confidence if the image is blurry, poorly lit, or ambiguous.
Write ALL text values in Arabic (you may keep standard medical terms in English in parentheses after the Arabic term, e.g. "التهاب الزائدة الدودية (Appendicitis)"). Keep the JSON keys and the "confidence" value (low | moderate | high) in English.
Reply with ONLY one JSON object, no markdown, in exactly this shape:
{
  "tissue": "tissue / organ identified",
  "structures": ["microscopic structures visible"],
  "suggested_diagnosis": "most likely diagnosis, or empty string for normal histology",
  "confidence": "low | moderate | high",
  "student": {
    "summary": "2-3 simple sentences",
    "key_points": ["short high-yield points"],
    "exam_points": ["what examiners commonly ask about this slide"]
  },
  "resident": {
    "microscopic_features": ["detailed diagnostic features"],
    "differentials": [{"name": "", "distinguishing": "how to tell it apart"}],
    "complications": ["..."],
    "severity": "clinical significance, grading/prognosis where relevant"
  }
}`;

const JSON_HEADERS = { 'Content-Type': 'application/json; charset=utf-8' };

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: JSON_HEADERS });

/** Constant-time string comparison (avoids leaking how many characters match). */
function safeEqual(a, b) {
  const enc = new TextEncoder();
  const x = enc.encode(String(a));
  const y = enc.encode(String(b));
  let diff = x.length ^ y.length;
  const n = Math.max(x.length, y.length);
  for (let i = 0; i < n; i++) diff |= (x[i] || 0) ^ (y[i] || 0);
  return diff === 0;
}

function hintFrom(ctx = {}) {
  return (
    [
      ctx.system && `System: ${ctx.system}`,
      ctx.organ && `Organ: ${ctx.organ}`,
      ctx.structure && `Structure: ${ctx.structure}`,
      ctx.magnification && `Magnification: ${ctx.magnification}`,
      ctx.user_diagnosis && `Student's own label (may be wrong): ${ctx.user_diagnosis}`,
    ]
      .filter(Boolean)
      .join('\n') || 'No extra context provided.'
  );
}

function extractJson(text) {
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end <= start) throw new Error('model returned no JSON');
  return JSON.parse(text.slice(start, end + 1));
}

// ------------------------------------------------------------------ analyze

// Best-effort per-IP limiter kept in the isolate's memory. It is per Cloudflare
// location and resets when the isolate is recycled, so it only stops casual
// abuse (a script hammering your free Gemini quota), not a determined attacker.
const AI_WINDOW_MS = 10 * 60 * 1000;
const hits = new Map();

function rateLimited(ip, limit) {
  const now = Date.now();
  if (hits.size > 5000) {
    for (const [k, arr] of hits) {
      if (!arr.length || now - arr[arr.length - 1] > AI_WINDOW_MS) hits.delete(k);
    }
    if (hits.size > 5000) hits.clear();
  }
  const recent = (hits.get(ip) || []).filter((t) => now - t < AI_WINDOW_MS);
  if (recent.length >= limit) {
    hits.set(ip, recent);
    return true;
  }
  recent.push(now);
  hits.set(ip, recent);
  return false;
}

async function handleAnalyze(request, env) {
  if (!env.GEMINI_API_KEY) return json({ error: 'GEMINI_API_KEY is not set' }, 500);
  // APP_TOKEN is optional: leave it unset so the app works with no setup.
  if (env.APP_TOKEN && request.headers.get('Authorization') !== `Bearer ${env.APP_TOKEN}`) {
    return json({ error: 'unauthorized' }, 401);
  }

  const limit = Number(env.AI_LIMIT_PER_10_MIN) || 10; // analyses per IP per 10 min
  const ip = request.headers.get('CF-Connecting-IP') || 'unknown';
  if (rateLimited(ip, limit)) return json({ error: 'rate limited' }, 429);

  let body;
  try {
    body = await request.json();
  } catch {
    return json({ error: 'invalid JSON' }, 400);
  }
  if (!body.image_base64) return json({ error: 'image_base64 is required' }, 400);
  if (typeof body.image_base64 !== 'string' || body.image_base64.length > MAX_AI_IMAGE_B64) {
    return json({ error: 'image too large' }, 413);
  }

  const model = env.GEMINI_MODEL || DEFAULT_MODEL;
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
    model
  )}:generateContent`;

  let r;
  try {
    r = await fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-goog-api-key': env.GEMINI_API_KEY },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: SYSTEM }] },
        contents: [
          {
            role: 'user',
            parts: [
              {
                inline_data: {
                  mime_type: body.media_type || 'image/jpeg',
                  data: body.image_base64,
                },
              },
              { text: hintFrom(body.context) },
            ],
          },
        ],
        generationConfig: {
          responseMimeType: 'application/json',
          maxOutputTokens: 4000,
          temperature: 0.3,
        },
      }),
    });
  } catch (e) {
    return json({ error: 'could not reach Gemini' }, 502);
  }

  if (!r.ok) {
    // 429 = free quota used up; the app shows a friendly message for it.
    const detail = (await r.text()).slice(0, 300);
    return json({ error: 'upstream error', status: r.status, detail }, r.status === 429 ? 429 : 502);
  }

  try {
    const data = await r.json();
    const parts = data.candidates?.[0]?.content?.parts || [];
    const text = parts.map((p) => p.text || '').join('');
    if (!text) {
      const why = data.promptFeedback?.blockReason || data.candidates?.[0]?.finishReason;
      return json({ error: `empty model reply${why ? ` (${why})` : ''}` }, 502);
    }
    return json(extractJson(text));
  } catch (e) {
    return json({ error: 'model returned invalid JSON' }, 502);
  }
}

// ------------------------------------------------------------------- slides

/** KV key for an Image ID (case-insensitive), or null if the ID is not acceptable. */
function keyFor(id) {
  const clean = String(id).trim();
  if (!clean || clean.length > 100) return null;
  // eslint-disable-next-line no-control-regex
  if (/[\u0000-\u001f\u007f]/.test(clean)) return null;
  return `slide:${clean.toLowerCase()}`;
}

function cleanMeta(m = {}) {
  const out = {};
  for (const f of META_FIELDS) {
    out[f] = typeof m[f] === 'string' ? m[f].slice(0, 3000) : '';
  }
  const light = Number(m.lighting_level);
  out.lighting_level = Number.isFinite(light) ? Math.min(100, Math.max(0, Math.round(light))) : 50;
  return out;
}

async function readJsonBody(request) {
  const len = Number(request.headers.get('content-length') || 0);
  if (len > MAX_BODY_BYTES) return { error: json({ error: 'payload too large' }, 413) };
  try {
    return { body: await request.json() };
  } catch {
    return { error: json({ error: 'invalid JSON' }, 400) };
  }
}

function passwordOk(env, given) {
  if (!env.UPLOAD_PASSWORD) return false;
  return typeof given === 'string' && safeEqual(given, env.UPLOAD_PASSWORD);
}

async function handleSlides(request, env, parts) {
  if (!env.SLIDES) {
    return json({ error: 'KV binding SLIDES is not set on the Worker' }, 500);
  }
  if (parts.length !== 2) return json({ error: 'not found' }, 404);

  let id;
  try {
    id = decodeURIComponent(parts[1]);
  } catch {
    return json({ error: 'bad id' }, 400);
  }
  const key = keyFor(id);
  if (!key) return json({ error: 'invalid image id' }, 400);

  // ---- download: open to everyone who has the app
  if (request.method === 'GET') {
    const stored = await env.SLIDES.get(key);
    if (stored === null) return json({ error: 'not found' }, 404);
    return new Response(stored, { headers: { ...JSON_HEADERS, 'Cache-Control': 'no-store' } });
  }

  if (request.method !== 'PUT' && request.method !== 'DELETE') {
    return json({ error: 'method not allowed' }, 405);
  }
  if (!env.UPLOAD_PASSWORD) return json({ error: 'UPLOAD_PASSWORD is not set' }, 500);

  const { body, error } = await readJsonBody(request);
  if (error) return error;
  if (!passwordOk(env, body.password)) return json({ error: 'wrong password' }, 401);

  // ---- delete
  if (request.method === 'DELETE') {
    await env.SLIDES.delete(key);
    return json({ ok: true });
  }

  // ---- upload
  if (!ID_FORMAT.test(String(id).trim().toUpperCase())) {
    return json({ error: 'invalid id format' }, 400);
  }
  const img = body.image_base64;
  if (typeof img !== 'string' || img.length < 100) {
    return json({ error: 'image_base64 is required' }, 400);
  }
  if (img.length > MAX_IMAGE_B64) return json({ error: 'image too large' }, 413);
  // Only JPEG ("/9j/") or PNG ("iVBOR") data is accepted.
  if (!img.startsWith('/9j/') && !img.startsWith('iVBOR')) {
    return json({ error: 'image must be JPEG or PNG' }, 400);
  }

  if (!body.overwrite) {
    const existing = await env.SLIDES.get(key);
    if (existing !== null) return json({ error: 'exists' }, 409);
  }

  await env.SLIDES.put(
    key,
    JSON.stringify({
      v: 1,
      image_id: String(id).trim(),
      media_type: img.startsWith('iVBOR') ? 'image/png' : 'image/jpeg',
      image_base64: img,
      meta: cleanMeta(body.meta),
      uploaded_at: new Date().toISOString(),
    })
  );
  return json({ ok: true });
}

// ------------------------------------------------------------------- router

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const parts = url.pathname.split('/').filter(Boolean);

    if (parts[0] === 'slides') return handleSlides(request, env, parts);

    if (request.method === 'GET') {
      return json({ ok: true, provider: 'gemini', library: Boolean(env.SLIDES) });
    }
    if (request.method !== 'POST') return json({ error: 'POST only' }, 405);
    return handleAnalyze(request, env);
  },
};
