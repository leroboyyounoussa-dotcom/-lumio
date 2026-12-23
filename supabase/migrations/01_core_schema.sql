create extension if not exists pg_trgm with schema extensions;

-- PROFILS ---------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_.]{3,30}$'),
  full_name text not null check (char_length(full_name) between 2 and 80),
  avatar_url text,
  bio text not null default '' check (char_length(bio) <= 300),
  followers_count int not null default 0,
  following_count int not null default 0,
  videos_count int not null default 0,
  is_admin boolean not null default false,
  is_banned boolean not null default false,
  last_seen timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index profiles_full_name_trgm on public.profiles using gin (full_name extensions.gin_trgm_ops);
create index profiles_username_trgm on public.profiles using gin (username extensions.gin_trgm_ops);

create table public.user_private (
  id uuid primary key references auth.users(id) on delete cascade,
  phone text not null unique check (phone ~ '^\+[0-9]{6,15}$'),
  email text
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_username text;
  v_phone text;
  v_name text;
begin
  if new.email is null or lower(new.email) !~ '^[a-z0-9._+-]+@gmail\.com$' then
    raise exception 'Une adresse Gmail valide est obligatoire';
  end if;
  v_phone := regexp_replace(coalesce(new.raw_user_meta_data->>'phone',''), '[\s-]', '', 'g');
  if v_phone !~ '^\+[0-9]{6,15}$' then
    raise exception 'Numero de telephone invalide (indicatif requis, ex: +33612345678)';
  end if;
  v_name := trim(coalesce(new.raw_user_meta_data->>'full_name',''));
  if char_length(v_name) < 2 then
    raise exception 'Nom complet obligatoire';
  end if;
  v_username := lower(coalesce(nullif(trim(new.raw_user_meta_data->>'username'),''),
                'user_' || substr(replace(new.id::text,'-',''),1,10)));
  insert into public.profiles(id, username, full_name) values (new.id, v_username, v_name);
  insert into public.user_private(id, phone, email) values (new.id, v_phone, lower(new.email));
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ABONNEMENTS -------------------------------------------------------------
create table public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);
create index follows_following_idx on public.follows(following_id);

-- VIDEOS ------------------------------------------------------------------
create table public.videos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  video_url text not null,
  cover_url text,
  description text not null default '' check (char_length(description) <= 500),
  hashtags text[] not null default '{}',
  duration_seconds int,
  views_count bigint not null default 0,
  likes_count int not null default 0,
  comments_count int not null default 0,
  shares_count int not null default 0,
  created_at timestamptz not null default now()
);
create index videos_user_idx on public.videos(user_id, created_at desc);
create index videos_created_idx on public.videos(created_at desc);
create index videos_hashtags_idx on public.videos using gin (hashtags);

create table public.video_likes (
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (video_id, user_id)
);
create index video_likes_user_idx on public.video_likes(user_id);

create table public.video_views (
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (video_id, user_id)
);

create table public.comments (
  id uuid primary key default gen_random_uuid(),
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  parent_id uuid references public.comments(id) on delete cascade,
  content text not null check (char_length(content) between 1 and 500),
  created_at timestamptz not null default now()
);
create index comments_video_idx on public.comments(video_id, created_at);
create index comments_parent_idx on public.comments(parent_id);

-- MESSAGERIE -------------------------------------------------------------
create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  is_group boolean not null default false,
  name text check (name is null or char_length(name) between 1 and 80),
  avatar_url text,
  created_by uuid references public.profiles(id) on delete set null,
  dm_key text unique,
  last_message_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('admin','member')),
  last_read_at timestamptz not null default now(),
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
create index conv_members_user_idx on public.conversation_members(user_id);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  type text not null default 'text' check (type in ('text','image','video','audio','document','sticker')),
  content text check (content is null or char_length(content) <= 4000),
  media_url text,
  file_name text,
  file_size bigint,
  duration_seconds int,
  reply_to uuid references public.messages(id) on delete set null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  check (type <> 'text' or content is not null)
);
create index messages_conv_idx on public.messages(conversation_id, created_at desc);

create table public.message_deliveries (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  delivered_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

-- NOTIFICATIONS, JETONS PUSH, SIGNALEMENTS ----------------------------
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete cascade,
  type text not null check (type in ('follow','like','comment','reply','message','following_post')),
  video_id uuid references public.videos(id) on delete cascade,
  comment_id uuid references public.comments(id) on delete cascade,
  conversation_id uuid references public.conversations(id) on delete cascade,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id, created_at desc);

