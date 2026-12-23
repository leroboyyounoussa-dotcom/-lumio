// Envoie les notifications push (Firebase Cloud Messaging) pour Lumio.
// Appelee par un trigger de la base a chaque nouveau message ou notification.
// Chaque ligne n'est envoyee qu'une seule fois (colonne push_sent) : rejouer l'appel ne fait rien.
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

async function accessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    'pkcs8',
    der,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(`${header}.${claim}`),
  );
  const jwt = `${header}.${claim}.${b64url(sig)}`;
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });
  const j = await res.json();
  if (!j.access_token) throw new Error('token FCM refuse: ' + JSON.stringify(j));
  return j.access_token as string;
}

function preview(type: string | null, content: string | null, fileName: string | null): string {
  switch (type) {
    case 'image': return '📷 Photo';
    case 'video': return '🎥 Vidéo';
    case 'audio': return '🎤 Message vocal';
    case 'document': return `📄 ${fileName ?? 'Document'}`;
    case 'sticker': return 'Autocollant';
    default: return (content ?? '').slice(0, 140);
  }
}

const NOTIF_TEXT: Record<string, string> = {
  follow: 'a commencé à vous suivre',
  like: 'a aimé votre vidéo',
  comment: 'a commenté votre vidéo',
  reply: 'a répondu à votre commentaire',
  following_post: 'a publié une nouvelle vidéo',
  friend_request: "vous a envoyé une demande d'ami",
  friend_accepted: "a accepté votre demande d'ami",
};

Deno.serve(async (req) => {
  try {
    const { kind, id } = await req.json();
    if (!id || (kind !== 'message' && kind !== 'notification')) {
      return json({ error: 'bad request' }, 400);
    }
    const raw = Deno.env.get('FCM_SERVICE_ACCOUNT');
    if (!raw) return json({ skipped: 'FCM_SERVICE_ACCOUNT non configure' });

    let recipients: string[] = [];
    let title = 'Lumio';
    let body = '';
    let data: Record<string, string> = {};

    if (kind === 'message') {
      const { data: msg } = await supabase
        .from('messages')
        .update({ push_sent: true })
        .eq('id', id)
        .eq('push_sent', false)
        .select('id, conversation_id, sender_id, type, content, file_name, deleted_at')
        .maybeSingle();
      if (!msg || msg.deleted_at) return json({ skipped: 'deja envoye' });

      const [{ data: sender }, { data: conv }, { data: members }] = await Promise.all([
        supabase.from('profiles').select('full_name').eq('id', msg.sender_id).maybeSingle(),
        supabase.from('conversations').select('is_group, name').eq('id', msg.conversation_id).maybeSingle(),
        supabase.from('conversation_members').select('user_id, muted').eq('conversation_id', msg.conversation_id),
      ]);

      const candidates = (members ?? [])
        .filter((m) => m.user_id !== msg.sender_id && !m.muted)
        .map((m) => m.user_id as string);
      if (candidates.length === 0) return json({ skipped: 'aucun destinataire' });

      const list = candidates.join(',');
      const { data: blocks } = await supabase
        .from('blocks')
        .select('blocker_id, blocked_id')
        .or(
          `and(blocker_id.eq.${msg.sender_id},blocked_id.in.(${list})),` +
            `and(blocked_id.eq.${msg.sender_id},blocker_id.in.(${list}))`,
        );
      const blockedIds = new Set(
        (blocks ?? []).map((b) => (b.blocker_id === msg.sender_id ? b.blocked_id : b.blocker_id)),
      );
      recipients = candidates.filter((u) => !blockedIds.has(u));

      const senderName = sender?.full_name ?? 'Nouveau message';
      const text = preview(msg.type, msg.content, msg.file_name);
      if (conv?.is_group) {
        title = conv.name ?? 'Groupe';
        body = `${senderName} : ${text}`;
      } else {
        title = senderName;
        body = text;
      }
      data = { kind: 'message', conversation_id: msg.conversation_id };
    } else {
      const { data: n } = await supabase
        .from('notifications')
        .update({ push_sent: true })
        .eq('id', id)
        .eq('push_sent', false)
        .select('id, user_id, actor_id, type, video_id')
        .maybeSingle();
      if (!n) return json({ skipped: 'deja envoye' });
      const text = NOTIF_TEXT[n.type as string];
      if (!text) return json({ skipped: 'type sans push' });

      let actorName = "Quelqu'un";
      if (n.actor_id) {
        const { data: actor } = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', n.actor_id)
          .maybeSingle();
        if (actor?.full_name) actorName = actor.full_name;
      }
      recipients = [n.user_id as string];
      body = `${actorName} ${text}`;
      data = { kind: 'notification', type: String(n.type) };
      if (n.video_id) data.video_id = String(n.video_id);
    }

    if (recipients.length === 0) return json({ skipped: 'aucun destinataire' });
    const { data: tokens } = await supabase
      .from('device_tokens')
      .select('token')
      .in('user_id', recipients);
    if (!tokens || tokens.length === 0) return json({ skipped: 'aucun appareil' });

    const sa = JSON.parse(raw);
    const access = await accessToken(sa);
    const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
    let sent = 0;
    const dead: string[] = [];
    await Promise.all(tokens.map(async ({ token }) => {
      const res = await fetch(url, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${access}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token,
            notification: { title, body },
            data,
            android: { priority: 'HIGH' },
          },
        }),
      });
      if (res.ok) {
        sent++;
      } else {
        const t = await res.text();
        if (res.status === 404 || t.includes('UNREGISTERED')) dead.push(token as string);
        else console.error('fcm', res.status, t);
      }
    }));
    if (dead.length > 0) await supabase.from('device_tokens').delete().in('token', dead);
    return json({ sent, removed: dead.length });
  } catch (e) {
    console.error(e);
    return json({ error: String(e) }, 500);
  }
});
