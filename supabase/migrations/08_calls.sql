-- APPELS AUDIO / VIDEO --------------------------------------------------------
-- Les messages peuvent maintenant avoir le type 'call' (journal d'appels)
do $$
declare r record;
begin
  for r in select conname from pg_constraint
           where conrelid = 'public.messages'::regclass and contype = 'c'
             and pg_get_constraintdef(oid) like '%sticker%' loop
    execute format('alter table public.messages drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.messages add constraint messages_type_check
  check (type in ('text','image','video','audio','document','sticker','call'));

create table if not exists public.calls (
  id uuid primary key default gen_random_uuid(),
  caller_id uuid not null references public.profiles(id) on delete cascade,
  callee_id uuid not null references public.profiles(id) on delete cascade,
  conversation_id uuid references public.conversations(id) on delete set null,
  kind text not null check (kind in ('audio','video')),
  status text not null default 'ringing'
    check (status in ('ringing','accepted','declined','missed','ended','canceled')),
  room text not null,
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  check (caller_id <> callee_id)
);
create index if not exists calls_callee_idx on public.calls(callee_id, status, created_at desc);
create index if not exists calls_caller_idx on public.calls(caller_id, status, created_at desc);

alter table public.calls enable row level security;
drop policy if exists calls_select on public.calls;
create policy calls_select on public.calls for select to authenticated
  using (caller_id = auth.uid() or callee_id = auth.uid());
revoke all on public.calls from anon;
revoke insert, update, delete on public.calls from authenticated;
grant select on public.calls to authenticated;

alter publication supabase_realtime add table public.calls;

-- Ligne de journal dans la discussion : "audio:missed", "video:ended:125"
create or replace function public.log_call_message(p_conv uuid, p_caller uuid, p_kind text, p_outcome text, p_seconds int default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.messages(conversation_id, sender_id, type, content, push_sent)
  select p_conv, p_caller, 'call',
         p_kind || ':' || p_outcome || coalesce(':' || p_seconds::text, ''), true
  where p_conv is not null;
$$;

create or replace function public.start_call(p_callee uuid, p_kind text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  cid uuid;
  c public.calls;
begin
  if me is null then raise exception 'Non authentifie'; end if;
  if not public.is_active() then raise exception 'Compte suspendu'; end if;
  if p_kind not in ('audio', 'video') then raise exception 'Type d appel invalide'; end if;
  if p_callee = me then raise exception 'Action impossible'; end if;
  if public.has_block(me, p_callee) then raise exception 'Appel impossible'; end if;
  cid := public.get_or_create_dm(p_callee);  -- exige d'etre amis

  -- mes anciens appels restes ouverts (plantage, coupure) sont fermes
  update public.calls set status = 'ended', ended_at = now()
  where status in ('ringing', 'accepted') and (caller_id = me or callee_id = me);

  if exists (
    select 1 from public.calls x
    join public.profiles pp on pp.id = p_callee
    where (x.caller_id = p_callee or x.callee_id = p_callee)
      and pp.last_seen > now() - interval '90 seconds'
      and ((x.status = 'ringing' and x.created_at > now() - interval '60 seconds')
        or (x.status = 'accepted' and x.created_at > now() - interval '4 hours'))
  ) then
    raise exception 'Cette personne est deja en appel';
  end if;

  insert into public.calls(caller_id, callee_id, conversation_id, kind, room)
  values (me, p_callee, cid, p_kind, 'call_' || replace(gen_random_uuid()::text, '-', ''))
  returning * into c;
  return to_jsonb(c);
end $$;

create or replace function public.answer_call(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.calls;
begin
  select * into c from public.calls where id = p_id and callee_id = auth.uid();
  if not found then raise exception 'Appel introuvable'; end if;
  if c.status <> 'ringing' or c.created_at < now() - interval '90 seconds' then
    raise exception 'Appel expire';
  end if;
  update public.calls set status = 'accepted', answered_at = now() where id = p_id;
end $$;

create or replace function public.decline_call(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c public.calls;
begin
  select * into c from public.calls where id = p_id and callee_id = auth.uid();
  if not found or c.status <> 'ringing' then return; end if;
  update public.calls set status = 'declined', ended_at = now() where id = p_id;
  perform public.log_call_message(c.conversation_id, c.caller_id, c.kind, 'declined');
end $$;

create or replace function public.cancel_call(p_id uuid, p_missed boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
declare
  c public.calls;
  v_status text;
begin
  select * into c from public.calls where id = p_id and caller_id = auth.uid();
  if not found or c.status <> 'ringing' then return; end if;
  v_status := case when p_missed then 'missed' else 'canceled' end;
  update public.calls set status = v_status, ended_at = now() where id = p_id;
  perform public.log_call_message(c.conversation_id, c.caller_id, c.kind, v_status);
end $$;

create or replace function public.end_call(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  c public.calls;
  me uuid := auth.uid();
  v_seconds int;
begin
  select * into c from public.calls where id = p_id and (caller_id = me or callee_id = me);
  if not found then return; end if;
  if c.status = 'accepted' then
    v_seconds := greatest(extract(epoch from (now() - coalesce(c.answered_at, now())))::int, 0);
    update public.calls set status = 'ended', ended_at = now() where id = p_id;
    perform public.log_call_message(c.conversation_id, c.caller_id, c.kind, 'ended', v_seconds);
  elsif c.status = 'ringing' and c.caller_id = me then
    update public.calls set status = 'canceled', ended_at = now() where id = p_id;
    perform public.log_call_message(c.conversation_id, c.caller_id, c.kind, 'canceled');
  end if;
end $$;

revoke execute on function public.log_call_message(uuid, uuid, text, text, int) from public, anon, authenticated;
revoke execute on function
  public.start_call(uuid, text), public.answer_call(uuid), public.decline_call(uuid),
  public.cancel_call(uuid, boolean), public.end_call(uuid)
  from public, anon;
grant execute on function
  public.start_call(uuid, text), public.answer_call(uuid), public.decline_call(uuid),
  public.cancel_call(uuid, boolean), public.end_call(uuid)
  to authenticated;
