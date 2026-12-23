-- FONCTIONS UTILITAIRES --------------------------------------------------
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.is_admin from public.profiles p where p.id = auth.uid()), false)
$$;

create or replace function public.is_active()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select not p.is_banned from public.profiles p where p.id = auth.uid()), false)
$$;

create or replace function public.is_member(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.conversation_members m where m.conversation_id = cid and m.user_id = auth.uid())
$$;

create or replace function public.is_group_admin(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.conversation_members m
                 where m.conversation_id = cid and m.user_id = auth.uid() and m.role = 'admin')
$$;

create or replace function public.can_access_message(mid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.messages ms
                 join public.conversation_members m on m.conversation_id = ms.conversation_id
                 where ms.id = mid and m.user_id = auth.uid())
$$;

-- RPC : disponibilite du pseudo (utilisable avant connexion)
create or replace function public.username_available(p_username text)
returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.profiles where username = lower(trim(p_username)))
$$;

-- RPC : conversation privee (remplacee par la version "amis" dans 03)
create or replace function public.get_or_create_dm(other_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  k text;
  cid uuid;
begin
  if me is null then raise exception 'Non authentifie'; end if;
  if not public.is_active() then raise exception 'Compte suspendu'; end if;
  if other_id = me then raise exception 'Impossible de s ecrire a soi-meme'; end if;
  if not exists (select 1 from public.profiles where id = other_id) then raise exception 'Utilisateur introuvable'; end if;
  k := least(me::text, other_id::text) || '_' || greatest(me::text, other_id::text);
  select id into cid from public.conversations where dm_key = k;
  if cid is null then
    insert into public.conversations(is_group, created_by, dm_key) values (false, me, k)
    on conflict (dm_key) do nothing returning id into cid;
    if cid is null then select id into cid from public.conversations where dm_key = k; end if;
    insert into public.conversation_members(conversation_id, user_id) values (cid, me), (cid, other_id)
    on conflict do nothing;
  end if;
  return cid;
end $$;

-- RPC : creation de groupe (remplacee par la version "amis" dans 03)
create or replace function public.create_group(p_name text, p_member_ids uuid[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  cid uuid;
begin
  if me is null then raise exception 'Non authentifie'; end if;
  if not public.is_active() then raise exception 'Compte suspendu'; end if;
  if p_name is null or char_length(trim(p_name)) < 1 then raise exception 'Nom du groupe obligatoire'; end if;
  if coalesce(array_length(p_member_ids, 1), 0) > 255 then raise exception 'Trop de membres'; end if;
  insert into public.conversations(is_group, name, created_by) values (true, trim(p_name), me) returning id into cid;
  insert into public.conversation_members(conversation_id, user_id, role) values (cid, me, 'admin');
  insert into public.conversation_members(conversation_id, user_id)
  select p.id, p.id from public.profiles p where p.id = any(p_member_ids) and p.id <> me
  on conflict do nothing;
  return cid;
end $$;

create or replace function public.add_group_members(p_conversation uuid, p_member_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_group_admin(p_conversation) then raise exception 'Reserve aux administrateurs du groupe'; end if;
  insert into public.conversation_members(conversation_id, user_id)
  select p_conversation, p.id from public.profiles p where p.id = any(p_member_ids)
  on conflict do nothing;
end $$;

-- RPC : vues et partages
create or replace function public.register_view(p_video uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return; end if;
  insert into public.video_views(video_id, user_id) values (p_video, auth.uid()) on conflict do nothing;
  if found then
    update public.videos set views_count = views_count + 1 where id = p_video;
  end if;
end $$;

create or replace function public.register_share(p_video uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return; end if;
  update public.videos set shares_count = shares_count + 1 where id = p_video;
end $$;

-- RPC : administration
create or replace function public.admin_stats()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  return jsonb_build_object(
    'users', (select count(*) from public.profiles),
    'new_users_24h', (select count(*) from public.profiles where created_at > now() - interval '1 day'),
    'banned_users', (select count(*) from public.profiles where is_banned),
    'videos', (select count(*) from public.videos),
    'comments', (select count(*) from public.comments),
    'likes', (select count(*) from public.video_likes),
    'messages', (select count(*) from public.messages),
    'pending_reports', (select count(*) from public.reports where status = 'pending')
  );
end $$;

create or replace function public.admin_set_ban(p_user uuid, p_banned boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  if exists (select 1 from public.profiles where id = p_user and is_admin) then
    raise exception 'Impossible de suspendre un administrateur';
  end if;
  update public.profiles set is_banned = p_banned where id = p_user;
end $$;

-- VUE DU FIL VIDEO (recommande / recent / populaire / abonnements) --------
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
join public.profiles p on p.id = v.user_id;

-- ROW LEVEL SECURITY ------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.user_private enable row level security;
alter table public.follows enable row level security;
alter table public.videos enable row level security;
alter table public.video_likes enable row level security;
alter table public.video_views enable row level security;
alter table public.comments enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.message_deliveries enable row level security;
alter table public.notifications enable row level security;
alter table public.device_tokens enable row level security;
alter table public.reports enable row level security;

create policy profiles_select on public.profiles for select to authenticated using (true);
create policy profiles_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy private_select on public.user_private for select to authenticated using (id = auth.uid() or public.is_admin());

create policy follows_select on public.follows for select to authenticated using (true);
create policy follows_insert on public.follows for insert to authenticated with check (follower_id = auth.uid() and public.is_active());
create policy follows_delete on public.follows for delete to authenticated using (follower_id = auth.uid());

create policy videos_select on public.videos for select to authenticated using (true);
create policy videos_insert on public.videos for insert to authenticated with check (user_id = auth.uid() and public.is_active());
create policy videos_update on public.videos for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy videos_delete on public.videos for delete to authenticated using (user_id = auth.uid() or public.is_admin());

create policy likes_select on public.video_likes for select to authenticated using (true);
create policy likes_insert on public.video_likes for insert to authenticated with check (user_id = auth.uid() and public.is_active());
create policy likes_delete on public.video_likes for delete to authenticated using (user_id = auth.uid());

create policy comments_select on public.comments for select to authenticated using (true);
create policy comments_insert on public.comments for insert to authenticated with check (user_id = auth.uid() and public.is_active());
create policy comments_delete on public.comments for delete to authenticated using (user_id = auth.uid() or public.is_admin());

create policy conv_select on public.conversations for select to authenticated using (public.is_member(id));
create policy conv_update on public.conversations for update to authenticated using (public.is_group_admin(id)) with check (public.is_group_admin(id));

create policy members_select on public.conversation_members for select to authenticated using (public.is_member(conversation_id));
create policy members_update on public.conversation_members for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy members_delete on public.conversation_members for delete to authenticated using (user_id = auth.uid() or public.is_group_admin(conversation_id));

create policy messages_select on public.messages for select to authenticated using (public.is_member(conversation_id));
create policy messages_insert on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.is_member(conversation_id) and public.is_active());
create policy messages_update on public.messages for update to authenticated using (sender_id = auth.uid()) with check (sender_id = auth.uid());
create policy messages_delete on public.messages for delete to authenticated using (public.is_admin());

create policy deliveries_select on public.message_deliveries for select to authenticated
  using (user_id = auth.uid() or public.can_access_message(message_id));
create policy deliveries_insert on public.message_deliveries for insert to authenticated
  with check (user_id = auth.uid() and public.can_access_message(message_id));

create policy notif_select on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notif_update on public.notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notif_delete on public.notifications for delete to authenticated using (user_id = auth.uid());

create policy tokens_all on public.device_tokens for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy reports_insert on public.reports for insert to authenticated with check (reporter_id = auth.uid());
create policy reports_select on public.reports for select to authenticated using (reporter_id = auth.uid() or public.is_admin());
create policy reports_update on public.reports for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy reports_delete on public.reports for delete to authenticated using (public.is_admin());

-- PRIVILEGES : colonnes modifiables uniquement (anti-triche) ---------------
revoke all on all tables in schema public from anon;

revoke insert, update, delete on public.profiles from authenticated;
grant update (username, full_name, avatar_url, bio, last_seen) on public.profiles to authenticated;

revoke insert, update, delete on public.user_private from authenticated;

revoke update on public.videos from authenticated;
grant update (description, hashtags, cover_url) on public.videos to authenticated;

revoke update on public.comments from authenticated;
revoke update, insert, delete on public.video_views from authenticated;

revoke insert, update, delete on public.conversations from authenticated;
grant update (name, avatar_url) on public.conversations to authenticated;

revoke insert, update on public.conversation_members from authenticated;
grant update (last_read_at) on public.conversation_members to authenticated;

revoke update on public.messages from authenticated;
grant update (deleted_at) on public.messages to authenticated;

revoke insert, delete on public.notifications from authenticated;
revoke update on public.notifications from authenticated;
grant update (is_read) on public.notifications to authenticated;

revoke update on public.reports from authenticated;
grant update (status, reviewed_by, reviewed_at) on public.reports to authenticated;

-- PRIVILEGES DES FONCTIONS --------------------------------------------------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.is_admin(), public.is_active(), public.is_member(uuid),
  public.is_group_admin(uuid), public.can_access_message(uuid),
  public.get_or_create_dm(uuid), public.create_group(text, uuid[]),
  public.add_group_members(uuid, uuid[]), public.register_view(uuid),
  public.register_share(uuid), public.admin_stats(), public.admin_set_ban(uuid, boolean)
  to authenticated;
grant execute on function public.username_available(text) to anon, authenticated;

-- STOCKAGE -------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatars', 'avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('covers', 'covers', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('videos', 'videos', true, 52428800, array['video/mp4','video/quicktime','video/webm']),
  ('chat-media', 'chat-media', false, 52428800, null)
on conflict (id) do nothing;

create policy public_buckets_insert on storage.objects for insert to authenticated
  with check (bucket_id in ('avatars','covers','videos') and (storage.foldername(name))[1] = auth.uid()::text and public.is_active());
create policy public_buckets_update on storage.objects for update to authenticated
  using (bucket_id in ('avatars','covers','videos') and (storage.foldername(name))[1] = auth.uid()::text);
create policy public_buckets_delete on storage.objects for delete to authenticated
  using (bucket_id in ('avatars','covers','videos') and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

create policy chat_media_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-media' and public.is_active() and public.is_member(((storage.foldername(name))[1])::uuid));
create policy chat_media_select on storage.objects for select to authenticated
  using (bucket_id = 'chat-media' and public.is_member(((storage.foldername(name))[1])::uuid));

-- TEMPS REEL -------------------------------------------------------------------
alter publication supabase_realtime add table public.messages, public.message_deliveries,
  public.notifications, public.conversation_members;
