-- ADMINISTRATION : journal des actions (accessible uniquement via les fonctions) -----
create table if not exists public.admin_actions (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid references public.profiles(id) on delete set null,
  action text not null,
  target_type text,
  target_id uuid,
  details text,
  created_at timestamptz not null default now()
);
create index if not exists admin_actions_created_idx on public.admin_actions(created_at desc);
alter table public.admin_actions enable row level security;
revoke all on public.admin_actions from anon, authenticated;

create or replace function public.admin_log(p_action text, p_type text, p_id uuid, p_details text default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.admin_actions(admin_id, action, target_type, target_id, details)
  values (auth.uid(), p_action, p_type, p_id, p_details);
$$;

-- Statistiques generales ---------------------------------------------------------
create or replace function public.admin_stats()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  return jsonb_build_object(
    'users', (select count(*) from public.profiles),
    'new_users_24h', (select count(*) from public.profiles where created_at > now() - interval '1 day'),
    'active_24h', (select count(*) from public.profiles where last_seen > now() - interval '1 day'),
    'banned_users', (select count(*) from public.profiles where is_banned),
    'videos', (select count(*) from public.videos),
    'videos_24h', (select count(*) from public.videos where created_at > now() - interval '1 day'),
    'comments', (select count(*) from public.comments),
    'likes', (select count(*) from public.video_likes),
    'messages', (select count(*) from public.messages),
    'messages_24h', (select count(*) from public.messages where created_at > now() - interval '1 day'),
    'pending_reports', (select count(*) from public.reports where status = 'pending'),
    'total_reports', (select count(*) from public.reports),
    'signups_7d', (
      select coalesce(jsonb_agg(t.c order by t.d), '[]'::jsonb) from (
        select g::date as d, count(p.id) as c
        from generate_series((current_date - 6)::timestamp, current_date::timestamp, interval '1 day') as g
        left join public.profiles p on p.created_at::date = g::date
        group by g
      ) t
    )
  );
end $$;

-- Utilisateurs ---------------------------------------------------------------------
create or replace function public.admin_list_users(p_search text default null, p_limit int default 30, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare q text := nullif(trim(coalesce(p_search, '')), '');
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(r) order by r.created_at desc) from (
      select p.id, p.username, p.full_name, p.avatar_url, p.is_banned, p.is_admin,
             p.created_at, p.last_seen, p.videos_count, p.followers_count,
             up.email, up.phone
      from public.profiles p
      left join public.user_private up on up.id = p.id
      where q is null
         or p.full_name ilike '%' || q || '%'
         or p.username ilike '%' || q || '%'
         or up.email ilike '%' || q || '%'
         or up.phone ilike '%' || q || '%'
      order by p.created_at desc
      limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0)
    ) r
  ), '[]'::jsonb);
end $$;