create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android',
  created_at timestamptz not null default now()
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('video','comment','user','message')),
  target_id uuid not null,
  reason text not null check (char_length(reason) between 3 and 500),
  status text not null default 'pending' check (status in ('pending','reviewed','dismissed','actioned')),
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create index reports_status_idx on public.reports(status, created_at desc);

-- TRIGGERS : compteurs, notifications, derniere activite ----------------
create or replace function public.tg_counters()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'follows' then
    if tg_op = 'INSERT' then
      update public.profiles set followers_count = followers_count + 1 where id = new.following_id;
      update public.profiles set following_count = following_count + 1 where id = new.follower_id;
    else
      update public.profiles set followers_count = greatest(followers_count - 1, 0) where id = old.following_id;
      update public.profiles set following_count = greatest(following_count - 1, 0) where id = old.follower_id;
    end if;
  elsif tg_table_name = 'videos' then
    if tg_op = 'INSERT' then
      update public.profiles set videos_count = videos_count + 1 where id = new.user_id;
    else
      update public.profiles set videos_count = greatest(videos_count - 1, 0) where id = old.user_id;
    end if;
  elsif tg_table_name = 'video_likes' then
    if tg_op = 'INSERT' then
      update public.videos set likes_count = likes_count + 1 where id = new.video_id;
    else
      update public.videos set likes_count = greatest(likes_count - 1, 0) where id = old.video_id;
    end if;
  elsif tg_table_name = 'comments' then
    if tg_op = 'INSERT' then
      update public.videos set comments_count = comments_count + 1 where id = new.video_id;
    else
      update public.videos set comments_count = greatest(comments_count - 1, 0) where id = old.video_id;
    end if;
  end if;
  return null;
end $$;

create trigger follows_counters after insert or delete on public.follows for each row execute function public.tg_counters();
create trigger videos_counters after insert or delete on public.videos for each row execute function public.tg_counters();
create trigger likes_counters after insert or delete on public.video_likes for each row execute function public.tg_counters();
create trigger comments_counters after insert or delete on public.comments for each row execute function public.tg_counters();

create or replace function public.tg_notify()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_owner uuid;
  v_parent_author uuid;
begin
  if tg_table_name = 'follows' then
    insert into public.notifications(user_id, actor_id, type)
    values (new.following_id, new.follower_id, 'follow');
  elsif tg_table_name = 'video_likes' then
    select user_id into v_owner from public.videos where id = new.video_id;
    if v_owner is not null and v_owner <> new.user_id then
      insert into public.notifications(user_id, actor_id, type, video_id)
      values (v_owner, new.user_id, 'like', new.video_id);
    end if;
  elsif tg_table_name = 'comments' then
    select user_id into v_owner from public.videos where id = new.video_id;
    if new.parent_id is not null then
      select user_id into v_parent_author from public.comments where id = new.parent_id;
      if v_parent_author is not null and v_parent_author <> new.user_id then
        insert into public.notifications(user_id, actor_id, type, video_id, comment_id)
        values (v_parent_author, new.user_id, 'reply', new.video_id, new.id);
      end if;
    end if;
    if v_owner is not null and v_owner <> new.user_id and v_owner is distinct from v_parent_author then
      insert into public.notifications(user_id, actor_id, type, video_id, comment_id)
      values (v_owner, new.user_id, 'comment', new.video_id, new.id);
    end if;
  elsif tg_table_name = 'videos' then
    insert into public.notifications(user_id, actor_id, type, video_id)
    select f.follower_id, new.user_id, 'following_post', new.id
    from public.follows f where f.following_id = new.user_id;
  end if;
  return null;
end $$;

create trigger follows_notify after insert on public.follows for each row execute function public.tg_notify();
create trigger likes_notify after insert on public.video_likes for each row execute function public.tg_notify();
create trigger comments_notify after insert on public.comments for each row execute function public.tg_notify();
create trigger videos_notify after insert on public.videos for each row execute function public.tg_notify();

create or replace function public.tg_message_touch()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.conversations set last_message_at = new.created_at where id = new.conversation_id;
  return null;
end $$;
create trigger messages_touch after insert on public.messages for each row execute function public.tg_message_touch();
