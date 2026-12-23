-- AMIS -----------------------------------------------------------------------
create table public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check (requester_id <> addressee_id)
);
create unique index friendships_pair_idx
  on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));
create index friendships_addressee_idx on public.friendships(addressee_id, status);
create index friendships_requester_idx on public.friendships(requester_id, status);

alter table public.friendships enable row level security;
create policy friendships_select on public.friendships for select to authenticated
  using (requester_id = auth.uid() or addressee_id = auth.uid());
create policy friendships_delete on public.friendships for delete to authenticated
  using (requester_id = auth.uid() or addressee_id = auth.uid());
revoke all on public.friendships from anon;
revoke insert, update on public.friendships from authenticated;

-- Nouveaux types de notifications
do $$
declare r record;
begin
  for r in select conname from pg_constraint
           where conrelid = 'public.notifications'::regclass and contype = 'c' loop
    execute format('alter table public.notifications drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.notifications add constraint notifications_type_check
  check (type in ('follow','like','comment','reply','message','following_post','friend_request','friend_accepted'));

-- FONCTIONS -----------------------------------------------------------------
create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = a and f.addressee_id = b) or (f.requester_id = b and f.addressee_id = a))
  )
$$;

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

  select * into f from public.friendships x
  where (x.requester_id = me and x.addressee_id = p_target)
     or (x.requester_id = p_target and x.addressee_id = me);

  if found then
    if f.status = 'accepted' then return 'already_friends'; end if;
    if f.requester_id = me then return 'already_sent'; end if;
    -- l'autre personne m'avait deja invite : on accepte directement
    update public.friendships set status = 'accepted', responded_at = now() where id = f.id;
    insert into public.notifications(user_id, actor_id, type) values (p_target, me, 'friend_accepted');
    return 'accepted';
  end if;

  insert into public.friendships(requester_id, addressee_id) values (me, p_target);
  insert into public.notifications(user_id, actor_id, type) values (p_target, me, 'friend_request');
  return 'sent';
end $$;

create or replace function public.respond_friend_request(p_id uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  f public.friendships;
begin
  select * into f from public.friendships
  where id = p_id and addressee_id = me and status = 'pending';
  if not found then raise exception 'Demande introuvable'; end if;
  if p_accept then
    update public.friendships set status = 'accepted', responded_at = now() where id = p_id;
    insert into public.notifications(user_id, actor_id, type) values (f.requester_id, me, 'friend_accepted');
  else
    delete from public.friendships where id = p_id;
  end if;
end $$;

-- Discussion privee : reservee aux amis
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
  if not public.are_friends(me, other_id) then
    raise exception 'Vous devez d abord etre amis pour discuter';
  end if;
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

-- Groupes : uniquement avec des amis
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
  select p.id, cid from public.profiles p
  where p.id = any(p_member_ids) and p.id <> me and public.are_friends(me, p.id)
  on conflict do nothing;
  return cid;
end $$;

create or replace function public.add_group_members(p_conversation uuid, p_member_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_group_admin(p_conversation) then raise exception 'Reserve aux administrateurs du groupe'; end if;
  insert into public.conversation_members(conversation_id, user_id)
  select p_conversation, p.id from public.profiles p
  where p.id = any(p_member_ids) and public.are_friends(auth.uid(), p.id)
  on conflict do nothing;
end $$;

-- Envoi de messages : membre du groupe, ou ami dans une discussion privee
create or replace function public.can_send_message(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_member(cid) and (
    exists (select 1 from public.conversations c where c.id = cid and c.is_group)
    or exists (
      select 1 from public.conversation_members m
      where m.conversation_id = cid and m.user_id <> auth.uid()
        and public.are_friends(auth.uid(), m.user_id)
    )
  )
$$;

drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.is_active() and public.can_send_message(conversation_id));

-- Lecture, presence, liste des discussions
create or replace function public.mark_conversation_read(p_conversation uuid)
returns void language sql security definer set search_path = '' as $$
  update public.conversation_members set last_read_at = now()
  where conversation_id = p_conversation and user_id = auth.uid();
$$;

create or replace function public.touch_last_seen()
returns void language sql security definer set search_path = '' as $$
  update public.profiles set last_seen = now() where id = auth.uid();
$$;

create or replace function public.my_conversations()
returns table (
  conversation_id uuid,
  is_group boolean,
  title text,
  avatar_url text,
  other_user_id uuid,
  other_username text,
  last_content text,
  last_type text,
  last_sender_id uuid,
  last_at timestamptz,
  unread_count bigint
)
language sql stable security definer set search_path = '' as $$
  select
    c.id,
    c.is_group,
    case when c.is_group then c.name else p.full_name end,
    case when c.is_group then c.avatar_url else p.avatar_url end,
    p.id,
    p.username,
    case when lm.deleted_at is not null then null else lm.content end,
    case when lm.deleted_at is not null then 'deleted' else lm.type end,
    lm.sender_id,
    coalesce(lm.created_at, c.created_at),
    (select count(*) from public.messages m
      where m.conversation_id = c.id and m.sender_id <> auth.uid()
        and m.deleted_at is null and m.created_at > me.last_read_at)
  from public.conversation_members me
  join public.conversations c on c.id = me.conversation_id
  left join lateral (
    select m2.* from public.messages m2
    where m2.conversation_id = c.id order by m2.created_at desc limit 1
  ) lm on true
  left join public.conversation_members om
    on om.conversation_id = c.id and om.user_id <> auth.uid() and not c.is_group
  left join public.profiles p on p.id = om.user_id
  where me.user_id = auth.uid()
  order by coalesce(lm.created_at, c.created_at) desc
$$;

-- PRIVILEGES DES FONCTIONS ---------------------------------------------------
revoke execute on function
  public.are_friends(uuid, uuid), public.send_friend_request(uuid),
  public.respond_friend_request(uuid, boolean), public.can_send_message(uuid),
  public.mark_conversation_read(uuid), public.touch_last_seen(), public.my_conversations()
  from public, anon;
grant execute on function
  public.are_friends(uuid, uuid), public.send_friend_request(uuid),
  public.respond_friend_request(uuid, boolean), public.can_send_message(uuid),
  public.mark_conversation_read(uuid), public.touch_last_seen(), public.my_conversations()
  to authenticated;
revoke execute on function public.get_or_create_dm(uuid), public.create_group(text, uuid[]),
  public.add_group_members(uuid, uuid[]) from public, anon;
grant execute on function public.get_or_create_dm(uuid), public.create_group(text, uuid[]),
  public.add_group_members(uuid, uuid[]) to authenticated;