create or replace function public.admin_get_user(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  return (
    select to_jsonb(r) from (
      select p.id, p.username, p.full_name, p.avatar_url, p.bio, p.is_banned, p.is_admin,
             p.created_at, p.last_seen, p.videos_count, p.followers_count, p.following_count,
             up.email, up.phone
      from public.profiles p
      left join public.user_private up on up.id = p.id
      where p.id = p_user
    ) r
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
  perform public.admin_log(case when p_banned then 'ban_user' else 'unban_user' end, 'user', p_user,
    (select username from public.profiles where id = p_user));
end $$;

create or replace function public.admin_delete_user(p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_name text;
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  if p_user = auth.uid() then raise exception 'Impossible de supprimer votre propre compte'; end if;
  if exists (select 1 from public.profiles where id = p_user and is_admin) then
    raise exception 'Impossible de supprimer un administrateur';
  end if;
  select username into v_name from public.profiles where id = p_user;
  perform public.admin_log('delete_user', 'user', p_user, v_name);
  delete from auth.users where id = p_user;
end $$;

-- Signalements ---------------------------------------------------------------------
create or replace function public.admin_target_info(p_type text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r jsonb;
begin
  if p_type = 'video' then
    select jsonb_build_object('kind', 'video', 'id', v.id, 'video_url', v.video_url, 'cover_url', v.cover_url,
      'text', v.description, 'author_id', v.user_id, 'author', p.full_name, 'username', p.username,
      'author_banned', p.is_banned)
    into r from public.videos v join public.profiles p on p.id = v.user_id where v.id = p_id;
  elsif p_type = 'comment' then
    select jsonb_build_object('kind', 'comment', 'id', c.id, 'text', c.content, 'video_id', c.video_id,
      'author_id', c.user_id, 'author', p.full_name, 'username', p.username, 'author_banned', p.is_banned)
    into r from public.comments c join public.profiles p on p.id = c.user_id where c.id = p_id;
  elsif p_type = 'user' then
    select jsonb_build_object('kind', 'user', 'id', p.id, 'text', p.bio, 'author_id', p.id,
      'author', p.full_name, 'username', p.username, 'author_banned', p.is_banned, 'avatar_url', p.avatar_url)
    into r from public.profiles p where p.id = p_id;
  elsif p_type = 'message' then
    select jsonb_build_object('kind', 'message', 'id', m.id,
      'text', case when m.deleted_at is not null then '(message supprime)' else coalesce(m.content, '[' || m.type || ']') end,
      'type', m.type, 'author_id', m.sender_id, 'author', p.full_name, 'username', p.username,
      'author_banned', p.is_banned)
    into r from public.messages m join public.profiles p on p.id = m.sender_id where m.id = p_id;
  end if;
  return coalesce(r, jsonb_build_object('kind', p_type, 'missing', true));
end $$;

create or replace function public.admin_list_reports(p_limit int default 200)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
      select r.id, r.target_type, r.target_id, r.reason, r.status, r.created_at, r.reporter_id,
             rp.full_name as reporter_name, rp.username as reporter_username,
             public.admin_target_info(r.target_type, r.target_id) as target
      from public.reports r
      left join public.profiles rp on rp.id = r.reporter_id
      order by r.created_at desc
      limit least(greatest(p_limit, 1), 300)
    ) x
  ), '[]'::jsonb);
end $$;

create or replace function public.admin_resolve_report(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  if p_status not in ('reviewed', 'dismissed', 'actioned') then raise exception 'Statut invalide'; end if;
  update public.reports
    set status = p_status, reviewed_by = auth.uid(), reviewed_at = now()
    where id = p_id;
  perform public.admin_log('report_' || p_status, 'report', p_id);
end $$;

-- Suppression de contenu (video, commentaire, message) -----------------------------
create or replace function public.admin_delete_content(p_type text, p_id uuid, p_report uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  if p_type = 'video' then
    delete from public.videos where id = p_id;
  elsif p_type = 'comment' then
    delete from public.comments where id = p_id;
  elsif p_type = 'message' then
    update public.messages set deleted_at = now() where id = p_id and deleted_at is null;
  else
    raise exception 'Type non supporte';
  end if;
  perform public.admin_log('delete_' || p_type, p_type, p_id);
  if p_report is not null then
    update public.reports
      set status = 'actioned', reviewed_by = auth.uid(), reviewed_at = now()
      where id = p_report;
  end if;
end $$;

-- Journal ---------------------------------------------------------------------------
create or replace function public.admin_recent_actions(p_limit int default 60)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Acces refuse'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
      select a.id, a.action, a.target_type, a.target_id, a.details, a.created_at,
             p.full_name as admin_name
      from public.admin_actions a
      left join public.profiles p on p.id = a.admin_id
      order by a.created_at desc
      limit least(greatest(p_limit, 1), 200)
    ) x
  ), '[]'::jsonb);
end $$;

-- PRIVILEGES -------------------------------------------------------------------------
revoke execute on function
  public.admin_log(text, text, uuid, text), public.admin_target_info(text, uuid)
  from public, anon, authenticated;
revoke execute on function
  public.admin_stats(), public.admin_list_users(text, int, int), public.admin_get_user(uuid),
  public.admin_set_ban(uuid, boolean), public.admin_delete_user(uuid),
  public.admin_list_reports(int), public.admin_resolve_report(uuid, text),
  public.admin_delete_content(text, uuid, uuid), public.admin_recent_actions(int)
  from public, anon;
grant execute on function
  public.admin_stats(), public.admin_list_users(text, int, int), public.admin_get_user(uuid),
  public.admin_set_ban(uuid, boolean), public.admin_delete_user(uuid),
  public.admin_list_reports(int), public.admin_resolve_report(uuid, text),
  public.admin_delete_content(text, uuid, uuid), public.admin_recent_actions(int)
  to authenticated;
