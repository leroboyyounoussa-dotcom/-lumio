// Delivre un acces LiveKit (audio/video) a un participant d'un appel accepte.
// Secrets requis (Supabase -> Edge Functions -> Secrets) :
//   LIVEKIT_URL (ex. wss://monprojet.livekit.cloud), LIVEKIT_API_KEY, LIVEKIT_API_SECRET
// Deployer avec "Verify JWT" ACTIVE.
import { createClient } from 'npm:@supabase/supabase-js@2';

const supabase = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
);

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

function b64url(input: string | ArrayBuffer): string {
  const bytes = typeof input === 'string'
    ? new TextEncoder().encode(input)
    : new Uint8Array(input);
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function livekitToken(
  apiKey: string,
  secret: string,
  identity: string,
  name: string,
  room: string,
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payload = b64url(JSON.stringify({
    iss: apiKey,
    sub: identity,
    name,
    nbf: now - 10,
    exp: now + 7200,
    video: {
      room,
      roomJoin: true,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    },
  }));
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(`${header}.${payload}`),
  );
  return `${header}.${payload}.${b64url(sig)}`;
}

Deno.serve(async (req) => {
  try {
    const jwt = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
    const { data: { user }, error } = await supabase.auth.getUser(jwt);
    if (error || !user) return json({ error: 'Non authentifié' }, 401);

    const url = Deno.env.get('LIVEKIT_URL');
    const apiKey = Deno.env.get('LIVEKIT_API_KEY');
    const secret = Deno.env.get('LIVEKIT_API_SECRET');
    if (!url || !apiKey || !secret) {
      return json({ error: "Les appels ne sont pas encore configurés sur le serveur." }, 503);
    }

    const body = await req.json().catch(() => ({}));
    if (body.check === true) return json({ ok: true });

    const callId = body.call_id as string | undefined;
    if (!callId) return json({ error: 'call_id manquant' }, 400);

    const { data: call } = await supabase
      .from('calls')
      .select('id, caller_id, callee_id, kind, status, room')
      .eq('id', callId)
      .maybeSingle();
    if (!call || (call.caller_id !== user.id && call.callee_id !== user.id)) {
      return json({ error: 'Appel introuvable' }, 404);
    }
    if (call.status !== 'accepted') return json({ error: "L'appel n'est pas actif" }, 409);

    const { data: prof } = await supabase
      .from('profiles')
      .select('full_name')
      .eq('id', user.id)
      .maybeSingle();
    const token = await livekitToken(
      apiKey,
      secret,
      user.id,
      prof?.full_name ?? 'Utilisateur',
      call.room as string,
    );
    return json({ url, token, kind: call.kind });
  } catch (e) {
    console.error(e);
    return json({ error: String(e) }, 500);
  }
});
