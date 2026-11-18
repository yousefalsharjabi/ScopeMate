// Minimal AI proxy for MicroSlide. Keeps the Anthropic API key on the server.
//
//   ANTHROPIC_API_KEY=sk-... APP_TOKEN=choose-a-secret node server.js
//
// Node 18+ (uses global fetch). Put it behind HTTPS before using it outside
// your own network.

const http = require('http');

const API_KEY = process.env.ANTHROPIC_API_KEY;
const MODEL = process.env.CLAUDE_MODEL || 'claude-sonnet-5-5';
const APP_TOKEN = process.env.APP_TOKEN || '';
const PORT = process.env.PORT || 8787;
const MAX_BODY = 15 * 1024 * 1024;

if (!API_KEY) {
  console.error('Set ANTHROPIC_API_KEY first.');
  process.exit(1);
}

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

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) {
        reject(new Error('payload too large'));
        req.destroy();
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function extractJson(text) {
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start < 0 || end <= start) throw new Error('model returned no JSON');
  return JSON.parse(text.slice(start, end + 1));
}

function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(obj));
}

http
  .createServer(async (req, res) => {
    if (req.method !== 'POST') return send(res, 405, { error: 'POST only' });
    if (APP_TOKEN && req.headers.authorization !== `Bearer ${APP_TOKEN}`) {
      return send(res, 401, { error: 'unauthorized' });
    }
    try {
      const body = JSON.parse(await readBody(req));
      const ctx = body.context || {};
      const hint = [
        ctx.system && `System: ${ctx.system}`,
        ctx.organ && `Organ: ${ctx.organ}`,
        ctx.structure && `Structure: ${ctx.structure}`,
        ctx.magnification && `Magnification: ${ctx.magnification}`,
        ctx.user_diagnosis && `Student's own label (may be wrong): ${ctx.user_diagnosis}`,
      ]
        .filter(Boolean)
        .join('\n');

      const r = await fetch('https://api.anthropic.com/v1/messages', {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-api-key': API_KEY,
          'anthropic-version': '2023-06-01',
        },
        body: JSON.stringify({
          model: MODEL,
          max_tokens: 2000,
          system: SYSTEM,
          messages: [
            {
              role: 'user',
              content: [
                {
                  type: 'image',
                  source: {
                    type: 'base64',
                    media_type: body.media_type || 'image/jpeg',
                    data: body.image_base64,
                  },
                },
                { type: 'text', text: hint || 'No extra context provided.' },
              ],
            },
          ],
        }),
      });

      if (!r.ok) {
        console.error('Anthropic API error', r.status, await r.text());
        return send(res, 502, { error: 'upstream error' });
      }
      const data = await r.json();
      const text = (data.content || []).map((b) => b.text || '').join('');
      send(res, 200, extractJson(text));
    } catch (e) {
      console.error(e);
      send(res, 500, { error: String(e.message || e) });
    }
  })
  .listen(PORT, () => console.log(`MicroSlide AI proxy on :${PORT}`));
