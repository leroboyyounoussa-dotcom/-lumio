// Lumio : stockage et diffusion des videos (Cloudflare R2).
//   GET/HEAD /v/<id-utilisateur>/<fichier>  lecture publique (avec Range, pour le streaming)
//   PUT      /v/<id-utilisateur>/<fichier>  envoi : utilisateur Lumio connecte, non suspendu, dossier a son nom
//   DELETE   /v/<id-utilisateur>/<fichier>  suppression : proprietaire ou administrateur
// Liaison R2 : BUCKET. Variables : SUPABASE_URL, SUPABASE_KEY (cle publique "publishable").

const MAX_BYTES = 90 * 1024 * 1024; // limite d'une requete sur Workers : ~100 Mo
const USER_QUOTA = 2 * 1024 * 1024 * 1024; // 2 Go par utilisateur
const TYPES = { mp4: 'video/mp4', mov: 'video/quicktime', webm: 'video/webm' };
const PATH = /^\/v\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\/([A-Za-z0-9._-]{1,100})$/;

const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-methods': 'GET,HEAD,PUT,DELETE,OPTIONS',
  'access-control-allow-headers': 'authorization,content-type,range',
  'access-control-expose-headers': 'content-range,accept-ranges,content-length',
};

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: { 'content-type': 'application/json', ...CORS },
  });

// Verifie le jeton aupres de Supabase et retourne l'utilisateur.
async function supabaseUser(request, env) {
  const auth = request.headers.get('authorization') || '';
  if (!auth.startsWith('Bearer ')) return null;
  const res = await fetch(`${env.SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: env.SUPABASE_KEY, authorization: auth },
  });
  if (!res.ok) return null;
  const u = await res.json();
  return u && u.id ? { id: u.id, auth } : null;
}

// Appelle une fonction booleenne de la base (is_active, is_admin) avec les droits de l'utilisateur.
async function rpcBool(env, auth, fn) {
  const res = await fetch(`${env.SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: 'POST',
    headers: { apikey: env.SUPABASE_KEY, authorization: auth, 'content-type': 'application/json' },
    body: '{}',
  });
  if (!res.ok) return false;
  return (await res.json()) === true;
}

function parseRange(header, size) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(header || '');
  if (!m || (m[1] === '' && m[2] === '')) return null;
  let start;
  let end;
  if (m[1] === '') {
    start = Math.max(size - parseInt(m[2], 10), 0);
    end = size - 1;
  } else {
    start = parseInt(m[1], 10);
    end = m[2] === '' ? size - 1 : Math.min(parseInt(m[2], 10), size - 1);
  }
  if (start > end || start >= size) return 'invalid';
  return { start, end };
}

async function serve(request, env, key, file) {
  const head = await env.BUCKET.head(key);
  if (!head) return json({ error: 'Introuvable' }, 404);
  const ext = file.split('.').pop().toLowerCase();
  const headers = new Headers(CORS);
  headers.set('content-type', (head.httpMetadata && head.httpMetadata.contentType) || TYPES[ext] || 'application/octet-stream');
  headers.set('etag', head.httpEtag);
  headers.set('accept-ranges', 'bytes');
  headers.set('cache-control', 'public, max-age=31536000, immutable');

  if (request.method === 'HEAD') {
    headers.set('content-length', String(head.size));
    return new Response(null, { status: 200, headers });
  }

  const range = parseRange(request.headers.get('range'), head.size);
  if (range === 'invalid') {
    headers.set('content-range', `bytes */${head.size}`);
    return new Response(null, { status: 416, headers });
  }
  if (range) {
    const length = range.end - range.start + 1;
    const obj = await env.BUCKET.get(key, { range: { offset: range.start, length } });
    if (!obj) return json({ error: 'Introuvable' }, 404);
    headers.set('content-range', `bytes ${range.start}-${range.end}/${head.size}`);
    headers.set('content-length', String(length));
    return new Response(obj.body, { status: 206, headers });
  }
  const obj = await env.BUCKET.get(key);
  if (!obj) return json({ error: 'Introuvable' }, 404);
  headers.set('content-length', String(head.size));
  return new Response(obj.body, { status: 200, headers });
}

async function upload(request, env, uid, key, file) {
  const user = await supabaseUser(request, env);
  if (!user) return json({ error: 'Non authentifié. Reconnectez-vous.' }, 401);
  if (user.id !== uid) return json({ error: 'Accès refusé' }, 403);

  const type = TYPES[file.split('.').pop().toLowerCase()];
  if (!type) return json({ error: 'Format non pris en charge (MP4, MOV ou WebM).' }, 415);

  const len = parseInt(request.headers.get('content-length') || '0', 10);
  if (!len) return json({ error: 'Taille du fichier inconnue' }, 411);
  if (len > MAX_BYTES) return json({ error: 'Vidéo trop lourde (90 Mo maximum).' }, 413);

  if (!(await rpcBool(env, user.auth, 'is_active'))) {
    return json({ error: 'Compte suspendu' }, 403);
  }
  if (await env.BUCKET.head(key)) return json({ error: 'Fichier déjà existant' }, 409);

  let used = 0;
  let cursor;
  do {
    const page = await env.BUCKET.list({ prefix: `${uid}/`, cursor });
    for (const o of page.objects) used += o.size;
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  if (used + len > USER_QUOTA) {
    return json({ error: 'Votre espace vidéo est plein (2 Go). Supprimez des vidéos.' }, 413);
  }

  await env.BUCKET.put(key, request.body, { httpMetadata: { contentType: type } });
  return json({ ok: true, key }, 201);
}

async function remove(request, env, uid, key) {
  const user = await supabaseUser(request, env);
  if (!user) return json({ error: 'Non authentifié' }, 401);
  if (user.id !== uid && !(await rpcBool(env, user.auth, 'is_admin'))) {
    return json({ error: 'Accès refusé' }, 403);
  }
  await env.BUCKET.delete(key);
  return json({ ok: true });
}

export default {
  async fetch(request, env) {
    try {
      if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
      const url = new URL(request.url);
      if (url.pathname === '/') return json({ service: 'lumio-media', ok: true });
      const m = url.pathname.match(PATH);
      if (!m) return json({ error: 'Introuvable' }, 404);
      const [, uid, file] = m;
      const key = `${uid}/${file}`;
      switch (request.method) {
        case 'GET':
        case 'HEAD':
          return await serve(request, env, key, file);
        case 'PUT':
          return await upload(request, env, uid, key, file);
        case 'DELETE':
          return await remove(request, env, uid, key);
        default:
          return json({ error: 'Méthode non autorisée' }, 405);
      }
    } catch (e) {
      return json({ error: 'Erreur du service vidéo' }, 500);
    }
  },
};
