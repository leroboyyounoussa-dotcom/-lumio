-- DISCUSSIONS : mode silencieux par membre -----------------------------------
alter table public.conversation_members add column if not exists muted boolean not null default false;
grant update (muted) on public.conversation_members to authenticated;

-- BLOCAGE --------------------------------------------------------------------
create table if not exists public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index if not exists blocks_blocked_idx on public.blocks(blocked_id);
alter table public.blocks enable row level security;
drop policy if exists blocks_select on public.blocks;
create policy blocks_select on public.blocks for select to authenticated using (blocker_id = auth.uid());
revoke all on public.blocks from anon;
revoke insert, update, delete on public.blocks from authenticated;
grant select on public.blocks to authenticated;

create or replace function public.has_block(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.blocks
    where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a)
  )
$$;

create or replace function public.block_user(p_target uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Non authentifie'; end if;
  if p_target = me then raise exception 'Action impossible'; end if;
  if not exists (select 1 from public.profiles where id = p_target) then
    raise exception 'Utilisateur introuvable';
  end if;
  insert into public.blocks(blocker_id, blocked_id) values (me, p_target) on conflict do nothing;
  delete from public.friendships
    where (requester_id = me and addressee_id = p_target)
       or (requester_id = p_target and addressee_id = me);
  delete from public.follows
    where (follower_id = me and following_id = p_target)
       or (follower_id = p_target and following_id = me);
end $$;

create or replace function public.unblock_user(p_target uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.blocks where blocker_id = auth.uid() and blocked_id = p_target;
$$;

-- Pas de demande d'ami entre personnes bloquees
create or replace function public.send_friend_request(p_target uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  f public.friendships;
begin
  if me is null then raise exception 'Non authentifie'; end if;
  if not public.is_active() then raise exception 'Compte suspendu'; end if;
  if p_target = me then raise exception 'Action impossible'; end if;
  if not exists (select 1 from public.profiles where id = p_target) then
    raise exception 'Utilisateur introuvable';
  end if;
  if public.has_block(me, p_target) then raise exception 'Action impossible'; end if;

  select * into f from public.friendships x
  where (x.requester_id = me and x.addressee_id = p_target)
     or (x.requester_id = p_target and x.addressee_id = me);

  if found then
    if f.status = 'accepted' then return 'already_friends'; end if;
    if f.requester_id = me then return 'already_sent'; end if;
    update public.friendships set status = 'accepted', responded_at = now() where id = f.id;
    insert into public.notifications(user_id, actor_id, type) values (p_target, me, 'friend_accepted');
    return 'accepted';
  end if;

  insert into public.friendships(requester_id, addressee_id) values (me, p_target);
  insert into public.notifications(user_id, actor_id, type) values (p_target, me, 'friend_request');
  return 'sent';
end $$;

-- Les videos des utilisateurs bloques disparaissent du fil
create or replace view public.video_feed with (security_invoker = true) as
select
  v.*,
  p.username,
  p.full_name,
  p.avatar_url,
  exists (select 1 from public.video_likes l where l.video_id = v.id and l.user_id = auth.uid()) as liked_by_me,
  exists (select 1 from public.follows f where f.following_id = v.user_id and f.follower_id = auth.uid()) as is_following,
  ((v.likes_count * 3 + v.comments_count * 2 + v.shares_count * 4 + v.views_count * 0.2 + 1)
    / power(extract(epoch from (now() - v.created_at)) / 3600 + 2, 1.3)) as score
from public.videos v
join public.profiles p on p.id = v.user_id
where not public.has_block(auth.uid(), v.user_id);

-- SIGNALEMENTS : droits explicites -------------------------------------------
grant select, insert on public.reports to authenticated;

-- AUTOCOLLANTS PERSONNELS ----------------------------------------------------
create table if not exists public.stickers (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  url text not null,
  created_at timestamptz not null default now()
);
create index if not exists stickers_owner_idx on public.stickers(owner_id, created_at desc);
alter table public.stickers enable row level security;
drop policy if exists stickers_select on public.stickers;
drop policy if exists stickers_insert on public.stickers;
drop policy if exists stickers_delete on public.stickers;
create policy stickers_select on public.stickers for select to authenticated using (owner_id = auth.uid());
create policy stickers_insert on public.stickers for insert to authenticated
  with check (owner_id = auth.uid() and public.is_active());
create policy stickers_delete on public.stickers for delete to authenticated using (owner_id = auth.uid());
revoke all on public.stickers from anon;
revoke update on public.stickers from authenticated;
grant select, insert, delete on public.stickers to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('stickers', 'stickers', true, 2097152, array['image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists stickers_bucket_insert on storage.objects;
drop policy if exists stickers_bucket_delete on storage.objects;
create policy stickers_bucket_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'stickers' and (storage.foldername(name))[1] = auth.uid()::text and public.is_active());
create policy stickers_bucket_delete on storage.objects for delete to authenticated
  using (bucket_id = 'stickers' and (storage.foldername(name))[1] = auth.uid()::text);

-- NOTIFICATIONS PUSH ---------------------------------------------------------
grant select, insert, update, delete on public.device_tokens to authenticated;

create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Non authentifie'; end if;
  insert into public.device_tokens(user_id, token, platform)
  values (auth.uid(), p_token, coalesce(p_platform, 'android'))
  on conflict (token) do update set user_id = auth.uid(), platform = excluded.platform;
end $$;

create or replace function public.unregister_device_token(p_token text)
returns void language sql security definer set search_path = '' as $$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$$;

create extension if not exists pg_net;

alter table public.messages add column if not exists push_sent boolean not null default false;
alter table public.notifications add column if not exists push_sent boolean not null default false;
update public.messages set push_sent = true;
update public.notifications set push_sent = true;

-- Appelle la fonction "send-push" (chaque message / notification n'est envoye qu'une fois)
-- ATTENTION : remplacez l'URL par celle de VOTRE projet Supabase si vous recreez le backend.
create or replace function public.tg_push()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://aweivvscxjudpfnhkhbr.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json'),
    body := jsonb_build_object('kind', tg_argv[0], 'id', new.id)
  );
  return null;
exception when others then
  return null;
end $$;

drop trigger if exists messages_push on public.messages;
create trigger messages_push after insert on public.messages
  for each row execute function public.tg_push('message');
drop trigger if exists notifications_push on public.notifications;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.tg_push('notification');

-- PRIVILEGES DES FONCTIONS ---------------------------------------------------
revoke execute on function
  public.has_block(uuid, uuid), public.block_user(uuid), public.unblock_user(uuid),
  public.register_device_token(text, text), public.unregister_device_token(text),
  public.tg_push()
  from public, anon, authenticated;
grant execute on function
  public.has_block(uuid, uuid), public.block_user(uuid), public.unblock_user(uuid),
  public.register_device_token(text, text), public.unregister_device_token(text)
  to authenticated;
